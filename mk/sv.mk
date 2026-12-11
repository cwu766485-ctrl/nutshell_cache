# Verilator SystemVerilog benches: subsystem regression, block benches, AXI top.
# Included from the top-level Makefile; shares its variables (SHELL, ENV_SCRIPT, COHERENCE_JOBS, PICKER).

# Small subsystem-level directed MESI smoke test.
# Generate and compile in separate steps: with --binary, Verilator keeps its
# 3.7 GB resident while g++ compiles, which exhausts 16 GB CI runners.
coherence_build:
	@mkdir -p reports/coherence/obj_dir
	@source $(ENV_SCRIPT); cd rtl && verilator --cc --exe --main --timing --assert --coverage-line --coverage-branch --coverage-toggle --coverage-fsm -CFLAGS -O0 -Wall -Wno-fatal -Wno-BLKSEQ -Wno-ENUMVALUE \
	  --unroll-count 10000 --top-module CoherentCacheSubsystem_tb \
	  --Mdir ../reports/coherence/obj_dir -f ../dv/blocks/coherent_cache_subsystem/filelist.f
	@source $(ENV_SCRIPT); $(MAKE) -j $(COHERENCE_JOBS) -C reports/coherence/obj_dir -f VCoherentCacheSubsystem_tb.mk

# FSM sampling omits the CPU illegal-state force block at compile time because
# Verilator's FSM instrumentation does not reliably observe a state register
# that is force-driven anywhere in the compiled testbench.
coherence_fsm_build:
	@mkdir -p reports/coherence/fsm_obj_dir
	@source $(ENV_SCRIPT); cd rtl && verilator --cc --exe --main --timing --assert --coverage-line --coverage-branch --coverage-toggle --coverage-fsm -CFLAGS -O0 -Wall -Wno-fatal -Wno-BLKSEQ -Wno-ENUMVALUE \
	  -DCOHERENCE_COVERAGE_FSM_SAMPLE --unroll-count 10000 --top-module CoherentCacheSubsystem_tb \
	  --Mdir ../reports/coherence/fsm_obj_dir -f ../dv/blocks/coherent_cache_subsystem/filelist.f
	@source $(ENV_SCRIPT); $(MAKE) -j $(COHERENCE_JOBS) -C reports/coherence/fsm_obj_dir -f VCoherentCacheSubsystem_tb.mk

coherence_fsm_coverage: coherence_fsm_build
	@mkdir -p reports/coherence/fsm_coverage
	@set -o pipefail; reports/coherence/fsm_obj_dir/VCoherentCacheSubsystem_tb \
	  +verilator+coverage+file+reports/coherence/fsm_coverage/fsm_unforced_clean.dat 2>&1 | tee reports/coherence/fsm_coverage/fsm_unforced_clean.log
	@source $(ENV_SCRIPT); verilator_coverage --report summary,hier \
	  reports/coherence/fsm_coverage/fsm_unforced_clean.dat > reports/coherence/fsm_coverage/fsm_unforced_clean_summary.txt

coherence_smoke: coherence_build
	@reports/coherence/obj_dir/VCoherentCacheSubsystem_tb

coherence_random: coherence_build
	@for seed in 00000001 00001234 5EEDC0DE DEADBEEF 2468ACE0; do \
	  echo "=== coherence regression seed=$$seed ==="; \
	  reports/coherence/obj_dir/VCoherentCacheSubsystem_tb +seed=$$seed || exit $$?; \
	done

# Full dual-L1 regression with retained logs, strictly separated Verilator
# coverage datasets (no wildcard or cross-build merges), and explicit
# Feature -> Testpoint -> Bin closure.
COHERENCE_BUILD_DATS := \
	reports/coherence/smoke.dat \
	reports/coherence/multisnoop.dat \
	reports/coherence/seed_00000001.dat \
	reports/coherence/seed_00001234.dat \
	reports/coherence/seed_5EEDC0DE.dat \
	reports/coherence/seed_DEADBEEF.dat \
	reports/coherence/seed_2468ACE0.dat

COHERENCE_NATURAL_DATS := \
	reports/coherence/datasets/natural/smoke.dat \
	reports/coherence/datasets/natural/seed_00000001.dat \
	reports/coherence/datasets/natural/seed_00001234.dat \
	reports/coherence/datasets/natural/seed_5EEDC0DE.dat \
	reports/coherence/datasets/natural/seed_DEADBEEF.dat \
	reports/coherence/datasets/natural/seed_2468ACE0.dat

