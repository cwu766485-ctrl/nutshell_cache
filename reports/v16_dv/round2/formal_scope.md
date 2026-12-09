# V1.6 Round 2 formal scope

The standard system SWMR harness stopped at elaboration. Yosys-slang implicitly defines
`SYNTHESIS`, so the V1.6 L2 metadata debug mirrors named by the harness are absent.
The missing hierarchical references are valid, tag, directory state, owner and sharer.
The standard result provides no bounded or unbounded SWMR conclusion.
[Standard failure log](evidence/formal-swmr-standard.log.gz)

The diagnostic configuration adds `--no-synthesis-define` to enable the existing monitor
aliases. It uses the same module sources, the same harness and the same depth-40 configuration.
The result applies to the behavioral configuration with the debug mirrors and remains
separate from the standard gate. [Diagnostic SBY configuration](evidence/swmr_with_metadata_observers.sby)

The induction proof for the two integrated legacy Grant points has a separate obligation and uses
actual RTL connections. [Grant scope and proof](waiver_proof.md)


The observed AXI adapter BMC log had reached frame 18 and the observer-enabled system
diagnostic had reached frame 30 at evidence capture. Neither run had supplied a terminal result
at that point. These snapshots grant no coverage exclusion.
[AXI BMC log](evidence/formal-system-direct.log.gz) · [SWMR diagnostic log](evidence/formal-swmr-observers.log.gz)

The independent AXI adapter cover task reached all three configured targets at steps 6, 8 and 20. [AXI cover log](evidence/formal-axi-cover.log.gz)
