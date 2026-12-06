# `NutShellCacheIpTop` Testplan

- **DUT**: [`NutShellCacheIpTop`](../../../rtl/top/NutShellCacheIpTop.sv)
- **Testbench**: [NutShellCacheIpTop_tb.sv](tb/NutShellCacheIpTop_tb.sv) + `dv/sva/*.sv`
- **Filelist**: [filelist.f](filelist.f)

| ID | 场景 | 校验 |
| --- | --- | --- |
| `IPTOP-01` | 同步低有效复位 `rst_n` 与双核跨核读写一致性 | 自检 + `CoherenceInvariantsSva` |
| `IPTOP-02` | MMIO 旁路、只读 APB3 CSR 与写 `PSLVERR` | 自检 + `ApbSlaveSva` + `Axi4MasterSva` |
| `IPTOP-03` | Behavioral / FPGA BRAM / TSMC28 宏三后端同源验证 | VCS 3/3 PASS，0 断言违例 |
