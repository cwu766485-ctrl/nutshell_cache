# Maintained RTL layout

`rtl/` contains the synthesizable RTL of the NutShell dual-core MESI cache
subsystem. The original single-L1 cache (`legacy_l1/`, `Cache.files.f`) was
removed on 2026-12-10 and remains available at tag `v1.6`.

## Ownership

- `rtl/`: maintained synthesizable RTL and source filelists.
- `tests/`: Python/Toffee tests; SystemVerilog benches live in `dv/blocks/`.

## Functional layout

- `common/`: MESI and line-transfer protocol definitions.
- `l1/`: MESI L1 array, controller, and snoop arbiter.
- `directory/`, `l2/`: directory transaction contexts and shared L2 array.
- `interconnect/`: L1 request arbitration, CPU/MMIO routing, and the shared L2
  line-write arbiter.
- `coherence/`: shared line transaction FSM, kept intact as one controller so
  its victim, PutM, refill, grant, and writeback sequencing remains explicit.
- `bus/axi/`, `bus/apb/`: AXI line-memory adapter, refill MSHR bank, and APB
  performance CSR.
- `cluster/`, `top/`: dual-L1 cluster and cache subsystem tops.
- `sram/`: technology-independent single-port SRAM wrapper and its
  behavioral, FPGA BRAM and TSMC28 back ends.

`top/CoherentCacheSubsystem.sv` now composes four extracted units:
`interconnect/CpuMmioRouter.sv`, `bus/axi/MemoryRefillMshrBank.sv`,
`interconnect/L2LineWriteArbiter.sv`, and `coherence/SharedLineEngine.sv`.
The first three own their corresponding routing, refill, and shared-write
state. The line engine owns the original transaction FSM without changing its
state encodings or transition conditions. Directory, L1, and AXI/APB blocks
remain separate modules. See [RTL architecture notes](../docs/design/RTL_ARCHITECTURE.md)
for the signal ownership map and refactor boundary.

## Compile lists

- `Coherence.files.f`: open-source DV and formal baseline (`make coherence_build`,
  `make coherence_axi_build`).
- `NutShellCacheIp.files.f`: canonical Soft IP compile list for
  `top/NutShellCacheIpTop.sv`, used with `sram/sram_{behavioral,tsmc28,fpga_bram}.f`.

## Validation rule

After a functional RTL change, run the focused block or subsystem Make target
and the Python regression that covers the changed module, then
`make coherence_verify`.
