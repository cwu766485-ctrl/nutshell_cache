# Code coverage, RTL FSM coverage and release gates (v1.3.2 policy, V1.6).
# Included from the top-level Makefile; shares its variables (SHELL, ENV_SCRIPT, COHERENCE_JOBS, PICKER).

# Verilator code coverage from the Picker/Toffee Python tests. Picker already
# builds the wrappers with -c; RTL_CODE_COV_DIR makes every DUT instance write
# its own raw .dat (see dv/coverage/code_coverage_capture.py). Each wrapper top
# is an independent dataset and is never merged with the SV testbench datasets.
# Functional-coverage/trace side outputs are redirected under PY_CODE_COV_DIR
# so these runs never overwrite the official functional evidence files.
# The report is generated even when a test fails; the target still exits nonzero.
PY_CODE_COV_DIR := reports/python_code_coverage

define py_code_cov_run
	@rm -rf $(PY_CODE_COV_DIR)/raw/$(1) $(PY_CODE_COV_DIR)/$(1)
	@mkdir -p $(PY_CODE_COV_DIR)/$(1)/side_outputs
	@source $(ENV_SCRIPT); rc=0; \
	 RTL_CODE_COV_DIR=$(PY_CODE_COV_DIR)/raw \
	 COHERENCE_COVERAGE_PATH=$(PY_CODE_COV_DIR)/$(1)/side_outputs/coherence_python_functional_coverage.json \
	 FULL_SYSTEM_COVERAGE_OUTPUT=$(PY_CODE_COV_DIR)/$(1)/side_outputs/full_system_coverage.json \
	 FULL_SYSTEM_TRACE_OUTPUT=$(PY_CODE_COV_DIR)/$(1)/side_outputs/full_system_trace.jsonl \
	 PYTHONPATH=.tooling:.:./dv:./tests python3 -m pytest -q $(2) \
	   2>&1 | tee $(PY_CODE_COV_DIR)/$(1)/pytest.log; rc=$${PIPESTATUS[0]}; \
	 PYTHONPATH=.:./dv python3 -m dv.coverage.python_code_coverage --dataset $(1) \
	   --raw-dir $(PY_CODE_COV_DIR)/raw/$(1) --out-dir $(PY_CODE_COV_DIR)/$(1) || rc=$$?; \
	 exit $$rc
endef

coherence_python_code_coverage: coherence_python_build
	$(call py_code_cov_run,coherent_python,-m "not benchmark" tests/coherence)

coherence_axi_python_code_coverage: coherence_axi_python_build
	$(call py_code_cov_run,line_axi_python,tests/axi/test_axi4_adapter_python.py)

coherence_full_system_code_coverage: coherence_full_system_build
	$(call py_code_cov_run,coherent_axi_python,tests/full_system)

coherence_python_code_coverage_all: coherence_python_code_coverage coherence_axi_python_code_coverage coherence_full_system_code_coverage

# Collect isolated native coverage for the AXI subsystem and key blocks. Each
# dataset stays separate because these tops elaborate different hierarchy and
# run different testcases; never sum their percentages into the subsystem run.
# The gap review reads the Python functional-coverage summary.
coherence_coverage_audit: coherence_regression coherence_python_coverage_close
	@bash scripts/run_coherence_coverage_audit.sh $(COHERENCE_JOBS)
	@PYTHONPATH=.:./dv python3 -m dv.coverage.coherence_gap_review
	@PYTHONPATH=.:./dv python3 -m dv.coverage.coverage_raw_runs
	@PYTHONPATH=.:./dv python3 -m dv.coverage.rtl_coverage_closure
	@PYTHONPATH=.:./dv python3 -m dv.coverage.rtl_coverage_dataset_manifest

# Exact required release regression set. A source fingerprint and per-command
# log/status are recorded so results cannot silently be reused after edits.
coherence_release_regression:
	@source $(ENV_SCRIPT); PYTHONPATH=.:./dv python3 scripts/run_rtl_release_regressions.py 2

# Raw hits are machine-attested against their exact source/dataset/test/checker
# contract. Zero-count points still need an individual current review decision;
# this target stays nonzero while any required zero point remains OPEN/BLOCKED.
coherence_release_gate:
	@PYTHONPATH=.:./dv python3 -m pytest -q tests/unit/test_rtl_release_gate.py tests/unit/test_coverage_manifest_and_gate.py
	@PYTHONPATH=.:./dv python3 -m dv.coverage.rtl_release_gate --check

.PHONY: coherence_rtl_fsm_coverage coherence_rtl_fsm_gate
coherence_rtl_fsm_coverage:
	@bash scripts/run_rtl_fsm_coverage.sh $(COHERENCE_JOBS)

# Optional sign-off gate for the independently measured FSM inventory.
coherence_rtl_fsm_gate:
	@bash scripts/run_rtl_fsm_coverage.sh $(COHERENCE_JOBS) --require-closure

.PHONY: coherence_v16_targeted_coverage coherence_v16_coverage_report coherence_v16_release_gate
coherence_v16_targeted_coverage:
	@bash scripts/run_v16_targeted_coverage.sh $(COHERENCE_JOBS)

coherence_v16_coverage_report:
	@source $(ENV_SCRIPT); PYTHONPATH=. python3 -m dv.coverage.v16_release

coherence_v16_release_gate:
	@source $(ENV_SCRIPT); PYTHONPATH=. python3 -m dv.coverage.v16_release --check

.PHONY: coherence_v16_release_regression
coherence_v16_release_regression:
	@source $(ENV_SCRIPT); PYTHONPATH=. python3 scripts/run_v16_regressions.py --jobs $(COHERENCE_JOBS)

.PHONY: coherence_v16_block_audit
coherence_v16_block_audit:
	@bash scripts/run_coherence_coverage_audit.sh $(COHERENCE_JOBS)

# V1.6 block coverage (Soft IP top, SRAM wrapper, L1/L2 arrays) and the
# release check using the v1.3.2 criteria. Memory-safe: one testbench at a time.
.PHONY: coherence_v16_block_coverage coherence_v16_release_check
coherence_v16_block_coverage:
	@bash scripts/run_v16_block_coverage.sh $(COHERENCE_JOBS)

coherence_v16_release_check:
	@source $(ENV_SCRIPT); python3 scripts/release_check.py
