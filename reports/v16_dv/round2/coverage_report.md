# V1.6 DV Coverage Closure

Release gate **OPEN**. Source fingerprint `66ca706ff6c0462b3ff34259534bbc9dee6ff9e42e4ce05734c0b9699ef3dca8`.

## Historical 126 toggle points

| Group | Hit | Proven | Waived | Open |
| --- | ---: | ---: | ---: | ---: |
| apb-counter-high | 52 | 0 | 0 | 0 |
| axi-response-bit0 | 4 | 0 | 0 | 0 |
| write-id-2 | 6 | 0 | 0 | 0 |
| symmetric-core1 | 10 | 0 | 0 | 0 |
| fault-status | 14 | 0 | 0 | 0 |
| word-address | 36 | 0 | 0 | 0 |
| grant-address-28 | 2 | 0 | 0 | 2 |

## Official code coverage

| Dataset | Metric | Raw | Adjusted | Open |
| --- | --- | ---: | ---: | ---: |

The standard release campaign is still OPEN. The [eight current-fingerprint native datasets and point inventory](native_coverage_report.md) are preserved from the completed independently checked runs.

## Diagnostic source coverage views

| Scope | Metric | Hits | Instrumented | Excluded |
| --- | --- | ---: | ---: | ---: |
| Legal-only checked profiles | branch | 664 | 788 | 0 |
| Legal-only checked profiles | line | 1095 | 1280 | 0 |
| Legal-only checked profiles | toggle | 25770 | 38440 | 0 |
| White-box / Fault Injection profiles | branch | 582 | 788 | 0 |
| White-box / Fault Injection profiles | line | 981 | 1280 | 0 |
| White-box / Fault Injection profiles | toggle | 15788 | 38440 | 0 |

The legal-only and injection rows describe the separately attested targeted profiles. The official point matrix retains the dataset-specific obligations. Native FSM points stay in the official table. RTL-derived critical instances are reported by the separate FSM campaign.

Per-profile raw counts and checksums are in the release manifest. A profile's zero counts are diagnostic; required release point decisions apply to the official datasets and historical obligations.
The independent RTL-derived FSM campaign is reported in the regression summary.

[Point matrix](coverage_gap_matrix.csv.gz) · [Historical mapping](historical_126.csv) · [Waiver list](waiver_list.csv) · [Release manifest](release_manifest.json)
