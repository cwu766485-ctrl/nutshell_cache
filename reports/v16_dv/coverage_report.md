# V1.6 DV Coverage Closure

Release gate **OPEN**. Source fingerprint `82da4ce8775c3280f85f5e1a89320ad89ea8338650e688915937529ff809f64d`.

## Historical 126 toggle points

| Group | Hit | Proven | Waived | Open |
| --- | ---: | ---: | ---: | ---: |
| apb-counter-high | 52 | 0 | 0 | 0 |
| axi-response-bit0 | 4 | 0 | 0 | 0 |
| write-id-2 | 6 | 0 | 0 | 0 |
| symmetric-core1 | 10 | 0 | 0 | 0 |
| fault-status | 14 | 0 | 0 | 0 |
| word-address | 0 | 0 | 0 | 36 |
| grant-address-28 | 2 | 0 | 0 | 2 |

## Official code coverage

| Dataset | Metric | Raw | Adjusted | Open |
| --- | --- | ---: | ---: | ---: |
| axi_subsystem | branch | 694/790 | 694/790 | 96 |
| axi_subsystem | fsm_arc | 6/12 | 6/12 | 6 |
| axi_subsystem | fsm_state | 12/14 | 12/14 | 2 |
| axi_subsystem | line | 1125/1279 | 1125/1279 | 154 |
| axi_subsystem | toggle | 34692/39116 | 34778/39116 | 4338 |
| bus_blocks | branch | 85/88 | 85/88 | 3 |
| bus_blocks | line | 66/68 | 66/68 | 2 |
| bus_blocks | toggle | 2175/2450 | 2175/2450 | 275 |
| directory_controller | branch | 43/44 | 43/44 | 1 |
| directory_controller | line | 202/206 | 202/206 | 4 |
| directory_controller | toggle | 254/616 | 254/616 | 362 |
| directory_mshr_bank | branch | 125/126 | 125/126 | 1 |
| directory_mshr_bank | line | 297/313 | 297/313 | 16 |
| directory_mshr_bank | toggle | 2525/2920 | 2525/2920 | 395 |
| mesi_l1_controller | branch | 41/42 | 41/42 | 1 |
| mesi_l1_controller | fsm_arc | 6/6 | 6/6 | 0 |
| mesi_l1_controller | fsm_state | 7/7 | 7/7 | 0 |
| mesi_l1_controller | line | 131/137 | 131/137 | 6 |
| mesi_l1_controller | toggle | 737/1818 | 737/1818 | 1081 |
| shared_l2_directory_array | branch | 113/120 | 113/120 | 7 |
| shared_l2_directory_array | line | 169/178 | 169/178 | 9 |
| shared_l2_directory_array | toggle | 4933/5362 | 4933/5362 | 429 |
| shared_line_engine | branch | 54/54 | 54/54 | 0 |
| shared_line_engine | line | 101/104 | 101/104 | 3 |
| shared_line_engine | toggle | 323/648 | 323/648 | 325 |

The current fingerprint has no complete, attested eight-dataset audit.

Per-profile raw counts and checksums are in the release manifest. A profile's zero counts are diagnostic; required release point decisions apply to the official datasets and historical obligations.
The independent RTL-derived FSM campaign is reported in the regression summary.

[Point matrix](coverage_gap_matrix.csv.gz) · [Historical mapping](historical_126.csv) · [Waiver list](waiver_list.csv) · [Release manifest](release_manifest.json)
