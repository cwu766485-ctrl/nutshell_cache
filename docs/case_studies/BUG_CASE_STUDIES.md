# MESI Cache Bug Case Studies

Cases BUG-01 through BUG-05 preserve the original verified defects. BUG-06 and BUG-07 document distinct v1.3.2 eviction races. Each
case follows the same chain: observable failure, root cause, RTL change, and a
regression that checks the behavior independently. Test names and coverage
mapping are in the [Testplan-to-Coverage Matrix](../verification/VERIFICATION_PLAN.md).

## BUG-01 · Shared Directory lookup race

**Observed failure.** Concurrent misses could return or commit metadata for the
wrong cache line when a new request arrived while the shared L2 lookup port was
still serving an earlier transfer or Grant.

**Root cause.** Request context allocation and the single shared lookup address
were not admitted atomically. The Directory could capture the new request while
the L2 array still selected the previous transaction's address. The resulting
Directory snapshot and data lookup referred to different lines.

**Fix.** Gate both request `valid` and `ready` until the shared lookup port can
serve the new address. Add lookup-address checks so a stalled transaction
cannot be silently retargeted by a competing request.

**Regression evidence.** A fixed-seed dual-core replay checks the active and
incoming line addresses, returned data, Snoop beats, and committed Directory
state. `test_directory_lookup_grant_conflict_offset_sweep` varies the request
offset and conflict timing. The complete 20-seed stress regression also passes.

**Verification lesson.** A context being allocated is not evidence that its
data lookup used the same address. Check the accepted request, selected array
address, Grant and final Directory commit as one transaction.

## BUG-02 · Grant/Snoop ready-valid admission mismatch

**Observed failure.** An L1 could consume a Grant while the Directory was
backpressured and then wait forever for data that the top-level transaction
engine had not launched. A related refill/Snoop interleaving let the L1 accept
an invalidation that the Directory had not accepted, so the response could not
match an active Directory transaction.

**Root cause.** On these paths, `valid` was exposed to the L1 using a different
condition from the Directory's `ready`. The two endpoints could therefore
disagree about whether the same handshake had occurred.

**Fix.** Derive upstream `valid` and `ready` from one admission condition for
Grant and Snoop transactions. Preserve refill ownership of the shared L2 data
write port for owner-data Snoop; allow only clean invalidation to overlap the
refill stream. Add assertions that an L1-accepted Snoop is also accepted by the
Directory and that Grant data belongs to the matching transaction.

**Regression evidence.** The Grant conflict offset sweep checks returned data
and model state. `test_clean_snoop_overlaps_l2_fill_stream` exercises clean
Snoop in both core directions. Integrated AXI R-only, B-only, and R+B response
stall tests check payload stability and successful drain.

**Verification lesson.** For every ready/valid channel, observe the handshake
at both producer and consumer. Checking only that the test eventually passes
can miss a lost transaction that appears later as a timeout.

## BUG-03 · Dense same-set PutM / owner-data Snoop deadlock

**Observed failure.** A workload mapping nine lines to one L2 set and issuing
dual-core random traffic with backpressure failed on 14 of 20 seeds, reporting
Directory mismatches, protocol errors, or response timeouts.

**Root cause.** An L1 replacement `PutM` needed the shared L2 write port to
retire a dirty victim. At the same time, an owner-data Snoop waited for that
port, while the L1 replacement path could not advance until its pending Put
completed. This formed a resource and handshake wait cycle.

**Fix.** Permit the same-set `PutM` to bypass the ownership-request lock only
while the owner-data Snoop has not handshaken and no Snoop data stream is active.
Once an owner-data Snoop is accepted, it retains the shared data-port exclusion.
Same-set ownership requests remain serialized; different sets can use separate
Directory contexts.

**Regression evidence.** `coherence_dense_set_stress` first forces dirty-owner
and shared live victims, then runs 20 deterministic seeds × 200 mixed
operations. The independent checker compares data, MESI permissions, Directory
owner/sharer state, and transaction completion. The repaired configuration
passes 20/20 seeds.

**Verification lesson.** A fix for a deadlock must constrain the bypass to the
precise unaccepted-request window. Also test both sides of the handshake and
keep an accepted owner-data transfer protected from a competing writer.

## BUG-04 · Hit-under-miss bypass overtakes a pending store

