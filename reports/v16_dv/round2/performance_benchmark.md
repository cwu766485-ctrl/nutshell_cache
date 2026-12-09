# V1.6 Round 2 performance

Source commit `b6c0d666bdc1fb726e5360bbc1425e0a232f71a8`.
The checked Python benchmarks completed 54 V3 measurements and 24 V4 measurements on the synchronous SRAM backend.

| Case | Baseline | Round 2 |
| --- | --- | --- |
| Python V3 warm L1 reads, four backing-memory latency settings | 2.0 cycles | 2.0 cycles |
| Python V3 L2 hit after L1 replacement, 32 measured rows | 11.0 cycles | 11.0 cycles |
| V4 Core 0 warm repeated line, 128 loads | — | 2.0 AMAT cycles |
| V4 16 KiB sequential scan, 2048 loads | — | 4.25 AMAT cycles and 1.306 backing-memory bytes/cycle |
| Native AXI warm L1 read and M-state store with ready asserted, both cores | Read and Store shared the warm-hit response schedule | 1 cycle from accepted request to response for both operations |

The Python V3 metric includes the accepted request cycle. The native directed test counts elapsed cycles from request acceptance. The one-cycle check covers the always-ready LSU port. Store miss and permission upgrade flows can require a deferred SRAM read to return the pre-store word.

[All V3 rows](evidence/performance-v3.json) · [All V4 rows](evidence/performance-v4.json) · [V4 run log](evidence/performance-v4.log.gz) · [Baseline benchmark excerpt](../evidence/l1-response-hold-repro.log.gz) · [Native directed checks](evidence/response-hold.log)
