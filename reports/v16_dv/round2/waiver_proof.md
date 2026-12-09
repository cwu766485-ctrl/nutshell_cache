# V1.6 Round 2 reachability review

Verification fingerprint `66ca706ff6c0462b3ff34259534bbc9dee6ff9e42e4ce05734c0b9699ef3dca8`.
The [historical inventory](historical_126.csv) contains 124 checked hits and two open points.

| Transition | Native AXI RCP ID | Native main-subsystem RCP ID |
| --- | --- | --- |
| Rising | `RCP-TOGGLE-C734B93A37DF6ECB3C4A` | `RCP-TOGGLE-868C2231282294639EA3` |
| Falling | `RCP-TOGGLE-E2DE18DA1771F38E203F` | `RCP-TOGGLE-ED655F00285405334C85` |

The two historical obligations remain **OPEN** pending independent review of both elaborations.

Both points refer to the integrated `CoherentCacheSubsystem.grant_addr_q[28]`.
The `shared_line_engine.dir_grant_valid` input elaborates to zero in both integrated tops.
The monitored top-level bus aliases the engine register. The [binding audit](evidence/grant-binding.json)
records the hierarchy, port connection, and proof input digests. Its elaboration scripts use opaque SRAM
macros because it checks connectivity. The [Yosys induction log](evidence/grant-proof.log.gz)
proves the legacy Grant address, target core and transaction ID remain zero after a sampled reset.
The initial-state assumption sets only the proof monitor's reset history to unseen. The active Grant
read path and the standalone engine with an enabled Grant input are outside this proof.

The 36 LSU address-low-bit points were exercised on both cores through the DUT's request port.
The original full-address echo and selected 64-bit word were checked under
Hit-under-Miss, Early Restart, and Secondary Miss. The current specification documents the observed
single-word behavior and independent byte masks. The earlier conditional alignment proof supplies no
waiver for these points. [Directed output](evidence/response-hold.log)

## AXI line attributes

Yosys elaboration of the production adapter shows six zero AXI AR/AW address bits and constant
LEN, SIZE, BURST, LOCK, CACHE and PROT fields. Both native AXI and standalone bus
fixtures use the production adapter with four ID bits and four outstanding slots.
The [structural extraction](evidence/native/axi-line-constants.ys) and [per-bit netlist audit](evidence/native/axi-line-constant-netlist-audit.json)
bind these constants to the [current native zero points](evidence/native/axi-line-constant-review.csv).
These are independent review candidates and remain OPEN.

## Open source-line and branch obligations

The [source-line and branch ledger](evidence/native/source-line-branch-open.csv) maps all
14 open source-level sites to their applicable RCP IDs. It identifies the unused APB helper
and the mutually exclusive AXI write acceptance guard as structural candidates. The remaining
sites involve explicit SRAM-arbitration outcomes and stay OPEN for checked stimulus or
configuration-specific reachability evidence.
