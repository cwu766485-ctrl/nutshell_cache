# Integrated AXI/MMIO/APB top: full-system tests, stress, replay, coverage and evidence gates.
# Included from the top-level Makefile; shares its variables (SHELL, ENV_SCRIPT, COHERENCE_JOBS, PICKER).

# Python/Toffee verification of the complete AXI, MMIO and APB-integrated top.
# Uses a separate Picker output directory from the line-adapter-only tests.
coherence_full_system_build:
	@rm -rf .tooling/coherent_axi_python
	@source $(ENV_SCRIPT); cd rtl && $(PICKER) export --autobuild=true \
	  --fs Coherence.files.f ../dv/rtl/CoherentCacheAxiPythonWrapper.sv \
	  --sname CoherentCacheAxiPythonWrapper \
	  --tdir ../.tooling/coherent_axi_python --lang python --sim verilator -e -c

coherence_full_system_smoke: coherence_full_system_build
	@source $(ENV_SCRIPT); FULL_SYSTEM_COVERAGE_OUTPUT=reports/full_system/smoke/full_system_coverage.json \
	 FULL_SYSTEM_TRACE_OUTPUT=reports/full_system/smoke/full_system_trace.jsonl \
	 PYTHONPATH=.tooling:.:./dv:./tests \
	  python3 -m pytest -sv tests/full_system/test_full_system_coherence.py

# Reproducible full-system random regression. Override the seed count and
# operations for the larger functional-random and stress tiers.
FULL_SYSTEM_RANDOM_SEED_COUNT ?= 10
FULL_SYSTEM_RANDOM_OPERATIONS ?= 100
FULL_SYSTEM_RANDOM_BASE_SEED ?= 0xA11CE
FULL_SYSTEM_RANDOM_ADDRESS_COUNT ?= 12

coherence_full_system_random: coherence_full_system_build
	@source $(ENV_SCRIPT); FULL_SYSTEM_RANDOM_SEED_COUNT=$(FULL_SYSTEM_RANDOM_SEED_COUNT) \
	  FULL_SYSTEM_RANDOM_OPERATIONS=$(FULL_SYSTEM_RANDOM_OPERATIONS) \
	  FULL_SYSTEM_RANDOM_BASE_SEED=$(FULL_SYSTEM_RANDOM_BASE_SEED) \
	  FULL_SYSTEM_RANDOM_ADDRESS_COUNT=$(FULL_SYSTEM_RANDOM_ADDRESS_COUNT) \
	  FULL_SYSTEM_COVERAGE_OUTPUT=reports/full_system/random/full_system_coverage.json \
	  FULL_SYSTEM_TRACE_OUTPUT=reports/full_system/random/full_system_trace.jsonl \
	  PYTHONPATH=.tooling:.:./dv:./tests \
	  python3 -m pytest -sv tests/full_system/test_full_system_random.py \
	    tests/full_system/test_mixed_agent_random.py \
	    tests/full_system/test_resource_aware_random.py

# Four-agent mixed timing stress with independent CPU/MMIO/APB/AXI checks.
coherence_full_system_mixed: coherence_full_system_build
	@source $(ENV_SCRIPT); FULL_SYSTEM_COVERAGE_OUTPUT=reports/full_system/mixed/full_system_coverage.json \
	 FULL_SYSTEM_TRACE_OUTPUT=reports/full_system/mixed/full_system_trace.jsonl \
	 PYTHONPATH=.tooling:.:./dv:./tests \
	  python3 -m pytest -sv tests/full_system/test_mixed_agent_random.py

# Directed cross-interface closure: strict CR01-CR10 scenarios where implemented
# scenarios with checked event overlap and independent scoreboards.
coherence_full_system_cross_closure: coherence_full_system_build
	@source $(ENV_SCRIPT); FULL_SYSTEM_COVERAGE_OUTPUT=reports/full_system/cross_closure/full_system_coverage.json \
	 FULL_SYSTEM_TRACE_OUTPUT=reports/full_system/cross_closure/full_system_trace.jsonl \
	 FULL_SYSTEM_RECOVERY_SEED_COUNT=4 \
	 PYTHONPATH=.tooling:.:./dv:./tests \
	  python3 -m pytest -sv tests/full_system/test_owner_transfer_apb_cross.py \
	    tests/full_system/test_cross_agent_directed.py \
	    tests/full_system/test_full_system_signoff.py::test_dirty_l1_victim_overlaps_axi_writeback_stall \
	    tests/full_system/test_full_system_signoff.py::test_dirty_l2_victim_snoops_live_modified_owner \
	    tests/full_system/test_hit_under_miss_axi.py::test_axi_top_snoop_completes_during_other_line_pending_miss \
	    tests/full_system/test_full_system_coherence.py::test_dual_cold_misses_overlap_and_route_axi_responses \
	    tests/full_system/test_randomized_recovery.py::test_seeded_reset_during_directory_snoop_pending \
	    tests/full_system/test_randomized_recovery.py::test_seeded_axi_read_error_beat_and_recovery

# Extended state/resource/timing-aware regression. Both the CPU-directed
# stream and the four-role CPU/MMIO/APB/AXI campaign start at 100 x 500.
FULL_SYSTEM_STRESS_SEED_COUNT ?= 100
FULL_SYSTEM_STRESS_OPERATIONS ?= 500
FULL_SYSTEM_MIXED_SEED_COUNT ?= 100
FULL_SYSTEM_MIXED_ROUNDS ?= 500
FULL_SYSTEM_RESOURCE_SEED_COUNT ?= 20
FULL_SYSTEM_RECOVERY_SEED_COUNT ?= 20

