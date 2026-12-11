# SymbiYosys formal gates.
# Included from the top-level Makefile; shares its variables (SHELL, ENV_SCRIPT, COHERENCE_JOBS, PICKER).

coherence_formal:
	@mkdir -p reports/formal
	@source $(ENV_SCRIPT); \
	 sby -f -d reports/formal/coherence_request_arbiter formal/coherence_request_arbiter.sby && \
	 sby -f -d reports/formal/coherence_snoop_arbiter formal/coherence_snoop_arbiter.sby && \
	 sby -f -d reports/formal/coherence_directory formal/coherence_directory.sby && \
	 sby -f -d reports/formal/coherence_directory_mshr_bank formal/coherence_directory_mshr_bank.sby && \
	 sby -f -d reports/formal/coherence_directory_mshr_bank_cover formal/coherence_directory_mshr_bank_cover.sby && \
	 sby -f -d reports/formal/coherence_directory_progress formal/coherence_directory_progress.sby && \
	 sby -f -d reports/formal/coherence_l1_controller formal/coherence_l1_controller.sby

# Long-running formal targets (tens of minutes each): system-level MESI
# invariants on the reduced-geometry subsystem and AXI4 master compliance with
# end-to-end write-data integrity.
coherence_formal_system:
	@mkdir -p reports/formal
	@source $(ENV_SCRIPT); \
	 sby -f -d reports/formal/axi4_adapter_bmc formal/axi4_adapter.sby bmc && \
	 sby -f -d reports/formal/axi4_adapter_cover formal/axi4_adapter.sby cover && \
	 sby -f -d reports/formal/coherence_subsystem_swmr_bmc formal/coherence_subsystem_swmr.sby bmc
