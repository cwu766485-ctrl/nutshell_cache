# Canonical Soft IP RTL filelist (technology-independent).
# Pair with one of:
#   -f sram/sram_behavioral.f   (default RTL simulation)
#   -f sram/sram_tsmc28.f       (TSMC 28nm HPC+ ASIC synthesis / macro sim)
#   -f sram/sram_fpga_bram.f    (FPGA BRAM inference)
common/CoherenceProtocol.sv
coherence/SharedLineEngine.sv
l1/MesiL1SnoopArbiter.sv
l1/MesiL1Controller.sv
directory/DirectoryController.sv
directory/DirectoryMshrBank.sv
l1/MesiL1Array.sv
interconnect/CoherenceRequestArbiterCore.sv
interconnect/CoherenceRequestArbiter.sv
interconnect/CpuMmioRouter.sv
interconnect/L2LineWriteArbiter.sv
l2/L2MetaWayArray.sv
l2/SharedL2DirectoryArray.sv
bus/apb/CachePerformanceCsr.sv
bus/axi/LineMemoryAxi4Adapter.sv
bus/axi/MemoryRefillMshrBank.sv
cluster/DualL1MesiCluster.sv
top/CoherentCacheSubsystem.sv
top/CoherentCacheAxiSubsystem.sv
top/NutShellCacheIpTop.sv