coherence_full_system_stress: coherence_full_system_build
	@source $(ENV_SCRIPT); FULL_SYSTEM_RANDOM_SEED_COUNT=$(FULL_SYSTEM_STRESS_SEED_COUNT) \
	  FULL_SYSTEM_RANDOM_OPERATIONS=$(FULL_SYSTEM_STRESS_OPERATIONS) \
	  FULL_SYSTEM_RANDOM_BASE_SEED=0x57E55 \
	  FULL_SYSTEM_MIXED_SEED_COUNT=$(FULL_SYSTEM_MIXED_SEED_COUNT) \
	  FULL_SYSTEM_MIXED_ROUNDS=$(FULL_SYSTEM_MIXED_ROUNDS) \
	  FULL_SYSTEM_RESOURCE_SEED_COUNT=$(FULL_SYSTEM_RESOURCE_SEED_COUNT) \
	  FULL_SYSTEM_RECOVERY_SEED_COUNT=$(FULL_SYSTEM_RECOVERY_SEED_COUNT) \
	  FULL_SYSTEM_COVERAGE_OUTPUT=reports/full_system/stress/full_system_coverage.json \
	  FULL_SYSTEM_TRACE_OUTPUT=reports/full_system/stress/full_system_trace.jsonl \
	  PYTHONPATH=.tooling:.:./dv:./tests \
	  python3 -m pytest -sv tests/full_system/test_full_system_random.py \
	    tests/full_system/test_mixed_agent_random.py \
	    tests/full_system/test_resource_aware_random.py \
	    tests/full_system/test_randomized_recovery.py
	@PYTHONPATH=.:./dv python3 -m dv.coverage.full_system_stress_summary

FULL_SYSTEM_REPLAY_SEED ?= 0xA11CE
FULL_SYSTEM_REPLAY_OPERATIONS ?= 100

coherence_full_system_replay: coherence_full_system_build
	@source $(ENV_SCRIPT); FULL_SYSTEM_RANDOM_SEEDS=$(FULL_SYSTEM_REPLAY_SEED) \
	  FULL_SYSTEM_RANDOM_OPERATIONS=$(FULL_SYSTEM_REPLAY_OPERATIONS) \
	  FULL_SYSTEM_COVERAGE_OUTPUT=reports/full_system/replay/full_system_coverage.json \
	  FULL_SYSTEM_TRACE_OUTPUT=reports/full_system/replay/full_system_trace.jsonl \
	  PYTHONPATH=.tooling:.:./dv:./tests \
	  python3 -m pytest -sv tests/full_system/test_full_system_random.py

FULL_SYSTEM_TRACE ?= reports/full_system/full_system_trace.jsonl
FULL_SYSTEM_REPLAY_TEST_ID ?=

coherence_full_system_replay_trace: coherence_full_system_build
	@source $(ENV_SCRIPT); FULL_SYSTEM_REPLAY_TRACE='$(FULL_SYSTEM_TRACE)' \
	  FULL_SYSTEM_REPLAY_TEST_ID='$(FULL_SYSTEM_REPLAY_TEST_ID)' \
	  FULL_SYSTEM_COVERAGE_OUTPUT=reports/full_system/replay_trace/full_system_coverage.json \
	  FULL_SYSTEM_TRACE_OUTPUT=reports/full_system/replay_trace/full_system_trace.jsonl \
	  PYTHONPATH=.tooling:.:./dv:./tests \
	  python3 -m pytest -sv tests/full_system/test_full_system_replay.py

coherence_full_system_replay_closure: coherence_full_system_build
	@source $(ENV_SCRIPT); \
	  FULL_SYSTEM_REPLAY_CLOSURE_OUTPUT=reports/full_system/replay_closure/controlled_checker_failure.json \
	  FULL_SYSTEM_COVERAGE_OUTPUT=reports/full_system/replay_closure/full_system_coverage.json \
	  FULL_SYSTEM_TRACE_OUTPUT=reports/full_system/replay_closure/full_system_trace.jsonl \
	  PYTHONPATH=.tooling:.:./dv:./tests \
	  python3 -m pytest -sv tests/full_system/test_replay_closure.py

coherence_full_system_checker_tests:
	@source $(ENV_SCRIPT); PYTHONPATH=.tooling:.:./dv:./tests \
	  python3 -m pytest -q tests/checkers tests/unit/test_full_system_evidence_gate.py

coherence_full_system_coverage: coherence_full_system_build coherence_full_system_checker_tests
	@source $(ENV_SCRIPT); FULL_SYSTEM_COVERAGE_OUTPUT=reports/full_system/full_system_coverage.json \
	 FULL_SYSTEM_TRACE_OUTPUT=reports/full_system/full_system_trace.jsonl \
	 PYTHONPATH=.tooling:.:./dv:./tests \
	  python3 -m pytest -sv tests/full_system
	@PYTHONPATH=.:./dv python3 -m dv.coverage.full_system_closure
	@PYTHONPATH=.:./dv python3 -m dv.coverage.full_system_evidence_gate

coherence_full_system_evidence_gate:
	@PYTHONPATH=.:./dv python3 -m dv.coverage.full_system_evidence_gate

coherence_full_system_verify:
	$(MAKE) COHERENCE_JOBS=$(COHERENCE_JOBS) coherence_verify
	$(MAKE) coherence_full_system_coverage

coherence_python_coverage_close:
	@PYTHONPATH=.:./dv python3 -m dv.coverage.python_closure
