# Round 2 native code coverage

Verification fingerprint `66ca706ff6c0462b3ff34259534bbc9dee6ff9e42e4ce05734c0b9699ef3dca8`.
8 independent native datasets measured. Strict release gate **OPEN**.

| Dataset | Metric | Raw | Checked and adjusted | OPEN |
| --- | --- | ---: | ---: | ---: |
| axi_subsystem | line | 1126/1280 | 1126/1280 | 154 |
| axi_subsystem | branch | 700/796 | 700/796 | 96 |
| axi_subsystem | toggle | 34746/39172 | 34868/39172 | 4304 |
| axi_subsystem | fsm_state | 12/14 | 12/14 | 2 |
| axi_subsystem | fsm_arc | 6/12 | 6/12 | 6 |
| bus_blocks | line | 66/68 | 66/68 | 2 |
| bus_blocks | branch | 85/88 | 85/88 | 3 |
| bus_blocks | toggle | 2175/2450 | 2175/2450 | 275 |
| directory_controller | line | 202/206 | 202/206 | 4 |
| directory_controller | branch | 43/44 | 43/44 | 1 |
| directory_controller | toggle | 254/616 | 254/616 | 362 |
| directory_mshr_bank | line | 297/313 | 297/313 | 16 |
| directory_mshr_bank | branch | 125/126 | 125/126 | 1 |
| directory_mshr_bank | toggle | 2525/2920 | 2525/2920 | 395 |
| main_subsystem | line | 1199/1204 | 1199/1204 | 5 |
| main_subsystem | branch | 697/708 | 697/708 | 11 |
| main_subsystem | toggle | 31784/34314 | 31784/34314 | 2530 |
| main_subsystem | fsm_state | 8/14 | 8/14 | 6 |
| main_subsystem | fsm_arc | 6/12 | 6/12 | 6 |
| mesi_l1_controller | line | 131/137 | 131/137 | 6 |
| mesi_l1_controller | branch | 41/42 | 41/42 | 1 |
| mesi_l1_controller | toggle | 737/1818 | 737/1818 | 1081 |
| mesi_l1_controller | fsm_state | 7/7 | 7/7 | 0 |
| mesi_l1_controller | fsm_arc | 6/6 | 6/6 | 0 |
| shared_l2_directory_array | line | 169/178 | 169/178 | 9 |
| shared_l2_directory_array | branch | 113/120 | 113/120 | 7 |
| shared_l2_directory_array | toggle | 4933/5362 | 4933/5362 | 429 |
| shared_line_engine | line | 101/104 | 101/104 | 3 |
| shared_line_engine | branch | 54/54 | 54/54 | 0 |
| shared_line_engine | toggle | 323/648 | 323/648 | 325 |

| Diagnostic view | Line | Branch | Toggle |
| --- | ---: | ---: | ---: |
| Checked-profile Merged Union | 1273/1280 | 781/788 | 37426/40026 |
| Legal-only checked profiles | 1095/1280 | 664/788 | 25770/38440 |
| Source-level Raw Union | 1273/1280 | 781/788 | 37304/40026 |
| Waiver-adjusted Union | 1273/1280 | 781/788 | 37426/40026 |
| White-box / Fault Injection profiles | 981/1280 | 582/788 | 15788/38440 |

The checked-profile union grants credit for matching checked Toggle points within the same top. Independent waiver exclusions remain zero.
The legal-only and fault rows above cover the isolated targeted profiles. The full subsystem legal-only suite (smoke and five seeds) independently measured Line 1050/1204, Branch 615/708 and Toggle 30823/34314. Native FSM uses the original per-elaboration point counts. [Legal-only and FSM-clean counters](evidence/native/natural-and-native-fsm.json) · [Raw input archive](evidence/native/natural-and-native-fsm.tar.gz)

[Official-scope raw input archive](evidence/native/native-raw-evidence.tar.gz) · [Targeted raw archive](evidence/targeted-raw-evidence.tar.gz) · [Native source and data hashes](evidence/native/native-measurement.json) · [Raw point and decision matrix](evidence/native/native-gap-matrix.csv.gz) · [Open points grouped by RTL file](evidence/native/open-by-source.csv) · [Historical point mapping](evidence/native/historical-mapping.csv)
