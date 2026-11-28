# v1.3 Main Top 代码覆盖率收敛（closure100）

> 读者：审阅覆盖率签核和 waiver 的验证工程师。

## 口径

一个覆盖点算作"已关闭"，必须满足以下之一：

- **legal**：被合法的 Main Top profile 命中，包括正常流量、合法定向用例和外部复位扫描；
- **fault**：只被故障 profile 命中。故障只在子模块输入端口上注入非法内容，从不强制 Ready 或状态寄存器，单独报告；
- **python**：被 `coherent_python` Picker/Toffee 数据集命中，按源码位置加相对 `CoherentCacheSubsystem` 实例的层次对齐；
- **waived**：`dv/coverage/closure100_waivers.json` 中有对应条目，`unreachable_formal` 给出 formal 证明，`unreachable_structural` 给出书面论证，需要人工审阅。

waiver 用源码整行锚点（加偏移量）定位，并检查命中次数，RTL 行号移动后不会漂移到别的代码上。复现方法：

```bash
source scripts/env.sh
make COHERENCE_JOBS=8 coherence_build
bash scripts/run_round6_coverage_profiles.sh reports/coherence/r6_final
make coherence_python_code_coverage   # 另可加 50x400 压力与 LITMUS_ITERS=600
PYTHONPATH=.:./dv python3 -m dv.coverage.closure100 --run-dir reports/coherence/r6_final \
    --python-dat <merged python .dat> --out-dir reports/coherence/closure100
```

## 当前结果（21 个 profile，其中 8 个故障 profile）

Profiles: 21 (8 fault). Python dataset: `reports/python_code_coverage/coherent_python_all.dat`.

| Kind | Total | legal | fault | python | waived | OPEN | Closed % |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| line | 308 | 257 | 36 | 2 | 12 | 1 | 99.68 |
| branch | 694 | 614 | 38 | 11 | 22 | 9 | 98.70 |
| fsm_state | 80 | 70 | 10 | 0 | 0 | 0 | 100.00 |
| fsm_arc | 70 | 60 | 10 | 0 | 0 | 0 | 100.00 |
| toggle | 33776 | 30483 | 208 | 1027 | 0 | 2058 | 93.91 |

## 未关闭的点（全部为合法并发下的握手停顿，需要定向并发用例）

| 位置 | 含义 |
| --- | --- |
| `DualL1MesiCluster` `REPLACE_READ_REQ` else | PutM 读 victim 时 L1 行读口被 snoop 占用 |
| `DualL1MesiCluster` `REPLACE_INVALIDATE` else | 替换失效时 meta 写口被占用 |
| `DualL1MesiCluster` `REPLACE_REPLAY` else | REPLAY 时控制器不 ready（cluster 层归纳证明未过，尚未定性） |
| `SharedLineEngine` `VICTIM_MARK_CLEAN` else | 脏 victim 写回后标记干净时，另一个 refill 正在写 L2 行 |
| `DirectoryMshrBank` write offer lock（`write_sel` then、第 341 行） | Directory 写目录时 engine 正在 `CLEAR_DIR` |
| `MesiL1MissContext` `CPU_REFILL` else（primary/secondary） | refill 数据未到或 refill 口被占用 |
| `MesiL1SnoopEngine` `READ_LINE`/`META_WRITE` else | snoop 读行口或 meta 写口被占用 |

## Waiver 清单