Found by the randomized litmus suite (`tests/coherence/test_litmus_suite.py`,
CoWR / SB / R in pipelined issue mode), 2026-11-25.

**Observed failure.** Core 0 issues `W x=1` to a line it holds in S, then
immediately `R x`. The read returns `0` (the value from *before* its own
store), then the L1 array raises `protocol_error` and the store response never
returns. Minimal trace: store accepted at c0 (Upgrade pending), load accepted
at c2 through the bypass, stale data returned at c3, array error at c5.

**Root cause.** Two independent defects in `DualL1MesiCluster`:

1. `hit_under_miss_ready` only checked that the controller was in
   `SEND_REQ`/`WAIT_GRANT`. It did not require the in-flight request to be a
   *read*, nor the bypassing read to target a *different line*. An S-state
   store (Upgrade) is a "miss" for the controller but a tag hit for the array,
   so a same-line read hit the stale S copy. This breaks read-own-write
   (CoWR), which every memory model forbids.
2. The array store strobe was `cpu_resp_valid && ctrl_resp_write &&
   cpu_resp_ready`. `cpu_resp_valid` also carries the bypass response, and
   `ctrl_resp_write` reflects the pending store, so consuming the bypass
   response wrote the store data into a line still in S.

**Fix.** Bypass only behind a pending read on another line
(`!pending_cpu_write_q && cpu_req_addr[31:6] != pending_cpu_addr_q[31:6]`),
and commit store data only on the controller's own handshake
(`ctrl_resp_ready && ctrl_resp_write`).

**Regression evidence.** `test_store_then_read_same_line_back_to_back` fails
on the pre-fix RTL (array protocol error `0x100`) and passes after the fix.
SVA `a_bypass_only_behind_read_miss` / `a_bypass_different_line` in
`dv/sva/l1_cluster_sva.sv` guard both conditions. All 20 litmus
configurations pass; pipelined MP may legally show the RR-relaxed outcome.

**Verification lesson.** The original hit-under-miss benchmark only placed a
*read* miss in front of the bypass. A performance optimization changes the
memory-ordering contract; it needs ordering tests (litmus), not only
throughput and data checks.

## BUG-05 · Stale-Upgrade refill into a full set deadlocks

Found by the S-shape litmus test in *blocking* mode after ~190 randomized
iterations, 2026-11-25. Pre-existing in the v1.0.1 RTL.

**Observed failure.** Both cores hold `x` in S and both store to it. Core 0's
Upgrade wins and invalidates core 1. The Directory converts core 1's now-stale
Upgrade into a `DataM` grant. Core 1 enters `CPU_REFILL`, but the shared line
engine stays in `GRANT_STREAM` forever: no refill beat is ever accepted.

**Root cause.** When a request hits, `DualL1MesiCluster` skips
`REPLACE_CHECK` and latches `allocation_way_q <= replace_way_int` — the
*replacement pointer*, not the hit way. For a pure hit that way is never
used. For an S-state store it is used when the Upgrade goes stale and turns
into a refill. In a full set the replacement pointer names another *live*
line, so `MesiL1Array.refill_way_available` stays 0, `refill_ready` stays 0,
and the grant stream deadlocks. Only reachable when (a) the set is full,
(b) two Upgrades race and (c) the loser's replacement pointer differs from
its hit way — hence ~190 iterations to fill sets.

**Fix.** `allocation_way_q <= lookup_hit ? lookup_way : replace_way_int`.
After the racing invalidation, the hit way is the one way guaranteed free.

**Regression evidence.** `test_stale_upgrade_refill_into_full_set` fills a set
in core 1, then races two stores with skews 0..7. It times out on the pre-fix
RTL and passes after the fix. The full litmus suite (300 iterations per test
and mode) passes.

**Verification lesson.** Directed tests rarely start from a *full* set, and
"stale Upgrade" coverage existed only with free ways. Long randomized runs
that accumulate cache state find corner states that per-test reset hides.
Debugging used the protocol monitors only: Directory request/commit/grant
events plus the engine and controller state pins localized the hang in one
pass.

## Design note: retractable snoop offers (SVA finding, not a bug)

