# Picker/Toffee Python DUTs: subsystem tests, litmus, benchmarks, stress, AXI adapter.
# Included from the top-level Makefile; shares its variables (SHELL, ENV_SCRIPT, COHERENCE_JOBS, PICKER).

# Build the bare-metal RV64IM kernels and replay their traces on both cores.
coherence_workloads: coherence_python_build
	@workloads/build.sh
	@source $(ENV_SCRIPT); PYTHONPATH=.tooling:.:./dv:./tests python3 -m pytest -q \
	 tests/coherence/test_trace_replay.py

# Picker-exported packed-port DUT and the independent Python/Toffee dual-L1
# MESI regression (directed, reset, backpressure, seeded random, and benchmark).
coherence_python_build:
	@rm -rf .tooling/coherent_python
	@source $(ENV_SCRIPT); cd rtl && $(PICKER) export --autobuild=true \
	  --fs Coherence.files.f ../dv/rtl/CoherentCachePythonWrapper.sv \
	  --sname CoherentCachePythonWrapper --tdir ../.tooling/coherent_python \
	  --lang python --sim verilator -e -c

coherence_python_test: coherence_python_build
	@source $(ENV_SCRIPT); PYTHONPATH=.tooling:.:./dv:./tests python3 -m pytest -sv -m "not benchmark" tests/coherence && \
	 PYTHONPATH=.:./dv python3 -m dv.coverage.python_closure

# Same Python DUT with every SVA checker in dv/sva bound in and Verilator
# --assert enabled. A failing assertion stops the simulation with its message.
coherence_python_build_sva:
	@rm -rf .tooling/coherent_python
	@mkdir -p .tooling
	@sed 's|^|$(CURDIR)/rtl/|' rtl/Coherence.files.f > .tooling/coherence_sva.files.f
	@sed 's|^|$(CURDIR)/|' dv/sva/sva.files.f >> .tooling/coherence_sva.files.f
	@source $(ENV_SCRIPT); cd rtl && $(PICKER) export --autobuild=true \
	  --fs ../.tooling/coherence_sva.files.f ../dv/rtl/CoherentCachePythonWrapper.sv \
	  --sname CoherentCachePythonWrapper --tdir ../.tooling/coherent_python \
	  --lang python --sim verilator -e -c -V "--assert"

# Python regression (litmus included) on the SVA-instrumented DUT.
coherence_python_sva: coherence_python_build_sva
	@source $(ENV_SCRIPT); PYTHONPATH=.tooling:.:./dv:./tests python3 -m pytest -q \
	 -m "not benchmark_v4" tests/coherence

# Classic litmus checks plus the randomized two-thread litmus suite
# (MP/SB/LB/2+2W/S/R/CoRR/CoWW/CoRW/CoWR in blocking and pipelined issue).
coherence_python_litmus: coherence_python_build
	@source $(ENV_SCRIPT); PYTHONPATH=.tooling:.:./dv:./tests python3 -m pytest -sv \
	 -k "message_passing_litmus or false_sharing_ab or generation_counter_litmus" \
	 tests/coherence
	@source $(ENV_SCRIPT); LITMUS_ITERS=$${LITMUS_ITERS:-300} \
	 PYTHONPATH=.tooling:.:./dv:./tests python3 -m pytest -q \
	 tests/coherence/test_litmus_suite.py tests/coherence/test_litmus_regressions.py
	@python3 scripts/litmus_report.py

coherence_benchmark_v2: coherence_benchmark_v3

coherence_benchmark_v3: coherence_python_build
	@source $(ENV_SCRIPT); PYTHONPATH=.tooling:.:./dv:./tests python3 -m pytest -sv tests/coherence/test_benchmark_v3.py::test_coherence_benchmark_v3

coherence_benchmark_v4:
	@if [[ ! -f .tooling/coherent_python/_UT_CoherentCachePythonWrapper.so ]]; then \
	  $(MAKE) coherence_python_build; \
	fi
	@mkdir -p reports/coherence
	@set -o pipefail; source $(ENV_SCRIPT); PYTHONPATH=.tooling:.:./dv:./tests python3 -m pytest -sv \
	 tests/coherence/test_benchmark_v4.py::test_coherence_benchmark_v4 \
	 --junitxml=reports/coherence/benchmark_v4.junit.xml 2>&1 | tee reports/coherence/benchmark_v4.log
	@PYTHONPATH=.:./dv python3 benchmarks/collect_coherence_v4.py

