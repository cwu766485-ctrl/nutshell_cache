# V1.6 LSU response recovery

RTL and DV source commit `b6c0d666bdc1fb726e5360bbc1425e0a232f71a8`. Reproduction base `4bf91c4`. The tested RTL tree is `9df3d203eb964c9a198e4109974046f867a4fa50`.

## Failure reproduction

| Case | Count | Reproduced result |
| --- | ---: | --- |
| Shared upgrade plus pending MMIO | 1 | Cache store returned zero in place of the old word |
| Ownership ping-pong plus MMIO/APB | 2 | Cold store returned another SRAM word in place of the old word |
| Dirty-L1 eviction plus AXI writeback stall | 2 | Store prelude returned another SRAM word in place of the old word |
| Full-system random seeds 2655095687, 7963967225 and 15927274532 | 3 | Core 1, Core 1 and Core 0 respectively changed a stalled store response |

The baseline excerpt samples the L1 cluster at the falling edge. Core 0 presented address `0x00640178`, write=1, txn=0 and ready=0 with the controller source selected. Data changed from `0xb754ee2602020202` to `0x8b5508fddb380303` as the SRAM output changed. The CPU SRAM read slot was invalid throughout. Core 1 showed the same mechanism at `0x00c70138`, txn=0. In both cases the response source remained the controller. The fixed samples hold the old word up to and including acceptance even while the SRAM output changes. [Response samples](evidence/response_samples.csv)

V1.3.2 routed `lookup_word` from an asynchronous array lookup at `ctrl_resp_addr` while returning the controller response. Its existing full-system checker explicitly requires the old word. V1.6's synchronous array requires a read launch and a live slot. The store launch was missing, leaving controller response data dependent on the last shared SRAM access. The priority mux could also reselect the source when a higher-priority refill response arrived behind a stalled secondary response. The legal directed case primes the secondary on the peer, holds the primary on AXI, observes the secondary first, then lets the primary reach Early Restart while the secondary is stalled.

## Repair and checks

Locally writable Store hits read on the request edge, alongside the existing load-hit path. Upgrade and GetM stores read once permission and data are available. The array's one-word hold retains the pre-store value. The same controller response handshake consumes the slot and commits the masked store. The mux bypasses the lock until the consumer stalls, then retains the selected source until its handshake. Early Restart drains the later internal controller response without creating a second LSU completion.

Both cores passed the same directed load, Store, HUM and Secondary-versus-Early scenarios, including reset while a Store response is held. Both warm load and M-hit Store measured one accept-to-response cycle with ready asserted. The existing owner-transfer/APB test used periodic AR backpressure and missed the required stall after the Store prelude shifted. It now requests an actual AR stall and schedules the peer Snoop after AR acceptance. Its value, transaction overlap, eight-beat, state and APB checks remain active.

The three restored required crosses are `FS.CROSS.SHARED_UPGRADE_MMIO_PENDING`, `FS.CROSS.CR03_DIRTY_L1_VICTIM_AXI_WRITEBACK_STALL`, and `FS.CROSS.CR10_OWNERSHIP_PINGPONG_MMIO_APB`. See the independently audited functional evidence and passing testcase mappings in [Functional coverage](evidence/full_system_coverage_closure.json.gz).