The new channel assertions (`dv/sva/protocol_sva.sv`) showed that a Directory
snoop offered to an L1 can be *withdrawn* before acceptance:
`dir_snoop_issue_enable` drops while a same-line PutM owns the line engine.
This is deliberate deadlock avoidance (the evicting L1 may need that PutM to
finish before it can accept the snoop); the MSHR re-offers the snoop later and
the L1 samples snoop `valid` only combinationally, so withdrawal is safe. The
assertion was narrowed to "payload stable while valid stays high" and the
withdrawal is tracked as cover `c_snoop_withdrawn`. It is still a non-standard
ready/valid contract; a cleaner design would not offer the snoop until it is
issuable.

## Scope

These examples demonstrate bug discovery and regression closure; they do not
claim exhaustive RTL mutation or an unbounded proof of system progress. Current
Formal evidence is component-level and bounded. The independent
[coverage-gap review](../coherence_coverage_gap_review.md) lists legal recovery
paths still scheduled for the v1.1 verification backlog.

## BUG-06 · L2 victim 与同 line Put 的循环等待

**现象与复现。** 在 v1.3 性能基线上，50 seeds × 400 operations 的 dense-set 压测有 6 个 seed 失败，其中 5 个属于此等待环。CPU 定向测试填满一个 L2 set，让 Core 0 持有脏 victim 并发起 PutM，同时 Core 1 触发同一 L2 victim，扫 skew −8 至 39。正确行为是两个事务退休且两个核回读一致。旧实现会挂起。

**根因与修复。** 引擎等 L1 接受 victim Snoop，L1 等同 line Put 完成，而 PutM 需要同一引擎。L1 的 SEND_PUT/WAIT_XFER 接受匹配的 victim Snoop，将请求标记为 stale。目录根据当前快照完成 PutAck，已失效 line 的写入由 L2 按契约吸收。顶层互锁同地址活动。区别于 BUG-03，此处是 inclusive L2 主动逐出与 L1 Put 同行相遇。 [RTL 修复提交 da2a7d6](https://github.com/cwu766485-ctrl/nutshell_cache/commit/da2a7d68805c38e74f3f3d1f3cb3d8313059a153) · [顶层](../../rtl/top/CoherentCacheSubsystem.sv) · [L1 Cluster](../../rtl/cluster/DualL1MesiCluster.sv)

**检查与证据。** legal_l2_victim_vs_putm 断言确实出现 stale 事件，检查 victim 身份、两核读回和 fatal。用 `make coherence_regression` 复现。发布记录保留 pre-fix hang 和 post-fix 回归；失败种子、复现波形与前后日志摘录见归档。教训是对互锁边界同时观察等待环和数据活性。 [定向回归](../../dv/blocks/coherent_cache_subsystem/tb/include/legal/eviction_race_cases.svh) · [v1.3.2 发布记录](../../CHANGELOG.md) · [种子、波形与前后日志](../archive/consolidation/eviction-races/README.md)

## BUG-07 · 排队 Upgrade 遭 L2 淘汰

**现象与复现。** 上述 dense-set 压测另 1 个 seed 在排队 Upgrade 时命中目录 I 并报错误码 4。定向测试先让两个 L1 共享 line，再用对端 miss 淘汰 L2 victim，扫描相对 skew。正确行为是 Upgrade 按 GetM 恢复、获得数据权限并完成 store。

**根因与修复。** 旧实现假设 Upgrade 抵达时共享副本仍在。修复把合法过期 Upgrade 的 I 分支导向数据型 GetM，并维护 context 串行化。BUG-05 则是已发起数据恢复时的 L1 refill way 选择错误，两者分别计数。 [Directory RTL](../../rtl/directory/DirectoryController.sv) · [修复提交 da2a7d6](https://github.com/cwu766485-ctrl/nutshell_cache/commit/da2a7d68805c38e74f3f3d1f3cb3d8313059a153)

**检查与证据。** legal_l2_victim_vs_upgrade 要求实际受理 REQ_UPGRADE 且 lookup 为 DIR_I，检查两核回读、事务完成与无 fatal。用 `make coherence_regression` 运行。发布包记录修复后的验证；失败 seed 103552913782 在 operation 83 留下 protocol error，波形和原始日志哈希已归档。教训是将排队权限请求与受理时的目录状态分开建模。 [定向回归](../../dv/blocks/coherent_cache_subsystem/tb/include/legal/eviction_race_cases.svh) · [发布包](../../reports/release_v1.3.2/manifest.json) · [种子、波形与前后日志](../archive/consolidation/eviction-races/README.md)
