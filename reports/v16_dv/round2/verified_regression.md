# Round 2 checked regression evidence

Source commit `b6c0d666bdc1fb726e5360bbc1425e0a232f71a8`. Verification input
fingerprint `66ca706ff6c0462b3ff34259534bbc9dee6ff9e42e4ce05734c0b9699ef3dca8`.

| Scope | Observed result | Evidence |
| --- | --- | --- |
| Original Picker/Toffee failures | 8/8 reproduced on the baseline | [Checker output](evidence/baseline.log.gz) |
| Fixed Picker/Toffee full-system suite | 70 passed, 1 standalone trace replayer skipped, 0 failed | [Pytest log](evidence/full-system.log.gz) |
| Explicit saved trace | 1 passed with seed 15927274532; this is the standalone case omitted in the main run | [Explicit replay](evidence/explicit-replay.log.gz) |
| Required functionality and crosses | 53/53 and 35/35; same-commit evidence gate PASS | [Gate log](evidence/functional-gate.log.gz), [testpoint-to-checker matrix](functional_testpoint_to_checker.csv) |
| Stress | 280 passed, 0 failed, 0 skipped. Six shards cover 100 CPU random, 100 mixed, 20 resource-aware and 60 recovery cases | [Run manifest](evidence/stress/manifest.json), [testcases](evidence/stress/cases.csv) |
| SVA-enabled Python suite | 62 passed, 4 workload cases skipped because the ELFs were absent. Benchmark V4 was selected separately | [SVA log](evidence/sva.log.gz) |
| Workload replay | 4 passed after building the RISC-V ELFs | [Pytest log](evidence/workload-replay.log.gz), [per-core metrics](evidence/workload-replay.json) |
| Litmus | Full litmus test passed with SVA-enabled DUT | [Litmus results](evidence/litmus.json) |
| Targeted native profiles | 16 passed, including fault injection, checked counter initialization and both cores' LSU hold | [Profile exit codes](evidence/targeted-run.tsv), [scenario logs](evidence/targeted.log.gz) |
| RTL mutation | 4/4 killed | [Mutation outcomes](evidence/rtl_mutation_campaign_summary.json) |
| Performance | 54 V3 and 24 V4 measurements and a one-cycle always-ready warm response for both cores in the native bench | [Performance benchmark](performance_benchmark.md) |
| Component Formal | Seven configured tasks passed, including Directory and MSHR checks, MSHR reachability, and the L1 controller | [Component proof log](evidence/formal-components.log.gz) |
| Native FSM, FSM-clean | 14/14 states and 12/12 arcs on GitHub CI | [Native counters](evidence/fsm/summary.json) |
| RTL-derived critical instances | 412/412 required points, including 98 reset arcs and 13 illegal recovery paths. Zero open points and inventory mismatches | [Per-instance matrix](evidence/fsm/transition_matrix.csv) · [GitHub FSM gate](https://github.com/cwu766485-ctrl/nutshell_cache/actions/runs/48240472210/job/148085988129) |
| System Formal | Default SWMR harness failed elaboration; diagnostic run with real metadata observers is separate | [Formal scope](formal_scope.md) |
| Rocky ASIC | Existing VCS/SVA, SpyGlass, DC/PT, LEC and Power results are stale for the new RTL | [Requalification checklist](rocky_requalification.md) |

The strict release gate records its own full-target attestations in the
[release manifest](release_manifest.json). All raw evidence listed above is
from the tested source commit except the explicitly labeled baseline replay.


The native raw audit used the same checked smoke, multisnoop, fixed seed and block configurations
in parallel. The redundant serial local audit and local FSM run were ended after the eight raw
datasets and the successful same-input GitHub FSM gate were captured. The strict release
command itself exited 1 with OPEN status. [Release gate exit](evidence/strict-gate.log)
