// Closure100: CpuMmioRouter structural invariants, all inputs free.
module cpu_mmio_router_closure_props (
  input logic clock,
  input logic reset,
  input logic [1:0] mmio_state_q
);
  logic init_q = 1'b1;
  always @(posedge clock) init_q <= 1'b0;
  always @* if (init_q) assume (reset);
  // mmio_state_q is only assigned MMIO_IDLE..MMIO_WAIT_RESP (0..2): default (line 162) unreachable.
  always @(posedge clock) if (!reset) assert (mmio_state_q <= 2'd2);
endmodule

bind CpuMmioRouter cpu_mmio_router_closure_props closure_props (.clock(clock), .reset(reset), .mmio_state_q(2'(mmio_state_q)));
