# Formal verification gates and artifacts

`make formal` (an alias of `make coherence_formal`) runs the maintained
coherence formal gate. Logs and cover traces are generated under
`reports/formal/`; these outputs are ignored by Git and recreated by the target.
The formal harnesses of the original single-L1 cache were removed on 2026-12-10
together with its RTL (still available at tag `v1.6`).

The coherence-specific formal gate is `make coherence_formal`. It runs the two
arbiter proofs plus the Directory, Directory MSHR bank, bounded Directory
progress, and L1 controller jobs. The Directory and L1 controller safety
harnesses use the Slang SystemVerilog frontend to elaborate the actual RTL and
run 16-step bounded safety
checks for transaction ID/address routing, legal directory metadata,
ready/valid payload stability, Snoop/refill data routing, sticky protocol
errors, and cancellation of in-flight outputs after reset. These bounded
checks complement the focused simulation tests; they are not unbounded
controller proofs or a proof of the dual-L1/L2 subsystem. The arbiters retain
their separate k-inductive/combinational proofs.

`coherence_directory_progress.sby` adds an explicit bounded completion check
for one cold `GetS`: with refill start/done, Directory write, Grant, and Grant
commit handshakes all available, it requires the Grant within 8 Directory
cycles and the commit within 9 cycles. This is a deterministic, fair
environment progress check for that transaction path. It does not establish
unbounded liveness under arbitrary traffic or fairness schedules.

The controller harnesses leave downstream ready signals unconstrained so
backpressure can occur for arbitrary cycles. Input stream payloads are assumed
to obey their ready/valid hold rule where that rule is part of the interface
contract. No fairness assumption is made, so the properties are safety checks
and do not claim eventual completion. Directory multi-target L1 invalidation
is not a possible single-request case in this two-core controller; the L2
victim path's two-sharer invalidation is checked by the subsystem-directed
`coherence_multisnoop` test.

The GitHub Actions coherence workflow uses the YosysHQ OSS CAD Suite rather
than Ubuntu's older Yosys package. This is needed because the maintained
Directory and L1 formal jobs use SystemVerilog packages and `import`.

The `assume`, `assert`, and `cover` statements live in the harnesses next to
each `.sby` file. Bounded results are reported with their depth; they are not
unbounded proofs.

## v1.2 system-level targets (`make coherence_formal_system`)

| Target | Engine | Scope | Result (2026-11-26) |
| --- | --- | --- | --- |
| `coherence_subsystem_swmr.sby` `bmc` | abc bmc3 | Complete `CoherentCacheSubsystem` with `L1_SETS=2`, `L2_SETS=2`; both cores issue symbolic loads/stores to four lines (three in one set); deterministic memory responder with symbolic stall. Asserts SWMR, L2 inclusion, Directory tracks every L1 copy, E/M copy is Directory owner, and no protocol/fatal error flag. | PASS, depth 40 (~19 min) |
| `coherence_subsystem_swmr.sby` `cover` | smtbmc bitwuzla | Reachability: both cores with a Directory transaction (step 8), hit-under-miss bypass (step 40). Shared-S and owner-data transfer need more than 40 cycles from reset. | partial (see text) |
| `axi4_adapter.sby` `bmc` | abc bmc3 | `LineMemoryAxi4Adapter` under a legal cache-side producer and AXI slave: AR/AW/W VALID+payload stability, aligned 8x64 INCR bursts, full strobes, WLAST on beat 8, W only after AW and in AW order, at most 4+4 outstanding, no `protocol_error`, read beats routed to the right ID in order, write responses only for accepted writes, end-to-end write-data integrity for a symbolic (ID, beat). | PASS, depth 20 (~15 min) |

Honest limits: both are bounded proofs. The subsystem proof uses reduced
geometry and four lines, so it covers every interleaving that fits in 40
cycles from reset (single-core misses, racing requests, hit-under-miss), but
not deeper sharing chains; the same invariants run in every simulation via
`dv/sva/coherence_invariants_sva.sv`. The AXI harness pins the symbolic watch
(ID, beat) by latching inputs during reset because yosys-slang ignores
`(* anyconst *)` (the first run produced a spurious counterexample for this
reason).