coherence_regression: coherence_build coherence_fsm_build
	@rm -f reports/coherence/*.dat reports/coherence/*.log reports/coherence/coverage.info reports/coherence/coverage_line.info
	@rm -rf reports/coherence/datasets
	@mkdir -p reports/coherence/datasets/natural reports/coherence/datasets/whitebox_fi reports/coherence/datasets/fsm
	@set -o pipefail; reports/coherence/obj_dir/VCoherentCacheSubsystem_tb \
	  +verilator+coverage+file+reports/coherence/smoke.dat 2>&1 | tee reports/coherence/smoke.log
	@set -o pipefail; reports/coherence/obj_dir/VCoherentCacheSubsystem_tb +l2_multisnoop_only \
	  +verilator+coverage+file+reports/coherence/multisnoop.dat 2>&1 | tee reports/coherence/multisnoop.log
	@for seed in 00000001 00001234 5EEDC0DE DEADBEEF 2468ACE0; do \
	  echo "=== coherence regression (whitebox_fi) seed=$$seed ==="; \
	  set -o pipefail; reports/coherence/obj_dir/VCoherentCacheSubsystem_tb +seed=$$seed \
	    +verilator+coverage+file+reports/coherence/seed_$$seed.dat 2>&1 | \
	    tee reports/coherence/seed_$$seed.log || exit $$?; \
	done
	@echo "=== coherence regression (natural-only, fsm_obj_dir +natural_only) ==="
	@set -o pipefail; reports/coherence/fsm_obj_dir/VCoherentCacheSubsystem_tb +natural_only \
	  +verilator+coverage+file+reports/coherence/datasets/natural/smoke.dat 2>&1 | tee reports/coherence/datasets/natural/smoke.log
	@for seed in 00000001 00001234 5EEDC0DE DEADBEEF 2468ACE0; do \
	  set -o pipefail; reports/coherence/fsm_obj_dir/VCoherentCacheSubsystem_tb +natural_only +seed=$$seed \
	    +verilator+coverage+file+reports/coherence/datasets/natural/seed_$$seed.dat 2>&1 | \
	    tee reports/coherence/datasets/natural/seed_$$seed.log || exit $$?; \
	done
	@echo "=== coherence regression (fsm-clean, fsm_obj_dir) ==="
	@set -o pipefail; reports/coherence/fsm_obj_dir/VCoherentCacheSubsystem_tb \
	  +verilator+coverage+file+reports/coherence/datasets/fsm/fsm_clean.dat 2>&1 | tee reports/coherence/datasets/fsm/fsm_clean.log
	@set -o pipefail; $(MAKE) coherence_directory_mshr_bank 2>&1 | tee reports/coherence/directory_mshr_bank.log
	@source $(ENV_SCRIPT); verilator_coverage --write reports/coherence/coverage.dat $(COHERENCE_BUILD_DATS)
	@cp reports/coherence/coverage.dat reports/coherence/datasets/whitebox_fi/whitebox_fi.dat
	@source $(ENV_SCRIPT); verilator_coverage --write reports/coherence/datasets/natural/natural.dat $(COHERENCE_NATURAL_DATS)
	@source $(ENV_SCRIPT); verilator_coverage --filter-type line --write-info reports/coherence/coverage_line.info reports/coherence/coverage.dat
	@sed '/^BRDA:/d; /^BRF:/d; /^BRH:/d' reports/coherence/coverage_line.info > reports/coherence/coverage.info
	@source $(ENV_SCRIPT); verilator_coverage --report summary,hier reports/coherence/coverage.dat > reports/coherence/coverage_summary.txt
	@source $(ENV_SCRIPT); verilator_coverage --report summary,hier reports/coherence/datasets/natural/natural.dat > reports/coherence/datasets/natural/natural_summary.txt
	@source $(ENV_SCRIPT); verilator_coverage --filter-type line --write-info reports/coherence/datasets/natural/natural_line.info reports/coherence/datasets/natural/natural.dat
	@source $(ENV_SCRIPT); verilator_coverage --report summary,hier reports/coherence/datasets/fsm/fsm_clean.dat > reports/coherence/datasets/fsm/fsm_clean_summary.txt
	@source $(ENV_SCRIPT); verilator_coverage --filter-type line --write-info reports/coherence/datasets/fsm/fsm_clean_line.info reports/coherence/datasets/fsm/fsm_clean.dat
	@source $(ENV_SCRIPT); cd rtl && genhtml ../reports/coherence/coverage.info --output-directory ../reports/coherence/code_html
	@source $(ENV_SCRIPT); PYTHONPATH=.:./dv python3 -m dv.coverage.coherence_closure \
	  --log reports/coherence/smoke.log --log reports/coherence/multisnoop.log \
	  --log reports/coherence/directory_mshr_bank.log \
	  --log reports/coherence/seed_00000001.log --log reports/coherence/seed_00001234.log \
	  --log reports/coherence/seed_5EEDC0DE.log --log reports/coherence/seed_DEADBEEF.log \
	  --log reports/coherence/seed_2468ACE0.log --lcov reports/coherence/coverage.info

# Fast array block tests use reduced geometries while preserving the RTL's
# indexing, metadata, replacement, full-line transfer, and backpressure rules.
coherence_l1_array:
	@mkdir -p reports/coherence/l1_array_obj
	@source $(ENV_SCRIPT); cd rtl && verilator --binary --timing --assert -j $(COHERENCE_JOBS) -Wall -Wno-fatal -Wno-BLKSEQ \
	  --top-module MesiL1Array_tb --Mdir ../reports/coherence/l1_array_obj \
	  -f ../dv/blocks/mesi_l1_array/filelist.f
	@reports/coherence/l1_array_obj/VMesiL1Array_tb

coherence_l2_array:
	@mkdir -p reports/coherence/l2_array_obj
	@source $(ENV_SCRIPT); cd rtl && verilator --binary --timing --assert -j $(COHERENCE_JOBS) -Wall -Wno-fatal -Wno-BLKSEQ \
	  --top-module SharedL2DirectoryArray_tb --Mdir ../reports/coherence/l2_array_obj \
	  -f ../dv/blocks/shared_l2_directory_array/filelist.f
	@reports/coherence/l2_array_obj/VSharedL2DirectoryArray_tb

coherence_l1_controller:
	@mkdir -p reports/coherence/l1_controller_obj
	@source $(ENV_SCRIPT); cd rtl && verilator --binary --timing --assert -j $(COHERENCE_JOBS) -Wall -Wno-fatal -Wno-BLKSEQ \
	  --top-module MesiL1Controller_tb --Mdir ../reports/coherence/l1_controller_obj \
	  -f ../dv/blocks/mesi_l1_controller/filelist.f
	@reports/coherence/l1_controller_obj/VMesiL1Controller_tb

coherence_directory:
	@mkdir -p reports/coherence/directory_obj
	@source $(ENV_SCRIPT); cd rtl && verilator --binary --timing --assert -j $(COHERENCE_JOBS) -Wall -Wno-fatal -Wno-BLKSEQ \
	  --top-module DirectoryController_tb --Mdir ../reports/coherence/directory_obj \
	  -f ../dv/blocks/directory_controller/filelist.f
	@reports/coherence/directory_obj/VDirectoryController_tb

coherence_directory_mshr_bank:
	@mkdir -p reports/coherence/directory_mshr_bank_obj
	@source $(ENV_SCRIPT); cd rtl && verilator --binary --timing --assert -j $(COHERENCE_JOBS) -Wall -Wno-fatal -Wno-BLKSEQ \
	  --top-module DirectoryMshrBank_tb --Mdir ../reports/coherence/directory_mshr_bank_obj \
	  -f ../dv/blocks/directory_mshr_bank/filelist.f
	@reports/coherence/directory_mshr_bank_obj/VDirectoryMshrBank_tb

coherence_shared_line_engine:
	@mkdir -p reports/coherence/shared_line_engine_obj
	@source $(ENV_SCRIPT); cd rtl && verilator --binary --timing --assert -j $(COHERENCE_JOBS) -Wall -Wno-fatal -Wno-BLKSEQ \
	  --top-module SharedLineEngine_tb --Mdir ../reports/coherence/shared_line_engine_obj \
	  -f ../dv/blocks/shared_line_engine/filelist.f
	@reports/coherence/shared_line_engine_obj/VSharedLineEngine_tb

coherence_request_arbiter:
	@mkdir -p reports/coherence/request_arbiter_obj
	@source $(ENV_SCRIPT); cd rtl && verilator --binary --timing --assert -j $(COHERENCE_JOBS) -Wall -Wno-fatal -Wno-BLKSEQ \
	  --top-module CoherenceRequestArbiter_tb --Mdir ../reports/coherence/request_arbiter_obj \
	  common/CoherenceProtocol.sv interconnect/CoherenceRequestArbiterCore.sv \
	  -f ../dv/blocks/coherence_request_arbiter/filelist.f
	@reports/coherence/request_arbiter_obj/VCoherenceRequestArbiter_tb

coherence_snoop_arbiter:
	@mkdir -p reports/coherence/snoop_arbiter_obj
	@source $(ENV_SCRIPT); cd rtl && verilator --binary --timing --assert -j $(COHERENCE_JOBS) -Wall -Wno-fatal -Wno-BLKSEQ \
	  --top-module MesiL1SnoopArbiter_tb --Mdir ../reports/coherence/snoop_arbiter_obj \
	  -f ../dv/blocks/mesi_l1_snoop_arbiter/filelist.f
	@reports/coherence/snoop_arbiter_obj/VMesiL1SnoopArbiter_tb

coherence_cluster:
	@mkdir -p reports/coherence/cluster_obj
	@source $(ENV_SCRIPT); cd rtl && verilator --binary --timing --assert -j $(COHERENCE_JOBS) -Wall -Wno-fatal -Wno-BLKSEQ \
	  --unroll-count 10000 --top-module DualL1MesiCluster_tb \
	  --Mdir ../reports/coherence/cluster_obj -f ../dv/blocks/dual_l1_mesi_cluster/filelist.f
	@reports/coherence/cluster_obj/VDualL1MesiCluster_tb

coherence_bus_blocks:
	@mkdir -p reports/coherence/bus_blocks_obj
	@source $(ENV_SCRIPT); cd rtl && verilator --binary --timing --assert -j $(COHERENCE_JOBS) -Wall -Wno-fatal -Wno-BLKSEQ \
	  --top-module CacheBusBlocks_tb --Mdir ../reports/coherence/bus_blocks_obj \
	  -f ../dv/blocks/bus_blocks/filelist.f
	@reports/coherence/bus_blocks_obj/VCacheBusBlocks_tb

coherence_axi_lint:
	@source $(ENV_SCRIPT); cd rtl && verilator --lint-only --timing --assert -Wall -Wno-fatal -Wno-BLKSEQ \
	  --top-module CoherentCacheAxiSubsystem -f Coherence.files.f

# End-to-end dual-L1 MESI simulation connected to a backpressured, burst-capable
# AXI RAM model with read/write accounting and an architectural data scoreboard.
coherence_axi_build:
	@mkdir -p reports/coherence/axi_e2e_obj
	@source $(ENV_SCRIPT); cd rtl && verilator --binary --timing --assert -j $(COHERENCE_JOBS) -Wall -Wno-fatal -Wno-BLKSEQ \
	  --top-module CoherentCacheAxiSubsystem_tb --Mdir ../reports/coherence/axi_e2e_obj \
	  -f ../dv/blocks/coherent_cache_axi_subsystem/filelist.f

coherence_axi_e2e: coherence_axi_build
	@mkdir -p reports/coherence
	@set -e; for seed in 6699 24301 12648430 195936478 219540062; do \
	  reports/coherence/axi_e2e_obj/VCoherentCacheAxiSubsystem_tb +seed=$$seed \
	    > reports/coherence/axi_e2e_seed_$$seed.log 2>&1; \
	  cat reports/coherence/axi_e2e_seed_$$seed.log; \
	done
	@set -o pipefail; reports/coherence/axi_e2e_obj/VCoherentCacheAxiSubsystem_tb +coverage_directed \
	  2>&1 | tee reports/coherence/axi_e2e_directed.log
	@python3 benchmarks/collect_axi_top_v3.py

# Integrated top-level RREADY/BREADY stalls. Each mode checks that VALID and
# response payload remain stable until the cache-side consumer accepts them.
coherence_axi_backpressure:
	@if [[ ! -x reports/coherence/axi_e2e_obj/VCoherentCacheAxiSubsystem_tb ]]; then \
	  $(MAKE) coherence_axi_build; \
	fi
	@mkdir -p reports/coherence/axi_backpressure
	@set -e; for mode in r b rb; do \
	  reports/coherence/axi_e2e_obj/VCoherentCacheAxiSubsystem_tb +seed=6699 +stall_$$mode \
	    > reports/coherence/axi_backpressure/$$mode.log 2>&1 || { cat reports/coherence/axi_backpressure/$$mode.log; exit 1; }; \
	  cat reports/coherence/axi_backpressure/$$mode.log; \
	done

coherence_multisnoop: coherence_build
	@reports/coherence/obj_dir/VCoherentCacheSubsystem_tb +l2_multisnoop_only
