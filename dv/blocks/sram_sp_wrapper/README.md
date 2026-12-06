# `SramSpWrapper` 验证块

覆盖 [`SramSpWrapper`](../../../rtl/sram/SramSpWrapper.sv) 三种后端（`Behavioral` / `FPGA BRAM` / `TSMC28` 真实宏模型 `TS1N28HPCPL2SVTB4096X64M4MWBASO`）的同步读写与保持契约。详细信息见 [testplan.md](testplan.md)。

```bash
bash scripts/run_v14_vcs_regression.sh
```
