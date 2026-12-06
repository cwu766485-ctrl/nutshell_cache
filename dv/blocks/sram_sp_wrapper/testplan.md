# `SramSpWrapper` Testplan

- **DUT**: [`SramSpWrapper`](../../../rtl/sram/SramSpWrapper.sv) (`DEPTH=4096, DATA_WIDTH=64`)
- **Testbench**: [SramSpWrapper_tb.sv](tb/SramSpWrapper_tb.sv)
- **Filelist**: [filelist.f](filelist.f)

| ID | 场景 | 校验 |
| --- | --- | --- |
| `SRAM-01` | 1 周期同步读与 `!en` 保持 `rdata` | Behavioral / FPGA BRAM / TSMC28 逐拍比对 |
| `SRAM-02` | 字节掩码写 (`wmask`) 与同址写后读 | Behavioral / FPGA BRAM / TSMC28 逐拍比对 |
| `SRAM-03` | 2000 次约束随机读写混合压力 | 0 失配 |