# Focused P1 benchmark and response-hold check for L1 hit-under-miss.
coherence_hit_under_miss: coherence_python_build coherence_full_system_build
	@mkdir -p benchmarks/results reports/rtl_optimization
	@source $(ENV_SCRIPT); HIT_UNDER_MISS_REQUIRED=1 \
	 HIT_UNDER_MISS_RESULT=reports/rtl_optimization/hit_under_miss_after.json \
	 PYTHONPATH=.tooling:.:./dv:./tests python3 -m pytest -sv \
	 tests/coherence/test_hit_under_miss.py
	@python3 benchmarks/collect_hit_under_miss.py
	@source $(ENV_SCRIPT); FULL_SYSTEM_COVERAGE_OUTPUT=reports/full_system/hit_under_miss/full_system_coverage.json \
	 FULL_SYSTEM_TRACE_OUTPUT=reports/full_system/hit_under_miss/full_system_trace.jsonl \
	 PYTHONPATH=.tooling:.:./dv:./tests \
	  python3 -m pytest -sv tests/full_system/test_hit_under_miss_axi.py

# One clean Picker export, then the Python functional DV and Benchmark v2.
coherence_python_verify: coherence_python_build
	@source $(ENV_SCRIPT); PYTHONPATH=.tooling:.:./dv:./tests python3 -m pytest -sv -m "not benchmark_v4" tests/coherence && \
	 PYTHONPATH=.:./dv python3 -m dv.coverage.python_closure && \
	 PYTHONPATH=.:./dv python3 -m dv.fault_injection.run

# Inject faults into the real MESI L1 controller RTL and require the
# module-level transaction checker to detect each mutated design.
coherence_rtl_mutation:
	@source $(ENV_SCRIPT); PYTHONPATH=.:./dv python3 -m dv.mutation_testing.rtl_campaign

# Opt-in extended constrained-random sweep. Every pytest case ID records its
# seed; JUnit and seed configuration are retained for failure replay.
coherence_stress:
	@if [[ ! -f .tooling/coherent_python/_UT_CoherentCachePythonWrapper.so ]]; then \
	  $(MAKE) coherence_python_build; \
	fi
	@mkdir -p reports/coherence/stress
	@python3 -c 'import json; json.dump({"seed_count":20,"operations_per_seed":200,"seeds":[0x5eed]+[0xa0000000+i*0x9e3779b9 for i in range(19)],"address_pool":"10 same-L1-set conflicts spread over four L2 sets plus 16 spread lines, separated from the seed-0x5eed victim prologue sets","eviction_prologue":{"seed":"0x5eed","dirty_owner_victim":True,"two_sharer_shared_victim":True}}, open("reports/coherence/stress/config.json", "w"), indent=2)'
	@source $(ENV_SCRIPT); COHERENCE_STRESS_SEED_COUNT=20 COHERENCE_STRESS_OPERATIONS=200 \
	 COHERENCE_COVERAGE_PATH=benchmarks/results/coherence_python_stress_coverage.json \
	 PYTHONPATH=.tooling:.:./dv:./tests python3 -m pytest -sv \
	 --junitxml=reports/coherence/stress/results.xml \
	 'tests/coherence/test_randomized.py::test_python_seeded_randomized_coherence'

# Regression for directory/victim races when all random traffic collides in
# one L2 set. Different L2 sets may still occupy separate Directory contexts.
coherence_dense_set_stress:
	@if [[ ! -f .tooling/coherent_python/_UT_CoherentCachePythonWrapper.so ]]; then \
	  $(MAKE) coherence_python_build; \
	fi
	@mkdir -p reports/coherence/dense_l2_stress
	@python3 -c 'import json; json.dump({"seed_count":50,"operations_per_seed":400,"seeds":[0x5eed]+[0xa0000000+i*0x9e3779b9 for i in range(49)],"address_pool":"nine random read/write lines in one 8-way L2 set; dual-core pairs and memory backpressure enabled","expected_behavior":"at most one active Directory context per L2 set; four contexts remain available across distinct sets"}, open("reports/coherence/dense_l2_stress/config.json", "w"), indent=2)'
	@source $(ENV_SCRIPT); COHERENCE_STRESS_SEED_COUNT=50 COHERENCE_STRESS_OPERATIONS=400 \
	 COHERENCE_DENSE_L2_SET_STRESS=1 \
	 COHERENCE_COVERAGE_PATH=benchmarks/results/coherence_python_dense_l2_set_coverage.json \
	 PYTHONPATH=.tooling:.:./dv:./tests python3 -m pytest -sv \
	 --junitxml=reports/coherence/dense_l2_stress/results.xml \
	 'tests/coherence/test_randomized.py::test_python_seeded_randomized_coherence'

# Independent AXI5-channel Python agent against the line-to-AXI adapter.
coherence_axi_python_build:
	@rm -rf .tooling/line_axi_python
	@source $(ENV_SCRIPT); cd rtl && $(PICKER) export --autobuild=true \
	  --fs Coherence.files.f ../dv/rtl/LineMemoryAxi4PythonWrapper.sv \
	  --sname LineMemoryAxi4PythonWrapper --tdir ../.tooling/line_axi_python \
	  --lang python --sim verilator -e -c

coherence_axi_python_test: coherence_axi_python_build
	@source $(ENV_SCRIPT); PYTHONPATH=.tooling:.:./dv:./tests python3 -m pytest -sv tests/axi/test_axi4_adapter_python.py