| ID | 文件 | 类型 | 依据 |
| --- | --- | --- | --- |
| `W-SLE-DEFAULT` | `SharedLineEngine.sv` | unreachable_formal | formal/closure100/shared_line_engine.sby: k-induction, all inputs free, engine_state_q <= ENGINE_ERROR (15); the case default is outside the reachable encoding. |
| `W-SLE-READ-STALL` | `SharedLineEngine.sv` | unreachable_formal | formal/final_read_port.sby (k-induction): the L2 read port is busy only in VICTIM_WRITE_REQ/STREAM, GRANT_STREAM or ERROR, so it is ready whenever the engine issues a read from IDLE (grant), VICTIM_READ or GRANT_READ; the not-accepted else arms are unreachable. Harness glue checked against CoherentCacheSubsystem.sv (dir_grant_ready, l2_line_rd_valid, l2_line_data_ready). |
| `W-SLE-GRANT-READ` | `SharedLineEngine.sv` | unreachable_formal | formal/final_read_port.sby (k-induction) asserts engine_state_q != ENGINE_GRANT_READ: it is entered only when a grant read is not accepted, which the busy invariant rules out. |
| `W-SNP-DEFAULT` | `MesiL1SnoopEngine.sv` | unreachable_formal | formal/closure100/mesi_l1_snoop_engine.sby: k-induction, all inputs free, snoop_state_q <= SNP_ERROR (5). |
| `W-SNP-NOCHANGE` | `MesiL1SnoopEngine.sv` | unreachable_formal | formal/closure100/mesi_l1_snoop_engine.sby: k-induction, all inputs free, snoop_state_change_q is 1 in SNP_READ_LINE and SNP_SEND_DATA, so the last-beat else (no state change) is unreachable. |
| `W-MISS-DEFAULT` | `MesiL1MissContext.sv` | unreachable_formal | formal/closure100/mesi_l1_miss_context_p0.sby and _p1.sby (EXTERNAL_TXN_ID 0 and 1): k-induction, all inputs free, cpu_state_q <= CPU_ERROR (6). |
| `W-MISS-EXTID-PRIMARY` | `MesiL1MissContext.sv` | unreachable_structural | if (EXTERNAL_TXN_ID) tests an elaboration-time parameter; the primary context is instantiated with EXTERNAL_TXN_ID=0, so its then-arm is dead. |
| `W-MISS-EXTID-SECONDARY` | `MesiL1MissContext.sv` | unreachable_structural | if (EXTERNAL_TXN_ID) tests an elaboration-time parameter; the secondary context is instantiated with EXTERNAL_TXN_ID=1, so its else-arm is dead. |
| `W-DIR-DEFAULT` | `DirectoryController.sv` | unreachable_formal | formal/closure100/directory_controller.sby: k-induction, all inputs free (including line_xfer_done_stale), state_q <= DIR_ERROR (9) and snoop_resume_q in {DIR_START_XFER, DIR_COMMIT}. |
| `W-MMIO-DEFAULT` | `CpuMmioRouter.sv` | unreachable_formal | formal/closure100/cpu_mmio_router.sby: k-induction, all inputs free, mmio_state_q <= MMIO_WAIT_RESP (2). |
| `W-DMB-CTXID` | `DirectoryMshrBank.sv` | unreachable_structural | int'(line_xfer_done_context_id) < NUM_MSHRS compares a MSHR_ID_WIDTH=2 bit value with NUM_MSHRS=4 in the only elaboration (CoherentCacheSubsystem NUM_MSHRS=4): always true, else-arm dead. |
| `W-SNP-OPCODE` | `MesiL1SnoopEngine.sv` | unreachable_structural | snoop_opcode_t is a 1-bit enum {SNOOP_READ, SNOOP_INVALIDATE}; after testing both values the final else (protocol_error) has no input value that reaches it, legal or malformed. |
| `W-CLU-PUTACK-ONLY` | `DualL1MesiCluster.sv` | unreachable_structural | In REPLACE_WAIT_ACK, grant_ready[core] = evict_grant_ready, which requires grant_opcode[core] == GRANT_PUT_ACK; inside if (grant_valid && grant_ready) the opcode is therefore always PUT_ACK and the else arm cannot execute. |
| `W-L2-NOWAY-WAY` | `SharedL2DirectoryArray.sv` | unreachable_structural | This first-beat path runs only on a line_wr handshake with !line_wr_pending_q, where line_wr_ready = line_wr_hit || line_wr_free_found; the no-hit, no-free arm ('0) cannot be selected. |
| `W-L2-NOWAY-ERR` | `SharedL2DirectoryArray.sv` | unreachable_structural | Same handshake argument: with !line_wr_pending_q a write is accepted only when line_wr_hit || line_wr_free_found, so this protocol_error assignment cannot execute. |
| `W-DIR-ONE-TARGET` | `DirectoryController.sv` | unreachable_formal | formal/closure100/directory_controller.sby: k-induction, all inputs free: pending_targets_q is never 2'b11 (each target set is core_bit(owner) or sharers & ~requester with two cores) and in DIR_WAIT_SNOOP it holds at most the current target, so targets_after_current is always empty. |
| `W-MISS-SEC-READHIT` | `MesiL1MissContext.sv` | unreachable_formal | formal/closure100/dual_l1_cluster.sby: k-induction on DualL1MesiCluster with all inputs free and MesiL1Array cut: an MSHR entry marked as a hit is always an S-state store, because only l1_mshr_needs_coherence = !hit || (write && S) requests are captured. The secondary context takes MSHR entry 1 as its request, so its read-hit, M-write-hit and E-write-hit arms are unreachable in that instance (the primary instance does reach them). |
| `W-MISS-SEC-WRITEHIT-M` | `MesiL1MissContext.sv` | unreachable_formal | formal/closure100/dual_l1_cluster.sby: k-induction on DualL1MesiCluster with all inputs free and MesiL1Array cut: an MSHR entry marked as a hit is always an S-state store, because only l1_mshr_needs_coherence = !hit || (write && S) requests are captured. The secondary context takes MSHR entry 1 as its request, so its read-hit, M-write-hit and E-write-hit arms are unreachable in that instance (the primary instance does reach them). |
| `W-MISS-SEC-WRITEHIT-E` | `MesiL1MissContext.sv` | unreachable_formal | formal/closure100/dual_l1_cluster.sby: k-induction on DualL1MesiCluster with all inputs free and MesiL1Array cut: an MSHR entry marked as a hit is always an S-state store, because only l1_mshr_needs_coherence = !hit || (write && S) requests are captured. The secondary context takes MSHR entry 1 as its request, so its read-hit, M-write-hit and E-write-hit arms are unreachable in that instance (the primary instance does reach them). |
| `W-CLU-REPLACE-CHECK` | `DualL1MesiCluster.sv` | unreachable_formal | formal/closure100/cluster_replace_check.sby: k-induction on DualL1MesiCluster, all inputs free, MesiL1Array cut: in REPLACE_CHECK the primary MSHR entry is valid and active for both cores (a replacement is only started for a coherence miss, which allocates entry 0 at the same accept). |
| `W-CLU-REPLACE-NEEDED` | `DualL1MesiCluster.sv` | unreachable_structural | REPLACE_CHECK is entered for exactly one cycle after a direct accept whose request_needs_replace (= !lookup_hit && replace_valid) was true. In that cycle the lookup still addresses the same line (ctrl_cpu_req_addr = pending_cpu_addr_q; the higher-priority snapshot/commit/secondary lookup arms are idle because the MSHRs were empty at the accept) and the set cannot change: the accept required no Snoop accepted or active and REPLACE_CHECK is not a Snoop-available state, the primary context is the request being replaced, no secondary miss exists, hit-under-miss responses never fill, and no refill is outstanding. So request_needs_replace is still true and the else arm cannot run. |
| `W-CLU-COMMIT-SNAPSHOT` | `DualL1MesiCluster.sv` | unreachable_structural | ctrl_mshr_store_commit_pending implies array_cpu_store_valid, and MesiL1Array drives cpu_store_ready = 1'b1, so a pending primary store commits in the cycle it becomes pending (l1_mshr_store_committed_q[0] is set). It becomes pending when the primary context enters CPU_RESP (grant_commit_valid = CPU_RESP && grant_commit_pending_q), which is also the first cycle of ctrl_resp_valid, when ctrl_resp_data_valid_q is still 0 (snapshot needed). Hence the commit arm is never selected over the snapshot arm. Bounded evidence: formal/closure100/cluster_bmc_evidence.sby (BMC 25, array cut). |
| `W-CLU-SEC-COMMIT-SNAPSHOT` | `DualL1MesiCluster.sv` | unreachable_structural | Selecting this arm needs a pending secondary store commit with no primary snapshot/commit and no secondary snapshot. The secondary commit becomes pending in the secondary context's first CPU_RESP cycle, when its own snapshot is needed; it commits that cycle unless the primary snapshot is needed in the same cycle (array_cpu_store_valid term). Both contexts reach CPU_RESP through the single array CPU-metadata write port, so they cannot enter CPU_RESP in the same cycle and the primary snapshot cannot coincide; the commit therefore always completes while the secondary snapshot is still needed. |
| `W-CLU-HIT-ID` | `DualL1MesiCluster.sv` | unreachable_structural | hit_alloc_txn_id is ctrl_resp_txn_id + 1 before a bypass stream and hit_next_txn_id_q afterwards, which was computed to skip ctrl_resp_txn_id. ctrl_resp_txn_id (the primary context's cpu_txn_q) only changes when that context accepts a new request, which is a direct accept that also clears hit_bypass_started_q, so the skipped ID stays the active one: the collision guard never fires. Bounded evidence: formal/closure100/cluster_bmc_evidence.sby (BMC 25, array cut); the R5-MSHR-07 stream of 16 bypass hits under one miss wraps the 4-bit ID space without hitting it. |
| `W-SLE-INVALIDATE-READY` | `SharedLineEngine.sv` | unreachable_structural | L2 victim presence (argument): victim_addr_q is captured from l2_alloc_victim_addr, a resident way of a full set, when the shared line engine accepts the refill. Until the engine's own VICTIM_INVALIDATE, nothing removes that entry: valid_array is cleared only through the entry_invalidate port, which only the engine drives (l2_entry_invalidate_valid = engine_state_q == ENGINE_VICTIM_INVALIDATE); L2 line writes allocate only on a hit or into a free way (line_wr_ready = hit || free) and never displace a valid way; Directory writes only update a hit or free way; mark_clean only clears dirty. The engine is the only refill/eviction agent, so no second eviction can race it. In VICTIM_INVALIDATE the invalidate port addresses victim_addr_q, so entry_invalidate_ready (= invalidate_hit) is 1 and the not-accepted else arm cannot run. |
| `W-SLE-CLEARDIR-READY` | `SharedLineEngine.sv` | unreachable_structural | L2 victim presence (argument): victim_addr_q is captured from l2_alloc_victim_addr, a resident way of a full set, when the shared line engine accepts the refill. Until the engine's own VICTIM_INVALIDATE, nothing removes that entry: valid_array is cleared only through the entry_invalidate port, which only the engine drives (l2_entry_invalidate_valid = engine_state_q == ENGINE_VICTIM_INVALIDATE); L2 line writes allocate only on a hit or into a free way (line_wr_ready = hit || free) and never displace a valid way; Directory writes only update a hit or free way; mark_clean only clears dirty. The engine is the only refill/eviction agent, so no second eviction can race it. In VICTIM_CLEAR_DIR the Directory write port addresses victim_addr_q (CoherentCacheSubsystem l2_dir_write_addr mux), so dir_write_ready (= write_hit || write_free_found) is 1 and the stall arm cannot run. |
| `W-SLE-CLEAN-VICTIM` | `SharedLineEngine.sv` | unreachable_structural | VICTIM_CLEAR_DIR is reached only through the victim Snoop path, entered for a DIR_U victim (victim_dirty_q forced to 1) or a DIR_S victim (victim_dirty_q = the L2 dirty bit). A DIR_S entry is always dirty: S is produced only by a GetS on DIR_U whose owner returns data, and L2LineWriteArbiter writes owner Snoop data with line_wr_dirty = 1 (as for PutM and victim Snoop data); a refill from memory is the only clean write and it is only for L2-absent lines, which become DIR_U; GetS on DIR_S and PutS keep the dirty bit; dirty is cleared only by VICTIM_MARK_CLEAN, immediately followed by invalidation of that entry. A directed attempt to build a clean shared victim confirmed the victim was written back as dirty. |
| `W-SLE-XFERDONE-READY` | `SharedLineEngine.sv` | unreachable_structural | In ENGINE_XFER_DONE, dir_xfer_done_valid is driven by the engine with context engine_context_q, and dir_xfer_done_ready = that context's line_xfer_done_ready = (state_q == DIR_WAIT_XFER) && (txn match), where DirectoryMshrBank passes the context's own txn_id_q (always a match). The context entered DIR_WAIT_XFER on the same transfer-start handshake that moved the engine out of IDLE and leaves it only on a done handshake; the memory-refill done path serves only contexts whose transfer went through ENGINE_MEM_REQ, never one the engine completes itself; reset clears both. So the context is waiting and ready, and the stall arm cannot run. |

## 已知问题

- `formal/coherence_directory_transactions_induction.sby` 在本轮改动之前就是 UNKNOWN（write_state 断言不是归纳的），不在 `make coherence_formal` 门禁里。
- Toggle 剩 2058 个未翻转的位，尚未按信号分组审阅。
