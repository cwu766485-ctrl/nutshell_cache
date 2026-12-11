# Concurrency closure families R01-R06.
# Included from the top-level Makefile; shares its variables (SHELL, ENV_SCRIPT, COHERENCE_JOBS, PICKER).

# Concurrency closure (docs/dv/ai_assisted_concurrency_closure_testplan.md).
# Smoke defaults; override *_SEED_COUNT / *_EPISODES for the full campaign.
CONCURRENCY_REPORT := reports/full_system/concurrency_closure
R01_SEED_COUNT ?= 10
R01_EPISODES ?= 20
.PHONY: coherence_concurrency_r01
coherence_concurrency_r01: coherence_full_system_build
	@source $(ENV_SCRIPT); R01_SEED_COUNT=$(R01_SEED_COUNT) R01_EPISODES=$(R01_EPISODES) \
	  R01_REPORT_DIR=$(CONCURRENCY_REPORT)/r01 \
	  FULL_SYSTEM_COVERAGE_OUTPUT=$(CONCURRENCY_REPORT)/r01_full_system_coverage.json \
	  FULL_SYSTEM_TRACE_OUTPUT=$(CONCURRENCY_REPORT)/r01_trace.jsonl \
	  PYTHONPATH=.tooling:.:./dv:./tests \
	  python3 -m pytest -q tests/full_system/test_outstanding_saturation_random.py

R02_SEED_COUNT ?= 10
R02_EPISODES ?= 50
.PHONY: coherence_concurrency_r02
coherence_concurrency_r02: coherence_full_system_build
	@source $(ENV_SCRIPT); R02_SEED_COUNT=$(R02_SEED_COUNT) R02_EPISODES=$(R02_EPISODES) \
	  R02_REPORT_DIR=$(CONCURRENCY_REPORT)/r02 \
	  FULL_SYSTEM_COVERAGE_OUTPUT=$(CONCURRENCY_REPORT)/r02_full_system_coverage.json \
	  FULL_SYSTEM_TRACE_OUTPUT=$(CONCURRENCY_REPORT)/r02_trace.jsonl \
	  PYTHONPATH=.tooling:.:./dv:./tests \
	  python3 -m pytest -q tests/full_system/test_nonblocking_mix_random.py

R03_SEED_COUNT ?= 10
R03_EPISODES ?= 40
.PHONY: coherence_concurrency_r03
coherence_concurrency_r03: coherence_full_system_build
	@source $(ENV_SCRIPT); R03_SEED_COUNT=$(R03_SEED_COUNT) R03_EPISODES=$(R03_EPISODES) \
	  R03_REPORT_DIR=$(CONCURRENCY_REPORT)/r03 \
	  FULL_SYSTEM_COVERAGE_OUTPUT=$(CONCURRENCY_REPORT)/r03_full_system_coverage.json \
	  FULL_SYSTEM_TRACE_OUTPUT=$(CONCURRENCY_REPORT)/r03_trace.jsonl \
	  PYTHONPATH=.tooling:.:./dv:./tests \
	  python3 -m pytest -q tests/full_system/test_coherence_contention_random.py

R04_SEED_COUNT ?= 10
R04_EPISODES ?= 12
.PHONY: coherence_concurrency_r04
coherence_concurrency_r04: coherence_full_system_build
	@source $(ENV_SCRIPT); R04_SEED_COUNT=$(R04_SEED_COUNT) R04_EPISODES=$(R04_EPISODES) \
	  R04_REPORT_DIR=$(CONCURRENCY_REPORT)/r04 \
	  FULL_SYSTEM_COVERAGE_OUTPUT=$(CONCURRENCY_REPORT)/r04_full_system_coverage.json \
	  FULL_SYSTEM_TRACE_OUTPUT=$(CONCURRENCY_REPORT)/r04_trace.jsonl \
	  PYTHONPATH=.tooling:.:./dv:./tests \
	  python3 -m pytest -q -rxX tests/full_system/test_replacement_refill_random.py

R05_SEED_COUNT ?= 10
R05_EPISODES ?= 20
.PHONY: coherence_concurrency_r05
coherence_concurrency_r05: coherence_full_system_build
	@source $(ENV_SCRIPT); R05_SEED_COUNT=$(R05_SEED_COUNT) R05_EPISODES=$(R05_EPISODES) \
	  R05_REPORT_DIR=$(CONCURRENCY_REPORT)/r05 \
	  FULL_SYSTEM_COVERAGE_OUTPUT=$(CONCURRENCY_REPORT)/r05_full_system_coverage.json \
	  FULL_SYSTEM_TRACE_OUTPUT=$(CONCURRENCY_REPORT)/r05_trace.jsonl \
	  PYTHONPATH=.tooling:.:./dv:./tests \
	  python3 -m pytest -q -rxX tests/full_system/test_cross_agent_chaos_random.py

R06_SEED_COUNT ?= 10
R06_EPISODES ?= 24
.PHONY: coherence_concurrency_r06
coherence_concurrency_r06: coherence_full_system_build
	@source $(ENV_SCRIPT); R06_SEED_COUNT=$(R06_SEED_COUNT) R06_EPISODES=$(R06_EPISODES) \
	  R06_REPORT_DIR=$(CONCURRENCY_REPORT)/r06 \
	  FULL_SYSTEM_COVERAGE_OUTPUT=$(CONCURRENCY_REPORT)/r06_full_system_coverage.json \
	  FULL_SYSTEM_TRACE_OUTPUT=$(CONCURRENCY_REPORT)/r06_trace.jsonl \
	  PYTHONPATH=.tooling:.:./dv:./tests \
	  python3 -m pytest -q -rxX tests/full_system/test_error_reset_recovery_random.py

.PHONY: coherence_concurrency_all
coherence_concurrency_all: coherence_concurrency_r01 coherence_concurrency_r02 \
  coherence_concurrency_r03 coherence_concurrency_r04 coherence_concurrency_r05 \
  coherence_concurrency_r06
