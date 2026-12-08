# V1.6 reachability review

## Old SharedLineEngine grant address

The integrated [CoherentCacheSubsystem](../../rtl/top/CoherentCacheSubsystem.sv) connects the SharedLineEngine's `dir_grant_valid` port to `1'b0`. It exposes the engine's `grant_addr_q` through a same-named wire. The AXI top instantiates this same subsystem. In [SharedLineEngine](../../rtl/coherence/SharedLineEngine.sv), the grant address is cleared by reset and is written only after a legacy grant handshake. The new per-core read ports have independent address and data flow.

The [proof bind](../../formal/v16_engine_grant_disabled.sv) instantiates the production SharedLineEngine and asserts that both legacy grant FSM states are impossible and the legacy grant address, destination and transaction ID remain zero after reset, under the exact integrated tie-off. The proof applies to executions after a sampled synchronous reset. Other engine inputs are unconstrained. Run the [induction recipe](../../formal/v16_engine_grant_disabled.ys) from the repository root.

```sh
source scripts/env.sh
yosys -s formal/v16_engine_grant_disabled.ys
```

The standalone engine fixture exercises bit 28 with the legacy port enabled. Its hits apply to the standalone elaboration. The candidate decision for both integrated elaborations remains pending independent review.

## LSU byte-offset address registers

The three registers in each core are `hit_resp_addr_q`, `sec_addr_q` and `early_resp_addr_q` in [DualL1MesiCluster](../../rtl/cluster/DualL1MesiCluster.sv). The hit-under-miss and secondary registers capture accepted LSU request addresses. Early restart copies `ctrl_resp_addr` from [MesiL1Controller](../../rtl/l1/MesiL1Controller.sv), which returns an accepted controller request address. During replacement replay the controller receives `pending_cpu_addr_q`, which was captured on the original LSU handshake.

[MesiL1Array](../../rtl/l1/MesiL1Array.sv) describes word selection using bits [5:3] and excludes the low byte offsets from its 64-bit word lookup. The public [interface specification](../../docs/design/SPECIFICATION.md#spec-io--接口与时序契约) documents 32-bit addresses and byte masks without explicitly constraining the accepted address bits [2:0]. Consequently the old 36 rows remain open until the LSU integration contract establishes alignment or a checked legal LSU test exercises byte addresses on these three paths. The checked V1.6 word-index sweep covers the legal [5:3] selection.

The [LSU proof bind](evidence/lsu_alignment.sv) and [Yosys recipe](evidence/lsu_alignment.ys) establish by temporal induction that both cores' three address offsets remain zero after a sampled reset, on the assumption that every valid LSU request has address bits [2:0] equal to zero. The proof uses the production cluster, primary controller and request arbiter. L1 array outputs are unconstrained through blackboxing, so the property does not rely on SRAM data or any particular array response. The proof also checks the pending LSU and primary controller response address offsets. The alignment assumption still requires independent contract review across all applicable datasets.

```sh
source scripts/env.sh
yosys -s reports/v16_dv/evidence/lsu_alignment.ys
```

## AXI line transaction constants

The [AXI line adapter](../../rtl/bus/axi/LineMemoryAxi4Adapter.sv) drives both AR and AW with the same fixed protocol attributes. Each channel continuously assigns LEN=7, SIZE=3, BURST=INCR, LOCK=0, CACHE=3 and PROT=0 without a condition on reset, handshake, ID or slot. Both addresses are formed from the selected queue entry's bits [31:6] concatenated with six zero bits. The AXI subsystem and standalone bus test instantiate this production adapter. These equations are structural candidates for the zero-count exact leaf points in [review_candidates.csv](review_candidates.csv).

The candidate list contains the current RCP point ID, dataset and source hash for each proposed disposition. It records review scope and evidence. The independent approval ledger is still empty.
