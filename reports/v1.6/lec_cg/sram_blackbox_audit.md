# SRAM Black Box Audit Report

- **Netlist**: `NutShellCacheIpTop_mapped.v` (local build artifact)
- **Target Macro**: `TS1N28HPCPL2SVTB4096X64M4MWBASO`
- **Macro Templates Found in Netlist**: `9` (representing 2× L1 + 8× L2 = **10** physical instances)

| Module | Instance | CLK | CEB | WEB | SLP/SD/BIST/AWT | CEBM/WEBM | AM/DM | BWEBM | Status |
| --- | --- | --- | --- | --- | :---: | :---: | :---: | :---: | :---: |
| `SramSpTsmc28_DEPTH4096_DATA_WIDTH64_BYTE_WRITE1_ADDR_WIDTH12_MASK_WIDTH8` | `g_4096x64_u_macro` | `clk` | `ceb_n` | `web_n` | 0/0/0/0 | 1/1 | 0/0 | all-1 | **PASS** |
| `SramSpTsmc28_DEPTH4096_DATA_WIDTH64_BYTE_WRITE0_ADDR_WIDTH12_MASK_WIDTH8_7` | `g_4096x64_u_macro` | `clk` | `ceb_n` | `web_n` | 0/0/0/0 | 1/1 | 0/0 | all-1 | **PASS** |
| `SramSpTsmc28_DEPTH4096_DATA_WIDTH64_BYTE_WRITE0_ADDR_WIDTH12_MASK_WIDTH8_6` | `g_4096x64_u_macro` | `clk` | `ceb_n` | `web_n` | 0/0/0/0 | 1/1 | 0/0 | all-1 | **PASS** |
| `SramSpTsmc28_DEPTH4096_DATA_WIDTH64_BYTE_WRITE0_ADDR_WIDTH12_MASK_WIDTH8_5` | `g_4096x64_u_macro` | `clk` | `ceb_n` | `web_n` | 0/0/0/0 | 1/1 | 0/0 | all-1 | **PASS** |
| `SramSpTsmc28_DEPTH4096_DATA_WIDTH64_BYTE_WRITE0_ADDR_WIDTH12_MASK_WIDTH8_4` | `g_4096x64_u_macro` | `clk` | `ceb_n` | `web_n` | 0/0/0/0 | 1/1 | 0/0 | all-1 | **PASS** |
| `SramSpTsmc28_DEPTH4096_DATA_WIDTH64_BYTE_WRITE0_ADDR_WIDTH12_MASK_WIDTH8_3` | `g_4096x64_u_macro` | `clk` | `ceb_n` | `web_n` | 0/0/0/0 | 1/1 | 0/0 | all-1 | **PASS** |
| `SramSpTsmc28_DEPTH4096_DATA_WIDTH64_BYTE_WRITE0_ADDR_WIDTH12_MASK_WIDTH8_2` | `g_4096x64_u_macro` | `clk` | `ceb_n` | `web_n` | 0/0/0/0 | 1/1 | 0/0 | all-1 | **PASS** |
| `SramSpTsmc28_DEPTH4096_DATA_WIDTH64_BYTE_WRITE0_ADDR_WIDTH12_MASK_WIDTH8_1` | `g_4096x64_u_macro` | `clk` | `ceb_n` | `web_n` | 0/0/0/0 | 1/1 | 0/0 | all-1 | **PASS** |
| `SramSpTsmc28_DEPTH4096_DATA_WIDTH64_BYTE_WRITE0_ADDR_WIDTH12_MASK_WIDTH8_0` | `g_4096x64_u_macro` | `clk` | `ceb_n` | `web_n` | 0/0/0/0 | 1/1 | 0/0 | all-1 | **PASS** |

**Overall SRAM Black Box Pin-Tieoff Audit**: **PASS**
