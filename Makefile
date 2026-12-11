SHELL       := /bin/bash
COHERENCE_JOBS ?= 2
ENV_SCRIPT  := ./scripts/env.sh
PICKER      = picker

# The original single-L1 NutShell cache (rtl/legacy_l1, tests/l1) was removed
# on 2026-12-10; every target below verifies the coherent cache subsystem.

.PHONY: formal fault_injection doctor coherence_build coherence_fsm_build coherence_fsm_coverage coherence_smoke coherence_random coherence_regression coherence_formal coherence_l1_array coherence_l2_array coherence_l1_controller coherence_directory coherence_directory_mshr_bank coherence_request_arbiter coherence_snoop_arbiter coherence_cluster coherence_bus_blocks coherence_axi_lint coherence_axi_build coherence_axi_e2e coherence_axi_backpressure coherence_multisnoop coherence_modules coherence_verify coherence_python_build coherence_python_test coherence_python_litmus coherence_benchmark_v2 coherence_benchmark_v3 coherence_benchmark_v4 coherence_hit_under_miss coherence_python_verify coherence_stress coherence_dense_set_stress coherence_rtl_mutation coherence_axi_python_build coherence_axi_python_test coherence_full_system_build coherence_full_system_smoke coherence_full_system_random coherence_full_system_mixed coherence_full_system_stress coherence_full_system_replay coherence_full_system_replay_trace coherence_full_system_replay_closure coherence_full_system_coverage coherence_full_system_checker_tests coherence_full_system_verify coherence_full_system_cross_closure coherence_full_system_evidence_gate coherence_python_coverage_close coherence_coverage_audit coherence_release_regression coherence_release_gate coherence_shared_line_engine coherence_python_code_coverage coherence_axi_python_code_coverage coherence_full_system_code_coverage coherence_python_code_coverage_all clean

formal: coherence_formal

fault_injection:
	@source $(ENV_SCRIPT); PYTHONPATH=.:./dv:./tests python3 -m dv.fault_injection.run

doctor:
	@source $(ENV_SCRIPT); echo "python: $$(command -v python3)"; python3 --version; \
	 echo "pytest: $$(command -v pytest || true)"; python3 -m pytest --version; \
	 python3 -c "import toffee, toffee_test; print('toffee: OK')"; \
	 echo "picker: $$(command -v picker)"; picker --version || true; \
	 echo "sby: $$(command -v sby)"; sby --version; \
	 echo "verilator: $$(command -v verilator)"; verilator --version

include mk/formal.mk mk/sv.mk mk/python.mk mk/full_system.mk mk/coverage.mk mk/concurrency.mk

coherence_modules: coherence_l1_array coherence_l2_array coherence_l1_controller coherence_directory coherence_directory_mshr_bank coherence_shared_line_engine coherence_request_arbiter coherence_snoop_arbiter coherence_cluster

coherence_verify:
	$(MAKE) coherence_modules coherence_bus_blocks coherence_axi_lint coherence_axi_e2e coherence_axi_backpressure && $(MAKE) coherence_formal && $(MAKE) coherence_regression && $(MAKE) coherence_python_verify coherence_axi_python_test coherence_stress coherence_dense_set_stress coherence_rtl_mutation coherence_benchmark_v4

# Remove transient build/trace outputs and ignored per-run reports while
# preserving tracked sign-off artifacts and the installed .tooling packages.
clean:
	rm -rf picker_out .pytest_cache reports/coherence/obj_dir
	find . -type d \( -name __pycache__ -o -name .pytest_cache \) -prune -exec rm -rf {} +
	rm -f *.dat *.fst *.vcd *.log *.tmp *.so *.a *.o
	git clean -fdX -- reports/coherence reports/formal reports/full_system
