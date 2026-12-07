// Single-way metadata and directory state storage for SharedL2DirectoryArray.
// Instantiated WAYS times so ASIC synthesis compiles one compact way slice
// (~12.3k FFs) once and links it across all ways without flattening 8x512 sets.
module L2MetaWayArray #(
  parameter int SETS      = 512,
  parameter int TAG_WIDTH = 17,
  parameter int SET_WIDTH = (SETS < 2) ? 1 : $clog2(SETS)
) (
  input  logic                                    clock,
  input  logic                                    reset,

  // Combinational probe addresses & tags
  input  logic [SET_WIDTH-1:0]                    lookup_set,
  input  logic [TAG_WIDTH-1:0]                    lookup_tag,
  input  logic [SET_WIDTH-1:0]                    write_set,
  input  logic [TAG_WIDTH-1:0]                    write_tag,
  input  logic [SET_WIDTH-1:0]                    alloc_set,
  input  logic [TAG_WIDTH-1:0]                    alloc_tag,
  input  logic [SET_WIDTH-1:0]                    line_wr_set,
  input  logic [TAG_WIDTH-1:0]                    line_wr_tag,
  input  logic [SET_WIDTH-1:0]                    rd_set,
  input  logic [TAG_WIDTH-1:0]                    rd_tag,
  input  logic [SET_WIDTH-1:0]                    inv_set,
  input  logic [TAG_WIDTH-1:0]                    inv_tag,
  input  logic [SET_WIDTH-1:0]                    clean_set,
  input  logic [TAG_WIDTH-1:0]                    clean_tag,
  input  logic [SET_WIDTH-1:0]                    gnt0_set,
  input  logic [TAG_WIDTH-1:0]                    gnt0_tag,
  input  logic [SET_WIDTH-1:0]                    gnt1_set,
  input  logic [TAG_WIDTH-1:0]                    gnt1_tag,

  // Combinational probe results
  output logic                                    lookup_hit,
  output coherence_protocol_pkg::directory_state_t lookup_dir_state,
  output logic [1:0]                              lookup_sharers,
  output logic                                    lookup_owner_id,
  output logic                                    write_hit,
  output logic                                    write_free,
  output logic                                    alloc_hit,
  output logic                                    alloc_free,
  output logic                                    alloc_victim_valid,
  output logic [TAG_WIDTH-1:0]                    alloc_victim_tag,
  output coherence_protocol_pkg::directory_state_t alloc_victim_dir_state,
  output logic [1:0]                              alloc_victim_sharers,
  output logic                                    alloc_victim_owner_id,
  output logic                                    alloc_victim_dirty,
  output logic                                    line_wr_hit,
  output logic                                    line_wr_free,
  output logic                                    rd_hit,
  output logic                                    inv_hit,
  output logic                                    inv_bad,
  output logic                                    clean_hit,
  output logic                                    gnt0_hit,
  output logic                                    gnt1_hit,

  // Synchronous write enables & payloads (mutually qualified in parent)
  input  logic                                    dir_wr_en,
  input  coherence_protocol_pkg::directory_state_t dir_write_state,
  input  logic [1:0]                              dir_write_sharers,
  input  logic                                    dir_write_owner_id,
  input  logic                                    inv_en,
  input  logic                                    clean_en,
  input  logic                                    line_alloc_en,
  input  logic                                    line_dirty_en,
  input  logic                                    line_dirty_val
);
  import coherence_protocol_pkg::*;

  logic             valid_q     [0:SETS-1];
  logic [TAG_WIDTH-1:0] tag_q   [0:SETS-1];
  directory_state_t dir_state_q [0:SETS-1];
  logic [1:0]       sharer_q    [0:SETS-1];
  logic             owner_q     [0:SETS-1];
  logic             dirty_q     [0:SETS-1];

  assign lookup_hit             = valid_q[lookup_set] && (tag_q[lookup_set] == lookup_tag);
  assign lookup_dir_state       = dir_state_q[lookup_set];
  assign lookup_sharers         = sharer_q[lookup_set];
  assign lookup_owner_id        = owner_q[lookup_set];

  assign write_hit              = valid_q[write_set] && (tag_q[write_set] == write_tag);
  assign write_free             = !valid_q[write_set];

  assign alloc_hit              = valid_q[alloc_set] && (tag_q[alloc_set] == alloc_tag);
  assign alloc_free             = !valid_q[alloc_set];
  assign alloc_victim_valid     = valid_q[alloc_set];
  assign alloc_victim_tag       = tag_q[alloc_set];
  assign alloc_victim_dir_state = dir_state_q[alloc_set];
  assign alloc_victim_sharers   = sharer_q[alloc_set];
  assign alloc_victim_owner_id  = owner_q[alloc_set];
  assign alloc_victim_dirty     = dirty_q[alloc_set];

  assign line_wr_hit            = valid_q[line_wr_set] && (tag_q[line_wr_set] == line_wr_tag);
  assign line_wr_free           = !valid_q[line_wr_set];

  assign rd_hit                 = valid_q[rd_set] && (tag_q[rd_set] == rd_tag);

  assign inv_hit                = valid_q[inv_set] && (tag_q[inv_set] == inv_tag);
  assign inv_bad                = (dir_state_q[inv_set] != DIR_I) ||
                                  (sharer_q[inv_set] != 2'b00) ||
                                  dirty_q[inv_set];

  assign clean_hit              = valid_q[clean_set] && (tag_q[clean_set] == clean_tag);
  assign gnt0_hit               = valid_q[gnt0_set] && (tag_q[gnt0_set] == gnt0_tag);
  assign gnt1_hit               = valid_q[gnt1_set] && (tag_q[gnt1_set] == gnt1_tag);

  integer i;
  always_ff @(posedge clock) begin
    if (reset) begin
      for (i = 0; i < SETS; i = i + 1) begin
        valid_q[i]     <= 1'b0;
        tag_q[i]       <= '0;
        dir_state_q[i] <= DIR_I;
        sharer_q[i]    <= 2'b00;
        owner_q[i]     <= 1'b0;
        dirty_q[i]     <= 1'b0;
      end
    end else begin
      if (dir_wr_en) begin
        valid_q[write_set]     <= 1'b1;
        tag_q[write_set]       <= write_tag;
        dir_state_q[write_set] <= dir_write_state;
        sharer_q[write_set]    <= dir_write_sharers;
        owner_q[write_set]     <= dir_write_owner_id;
      end

      if (inv_en) begin
        valid_q[inv_set]     <= 1'b0;
        dir_state_q[inv_set] <= DIR_I;
        sharer_q[inv_set]    <= 2'b00;
        owner_q[inv_set]     <= 1'b0;
        dirty_q[inv_set]     <= 1'b0;
      end

      if (clean_en) begin
        dirty_q[clean_set] <= 1'b0;
      end

      if (line_alloc_en) begin
        valid_q[line_wr_set]     <= 1'b1;
        tag_q[line_wr_set]       <= line_wr_tag;
        dir_state_q[line_wr_set] <= DIR_I;
        sharer_q[line_wr_set]    <= 2'b00;
        owner_q[line_wr_set]     <= 1'b0;
        dirty_q[line_wr_set]     <= 1'b0;
      end

      if (line_dirty_en) begin
        dirty_q[line_wr_set] <= line_dirty_val;
      end
    end
  end
endmodule
