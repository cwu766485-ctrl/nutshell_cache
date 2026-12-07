// 256 KiB, 8-way shared L2 tag/data and inclusive directory array.
// The array intentionally does not evict a live directory entry by itself:
// a full-set victim must first be back-invalidated by the subsystem controller.
//
// Data storage uses 8 single-port synchronous SRAMs (one per way, DEPTH = SETS*8,
// address = {set, beat}) wrapped by SramSpWrapper. Each way bank arbitrates
// between line_wr (highest priority) and round-robin readers {line_rd, gnt_rd[0],
// gnt_rd[1]}. Each reader maintains a 1-word output hold register so backpressure
// and same-way preemption never corrupt or drop a beat.
module SharedL2DirectoryArray #(
  parameter int SETS = 512,
  parameter int WAYS = 8,
  parameter int TAG_WIDTH = 17
) (
  input  logic clock,
  input  logic reset,

  // These byte-address ports carry full-line operations; [5:0] is offset-only.
  /* verilator lint_off UNUSEDSIGNAL */
  input  logic [31:0] lookup_addr,
  /* verilator lint_on UNUSEDSIGNAL */
  output logic lookup_hit,
  output logic [$clog2(WAYS)-1:0] lookup_way,
  output coherence_protocol_pkg::directory_state_t lookup_dir_state,
  output logic [1:0] lookup_sharers,
  output logic lookup_owner_id,

  // Metadata writes may update an existing line or allocate an invalid way.
  input  logic dir_write_valid,
  output logic dir_write_ready,
  /* verilator lint_off UNUSEDSIGNAL */
  input  logic [31:0] dir_write_line_addr,
  /* verilator lint_on UNUSEDSIGNAL */
  input  coherence_protocol_pkg::directory_state_t dir_write_state,
  input  logic [1:0] dir_write_sharers,
  input  logic dir_write_owner_id,

  // A miss allocator uses this information to request inclusion eviction.
  // No replacement occurs until the victim directory entry is explicitly
  // invalidated and its dirty owner data has been recovered.
  /* verilator lint_off UNUSEDSIGNAL */
  input  logic [31:0] alloc_addr,
  /* verilator lint_on UNUSEDSIGNAL */
  output logic alloc_victim_valid,
  output logic [$clog2(WAYS)-1:0] alloc_way,
  output logic [31:0] alloc_victim_addr,
  output coherence_protocol_pkg::directory_state_t alloc_victim_dir_state,
  output logic [1:0] alloc_victim_sharers,
  output logic alloc_victim_owner_id,
  output logic alloc_victim_dirty,

  // Called only after all recorded L1 copies of this inclusive entry have
  // been invalidated and any dirty owner line has been recovered.
  input  logic entry_invalidate_valid,
  output logic entry_invalidate_ready,
  /* verilator lint_off UNUSEDSIGNAL */
  input  logic [31:0] entry_invalidate_line_addr,
  /* verilator lint_on UNUSEDSIGNAL */
  input  logic mark_clean_valid,
  output logic mark_clean_ready,
  /* verilator lint_off UNUSEDSIGNAL */
  input  logic [31:0] mark_clean_line_addr,
  /* verilator lint_on UNUSEDSIGNAL */

  // Full-line writes are used for memory fills and owner SnoopData.
  input  logic line_wr_valid,
  output logic line_wr_ready,
  /* verilator lint_off UNUSEDSIGNAL */
  input  logic [31:0] line_wr_addr,
  /* verilator lint_on UNUSEDSIGNAL */
  input  logic line_wr_dirty,
  input  logic [2:0] line_wr_beat_idx,
  input  logic [63:0] line_wr_data,
  input  logic line_wr_last,

  // Serialized full-line read port for L2 victim writeback.
  input  logic line_rd_valid,
  output logic line_rd_ready,
  /* verilator lint_off UNUSEDSIGNAL */
  input  logic [31:0] line_rd_addr,
  // First beat of the line read (critical word first); 0 for victims.
  input  logic [2:0] line_rd_start_beat,
  /* verilator lint_on UNUSEDSIGNAL */
  output logic line_rd_hit,
  output logic line_data_valid,
  input  logic line_data_ready,
  output logic [2:0] line_data_beat_idx,
  output logic [63:0] line_data,
  output logic line_data_last,

  // Per-core grant read ports: each L1's data grant streams from its own
  // port, so the two cores' grant streams overlap instead of serializing on
  // the shared line engine. When both ports target the same way bank, the
  // per-way arbiter grants them round-robin.
  /* verilator lint_off UNUSEDSIGNAL */
  input  logic gnt_rd_valid [0:1],
  output logic gnt_rd_ready [0:1],
  input  logic [31:0] gnt_rd_addr [0:1],
  input  logic [2:0] gnt_rd_start_beat [0:1],
  /* verilator lint_on UNUSEDSIGNAL */
  output logic gnt_rd_hit [0:1],
  output logic gnt_data_valid [0:1],
  input  logic gnt_data_ready [0:1],
  output logic [2:0] gnt_data_beat_idx [0:1],
  output logic [63:0] gnt_data [0:1],
  output logic gnt_data_last [0:1],

  output logic protocol_error
);
  import coherence_protocol_pkg::*;
  localparam int SET_WIDTH = $clog2(SETS);
  localparam int WAY_WIDTH = $clog2(WAYS);
  localparam int SRAM_DEPTH = SETS * 8;
  localparam int SRAM_ADDR_W = SET_WIDTH + 3;

`ifndef SYNTHESIS
  logic valid_array [0:SETS-1][0:WAYS-1];
  logic [TAG_WIDTH-1:0] tag_array [0:SETS-1][0:WAYS-1];
  directory_state_t dir_state_array [0:SETS-1][0:WAYS-1];
  logic [1:0] sharer_array [0:SETS-1][0:WAYS-1];
  logic owner_array [0:SETS-1][0:WAYS-1];
  logic dirty_array [0:SETS-1][0:WAYS-1];
`endif
  logic [WAY_WIDTH-1:0] replacement_ptr [0:SETS-1];

  // Per-way metadata array signals
  logic [SET_WIDTH-1:0] lookup_set, write_set, alloc_set, rd_set;
  logic [TAG_WIDTH-1:0] lookup_tag, write_tag, alloc_tag, rd_tag;
  logic [SET_WIDTH-1:0] invalidate_set, clean_set;
  logic [TAG_WIDTH-1:0] invalidate_tag, clean_tag;
  logic [SET_WIDTH-1:0] meta_line_wr_set;
  logic [TAG_WIDTH-1:0] meta_line_wr_tag;
  logic [SET_WIDTH-1:0] meta_gnt_set [0:1];
  logic [TAG_WIDTH-1:0] meta_gnt_tag [0:1];

  logic [WAYS-1:0]               way_lookup_hit;
  logic [WAYS-1:0][1:0]          way_lookup_dir;
  logic [WAYS-1:0][1:0]          way_lookup_sharers;
  logic [WAYS-1:0]               way_lookup_owner;
  logic [WAYS-1:0]               way_write_hit;
  logic [WAYS-1:0]               way_write_free;
  logic [WAYS-1:0]               way_alloc_hit;
  logic [WAYS-1:0]               way_alloc_free;
  logic [WAYS-1:0]               way_victim_valid;
  logic [WAYS-1:0][TAG_WIDTH-1:0] way_victim_tag;
  logic [WAYS-1:0][1:0]          way_victim_dir;
  logic [WAYS-1:0][1:0]          way_victim_sharers;
  logic [WAYS-1:0]               way_victim_owner;
  logic [WAYS-1:0]               way_victim_dirty;
  logic [WAYS-1:0]      way_line_wr_hit;
  logic [WAYS-1:0]      way_line_wr_free;
  logic [WAYS-1:0]      way_rd_hit;
  logic [WAYS-1:0]      way_inv_hit;
  logic [WAYS-1:0]      way_inv_bad;
  logic [WAYS-1:0]      way_clean_hit;
  logic [WAYS-1:0]      way_gnt0_hit;
  logic [WAYS-1:0]      way_gnt1_hit;

  logic                 way_dir_wr_en      [0:WAYS-1];
  logic                 way_inv_en         [0:WAYS-1];
  logic                 way_clean_en       [0:WAYS-1];
  logic                 way_line_alloc_en  [0:WAYS-1];
  logic                 way_line_dirty_en  [0:WAYS-1];
  logic                 dir_write_bad;
  logic                 line_wr_dirty_q;

  // Per-way synchronous SRAM bank signals
  logic                  bank_en    [0:WAYS-1];
  logic                  bank_we    [0:WAYS-1];
  logic [SRAM_ADDR_W-1:0] bank_addr [0:WAYS-1];
  logic [63:0]           bank_wdata [0:WAYS-1];
  logic [63:0]           bank_rdata [0:WAYS-1];

  for (genvar w = 0; w < WAYS; w = w + 1) begin : g_meta_way
    L2MetaWayArray #(
      .SETS      (SETS),
      .TAG_WIDTH (TAG_WIDTH)
    ) u_meta_way (
      .clock                  (clock),
      .reset                  (reset),
      .lookup_set             (lookup_set),
      .lookup_tag             (lookup_tag),
      .write_set              (write_set),
      .write_tag              (write_tag),
      .alloc_set              (alloc_set),
      .alloc_tag              (alloc_tag),
      .line_wr_set            (meta_line_wr_set),
      .line_wr_tag            (meta_line_wr_tag),
      .rd_set                 (rd_set),
      .rd_tag                 (rd_tag),
      .inv_set                (invalidate_set),
      .inv_tag                (invalidate_tag),
      .clean_set              (clean_set),
      .clean_tag              (clean_tag),
      .gnt0_set               (meta_gnt_set[0]),
      .gnt0_tag               (meta_gnt_tag[0]),
      .gnt1_set               (meta_gnt_set[1]),
      .gnt1_tag               (meta_gnt_tag[1]),
      .lookup_hit             (way_lookup_hit[w]),
      .lookup_dir_state       (way_lookup_dir[w]),
      .lookup_sharers         (way_lookup_sharers[w]),
      .lookup_owner_id        (way_lookup_owner[w]),
      .write_hit              (way_write_hit[w]),
      .write_free             (way_write_free[w]),
      .alloc_hit              (way_alloc_hit[w]),
      .alloc_free             (way_alloc_free[w]),
      .alloc_victim_valid     (way_victim_valid[w]),
      .alloc_victim_tag       (way_victim_tag[w]),
      .alloc_victim_dir_state (way_victim_dir[w]),
      .alloc_victim_sharers   (way_victim_sharers[w]),
      .alloc_victim_owner_id  (way_victim_owner[w]),
      .alloc_victim_dirty     (way_victim_dirty[w]),
      .line_wr_hit            (way_line_wr_hit[w]),
      .line_wr_free           (way_line_wr_free[w]),
      .rd_hit                 (way_rd_hit[w]),
      .inv_hit                (way_inv_hit[w]),
      .inv_bad                (way_inv_bad[w]),
      .clean_hit              (way_clean_hit[w]),
      .gnt0_hit               (way_gnt0_hit[w]),
      .gnt1_hit               (way_gnt1_hit[w]),
      .dir_wr_en              (way_dir_wr_en[w]),
      .dir_write_state        (dir_write_state),
      .dir_write_sharers      (dir_write_sharers),
      .dir_write_owner_id     (dir_write_owner_id),
      .inv_en                 (way_inv_en[w]),
      .clean_en               (way_clean_en[w]),
      .line_alloc_en          (way_line_alloc_en[w]),
      .line_dirty_en          (way_line_dirty_en[w]),
      .line_dirty_val         (line_wr_dirty_q)
    );

`ifndef SYNTHESIS
    for (genvar gs = 0; gs < SETS; gs = gs + 1) begin : g_dbg_set
      assign valid_array[gs][w]     = u_meta_way.valid_q[gs];
      assign tag_array[gs][w]       = u_meta_way.tag_q[gs];
      assign dir_state_array[gs][w] = u_meta_way.dir_state_q[gs];
      assign sharer_array[gs][w]    = u_meta_way.sharer_q[gs];
      assign owner_array[gs][w]     = u_meta_way.owner_q[gs];
      assign dirty_array[gs][w]     = u_meta_way.dirty_q[gs];
    end
`endif
  end

  for (genvar w = 0; w < WAYS; w = w + 1) begin : g_data_bank
    SramSpWrapper #(
      .DEPTH      (SRAM_DEPTH),
      .DATA_WIDTH (64),
      .BYTE_WRITE (0)
    ) u_data_sram (
      .clk   (clock),
      .en    (bank_en[w]),
      .we    (bank_we[w]),
      .addr  (bank_addr[w]),
      .wmask (8'hFF),
      .wdata (bank_wdata[w]),
      .rdata (bank_rdata[w])
    );
  end

  logic write_hit, write_free_found;
  logic [WAY_WIDTH-1:0] write_way;
  logic alloc_hit, alloc_free_found;
  logic [WAY_WIDTH-1:0] alloc_free_way;
  logic line_wr_hit, line_wr_free_found;
  logic [WAY_WIDTH-1:0] line_wr_way;
  logic invalidate_hit;
  logic [WAY_WIDTH-1:0] invalidate_way;
  logic clean_hit;
  logic [WAY_WIDTH-1:0] clean_way;

  // line_wr state
  logic line_wr_pending_q;
  logic [31:6] line_wr_addr_q;
  logic [SET_WIDTH-1:0] line_wr_set_q;
  logic [WAY_WIDTH-1:0] line_wr_way_q;
  logic [2:0] line_wr_expected_beat_q;
  logic [2:0] line_wr_count_q;
  logic [7:0] line_wr_written_beats_q;
  logic line_wr_sram_fire;
  logic [WAY_WIDTH-1:0] line_wr_sram_way;

  // Shared line_rd streamer state (reader 2)
  logic line_rd_busy_q;
  logic [SET_WIDTH-1:0] line_rd_set_q;
  logic [WAY_WIDTH-1:0] line_rd_way_q;
  logic [2:0] line_rd_issue_beat_q;
  logic [3:0] line_rd_issue_count_q;
  logic line_rd_out_valid_q;
  logic [2:0] line_rd_out_beat_q;
  logic [2:0] line_rd_out_count_q;
  logic line_rd_fresh_q;
  logic line_rd_hold_valid_q;
  logic [63:0] line_rd_hold_q;
  logic [WAY_WIDTH-1:0] line_rd_hit_way;
  logic line_rd_want;
  logic [WAY_WIDTH-1:0] line_rd_req_way;
  logic [SRAM_ADDR_W-1:0] line_rd_req_sram_addr;
  logic line_rd_grant;

  // Per-core gnt_rd[0:1] streamer state (readers 0 and 1)
  logic gnt_busy_q [0:1];
  logic [SET_WIDTH-1:0] gnt_set_q [0:1];
  logic [WAY_WIDTH-1:0] gnt_way_q [0:1];
  logic [2:0] gnt_issue_beat_q [0:1];
  logic [3:0] gnt_issue_count_q [0:1];
  logic gnt_out_valid_q [0:1];
  logic [2:0] gnt_out_beat_q [0:1];
  logic [2:0] gnt_out_count_q [0:1];
  logic gnt_fresh_q [0:1];
  logic gnt_hold_valid_q [0:1];
  logic [63:0] gnt_hold_q [0:1];
  logic [SET_WIDTH-1:0] gnt_req_set [0:1];
  logic [TAG_WIDTH-1:0] gnt_req_tag [0:1];
  logic gnt_hit_comb [0:1];
  logic [WAY_WIDTH-1:0] gnt_hit_way_comb [0:1];
  logic gnt_want [0:1];
  logic [WAY_WIDTH-1:0] gnt_req_way [0:1];
  logic [SRAM_ADDR_W-1:0] gnt_req_sram_addr [0:1];
  logic gnt_grant [0:1];

  // Round-robin pointer across readers {0: gnt0, 1: gnt1, 2: line_rd}
  logic [1:0] rd_arb_rr_q;
  logic any_bank_conflict;

  integer i, j;

  assign lookup_set       = lookup_addr[6 +: SET_WIDTH];
  assign write_set        = dir_write_line_addr[6 +: SET_WIDTH];
  assign alloc_set        = alloc_addr[6 +: SET_WIDTH];
  assign rd_set           = line_rd_addr[6 +: SET_WIDTH];
  assign invalidate_set   = entry_invalidate_line_addr[6 +: SET_WIDTH];
  assign clean_set        = mark_clean_line_addr[6 +: SET_WIDTH];
  assign lookup_tag       = lookup_addr[6+SET_WIDTH +: TAG_WIDTH];
  assign write_tag        = dir_write_line_addr[6+SET_WIDTH +: TAG_WIDTH];
  assign alloc_tag        = alloc_addr[6+SET_WIDTH +: TAG_WIDTH];
  assign rd_tag           = line_rd_addr[6+SET_WIDTH +: TAG_WIDTH];
  assign invalidate_tag   = entry_invalidate_line_addr[6+SET_WIDTH +: TAG_WIDTH];
  assign clean_tag        = mark_clean_line_addr[6+SET_WIDTH +: TAG_WIDTH];
  assign meta_line_wr_set = line_wr_addr[6 +: SET_WIDTH];
  assign meta_line_wr_tag = line_wr_addr[6+SET_WIDTH +: TAG_WIDTH];
  assign meta_gnt_set[0]  = gnt_rd_addr[0][6 +: SET_WIDTH];
  assign meta_gnt_tag[0]  = gnt_rd_addr[0][6+SET_WIDTH +: TAG_WIDTH];
  assign meta_gnt_set[1]  = gnt_rd_addr[1][6 +: SET_WIDTH];
  assign meta_gnt_tag[1]  = gnt_rd_addr[1][6+SET_WIDTH +: TAG_WIDTH];

  always_comb begin

    lookup_hit = 1'b0;
    lookup_way = '0;
    lookup_dir_state = DIR_I;
    lookup_sharers = 2'b00;
    lookup_owner_id = 1'b0;
    write_hit = 1'b0;
    write_free_found = 1'b0;
    write_way = replacement_ptr[write_set];
    alloc_hit = 1'b0;
    alloc_free_found = 1'b0;
    alloc_free_way = replacement_ptr[alloc_set];
    line_wr_hit = 1'b0;
    line_wr_free_found = 1'b0;
    line_wr_way = replacement_ptr[line_wr_addr[6 +: SET_WIDTH]];
    line_rd_hit = 1'b0;
    line_rd_hit_way = '0;
    invalidate_hit = 1'b0;
    invalidate_way = '0;
    clean_hit = 1'b0;
    clean_way = '0;

    for (integer w = 0; w < WAYS; w = w + 1) begin
      if (way_lookup_hit[w]) begin
        lookup_hit = 1'b1;
        lookup_way = WAY_WIDTH'(w);
        lookup_dir_state = directory_state_t'(way_lookup_dir[w]);
        lookup_sharers = way_lookup_sharers[w];
        lookup_owner_id = way_lookup_owner[w];
      end
      if (way_write_hit[w]) begin
        write_hit = 1'b1;
        write_way = WAY_WIDTH'(w);
      end
      if (way_write_free[w]) begin
        write_free_found = 1'b1;
        write_way = WAY_WIDTH'(w);
      end
      if (way_alloc_hit[w])
        alloc_hit = 1'b1;
      if (way_alloc_free[w]) begin
        alloc_free_found = 1'b1;
        alloc_free_way = WAY_WIDTH'(w);
      end
      if (way_line_wr_hit[w]) begin
        line_wr_hit = 1'b1;
        line_wr_way = WAY_WIDTH'(w);
      end
      if (way_line_wr_free[w]) begin
        line_wr_free_found = 1'b1;
        line_wr_way = WAY_WIDTH'(w);
      end
      if (way_rd_hit[w]) begin
        line_rd_hit = 1'b1;
        line_rd_hit_way = WAY_WIDTH'(w);
      end
      if (way_inv_hit[w]) begin
        invalidate_hit = 1'b1;
        invalidate_way = WAY_WIDTH'(w);
      end
      if (way_clean_hit[w]) begin
        clean_hit = 1'b1;
        clean_way = WAY_WIDTH'(w);
      end
    end
    for (integer w = 0; w < WAYS; w = w + 1)
      if (way_write_hit[w])
        write_way = WAY_WIDTH'(w);
    for (integer w = 0; w < WAYS; w = w + 1)
      if (way_line_wr_hit[w])
        line_wr_way = WAY_WIDTH'(w);
    if (!alloc_hit && !alloc_free_found)
      alloc_way = replacement_ptr[alloc_set];
    else if (alloc_hit) begin
      alloc_way = '0;
      for (integer w = 0; w < WAYS; w = w + 1)
        if (way_alloc_hit[w])
          alloc_way = WAY_WIDTH'(w);
    end else
      alloc_way = alloc_free_way;

    alloc_victim_valid = !alloc_hit && !alloc_free_found &&
                         way_victim_valid[replacement_ptr[alloc_set]];
    alloc_victim_addr = alloc_victim_valid ?
      {way_victim_tag[replacement_ptr[alloc_set]], alloc_set, 6'b0} : 32'b0;
    alloc_victim_dir_state = alloc_victim_valid ?
      directory_state_t'(way_victim_dir[replacement_ptr[alloc_set]]) : DIR_I;
    alloc_victim_sharers = alloc_victim_valid ?
      way_victim_sharers[replacement_ptr[alloc_set]] : 2'b00;
    alloc_victim_owner_id = alloc_victim_valid ?
      way_victim_owner[replacement_ptr[alloc_set]] : 1'b0;
    alloc_victim_dirty = alloc_victim_valid ?
      way_victim_dirty[replacement_ptr[alloc_set]] : 1'b0;

    // Clearing the Directory state of an absent line is accepted and dropped:
    // it is the commit of a stale Put whose line an L2-victim eviction removed
    // first. It must neither wait for a free way nor allocate an entry.
    dir_write_ready = write_hit || write_free_found || (dir_write_state == DIR_I);
    entry_invalidate_ready = invalidate_hit;
    mark_clean_ready = clean_hit && !line_wr_pending_q;

    // Determine whether line_wr performs a valid SRAM write this cycle
    line_wr_sram_fire = !reset && line_wr_valid && line_wr_ready &&
      (!line_wr_pending_q ? (!line_wr_last && (line_wr_hit || line_wr_free_found)) :
        ((line_wr_addr[31:6] == line_wr_addr_q[31:6]) &&
         (line_wr_beat_idx == line_wr_expected_beat_q)));
    line_wr_sram_way = line_wr_pending_q ? line_wr_way_q : line_wr_way;

    // Shared line_rd port outputs and SRAM request
    line_rd_ready = !line_rd_busy_q;
    line_data_valid = line_rd_out_valid_q;
    line_data_beat_idx = line_rd_out_beat_q;
    line_data = line_rd_hold_valid_q ? line_rd_hold_q : bank_rdata[line_rd_way_q];
    line_data_last = (line_rd_out_count_q == 3'd7);

    if (!line_rd_busy_q) begin
      line_rd_want = !reset && line_rd_valid && line_rd_hit;
      line_rd_req_way = line_rd_hit_way;
      line_rd_req_sram_addr = {rd_set, line_rd_start_beat};
    end else begin
      line_rd_want = !reset && (line_rd_issue_count_q < 4'd8) &&
                     (!line_rd_out_valid_q ||
                      (line_data_ready && (line_rd_out_count_q != 3'd7)));
      line_rd_req_way = line_rd_way_q;
      line_rd_req_sram_addr = {line_rd_set_q, line_rd_issue_beat_q};
    end

    // Per-core grant read port lookups, outputs, and SRAM requests
    for (int gp = 0; gp < 2; gp++) begin
      gnt_req_set[gp] = gnt_rd_addr[gp][6 +: SET_WIDTH];
      gnt_req_tag[gp] = gnt_rd_addr[gp][6+SET_WIDTH +: TAG_WIDTH];
      gnt_hit_comb[gp] = 1'b0;
      gnt_hit_way_comb[gp] = '0;
      for (int w = 0; w < WAYS; w++) begin
        if ((gp == 0) ? way_gnt0_hit[w] : way_gnt1_hit[w]) begin
          gnt_hit_comb[gp] = 1'b1;
          gnt_hit_way_comb[gp] = WAY_WIDTH'(w);
        end
      end
      gnt_rd_ready[gp] = !gnt_busy_q[gp];
      gnt_rd_hit[gp] = gnt_hit_comb[gp];
      gnt_data_valid[gp] = gnt_out_valid_q[gp];
      gnt_data_beat_idx[gp] = gnt_out_beat_q[gp];
      gnt_data[gp] = gnt_hold_valid_q[gp] ? gnt_hold_q[gp] : bank_rdata[gnt_way_q[gp]];
      gnt_data_last[gp] = (gnt_out_count_q[gp] == 3'd7);

      if (!gnt_busy_q[gp]) begin
        // Wait if an active line_wr on the same set/way hasn't written beat 0 yet
        gnt_want[gp] = !reset && gnt_rd_valid[gp] && gnt_hit_comb[gp] &&
          !(line_wr_pending_q && (gnt_req_set[gp] == line_wr_set_q) &&
            (gnt_hit_way_comb[gp] == line_wr_way_q) &&
            !line_wr_written_beats_q[gnt_rd_start_beat[gp]]);
        gnt_req_way[gp] = gnt_hit_way_comb[gp];
        gnt_req_sram_addr[gp] = {gnt_req_set[gp], gnt_rd_start_beat[gp]};
      end else begin
        gnt_want[gp] = !reset && (gnt_issue_count_q[gp] < 4'd8) &&
          (!gnt_out_valid_q[gp] ||
           (gnt_data_ready[gp] && (gnt_out_count_q[gp] != 3'd7))) &&
          !(line_wr_pending_q && (gnt_set_q[gp] == line_wr_set_q) &&
            (gnt_way_q[gp] == line_wr_way_q) &&
            !line_wr_written_beats_q[gnt_issue_beat_q[gp]]);
        gnt_req_way[gp] = gnt_way_q[gp];
        gnt_req_sram_addr[gp] = {gnt_set_q[gp], gnt_issue_beat_q[gp]};
      end
    end

    // Per-way metadata write enables
    dir_write_bad = ((dir_write_state == DIR_I) &&
                     ((dir_write_sharers != 2'b00) || dir_write_owner_id)) ||
                    ((dir_write_state == DIR_S) &&
                     ((dir_write_sharers == 2'b00) || dir_write_owner_id)) ||
                    ((dir_write_state == DIR_U) && (dir_write_sharers != 2'b00));
    for (int w = 0; w < WAYS; w++) begin
      way_dir_wr_en[w]     = !reset && dir_write_valid && dir_write_ready && !dir_write_bad &&
                             (write_hit || (dir_write_state != DIR_I)) &&
                             (write_way == WAY_WIDTH'(w));
      way_inv_en[w]        = !reset && entry_invalidate_valid && entry_invalidate_ready &&
                             !way_inv_bad[w] && (invalidate_way == WAY_WIDTH'(w));
      way_clean_en[w]      = !reset && mark_clean_valid && mark_clean_ready &&
                             (clean_way == WAY_WIDTH'(w));
      way_line_alloc_en[w] = !reset && line_wr_valid && line_wr_ready &&
                             !line_wr_pending_q && !line_wr_last &&
                             !line_wr_hit && line_wr_free_found &&
                             (line_wr_way == WAY_WIDTH'(w));
      way_line_dirty_en[w] = !reset && line_wr_valid && line_wr_ready &&
                             line_wr_pending_q && line_wr_last &&
                             (line_wr_count_q == 3'd7) &&
                             (line_wr_way_q == WAY_WIDTH'(w));
    end

    // Per-way SRAM bank arbitration
    gnt_grant[0] = 1'b0;
    gnt_grant[1] = 1'b0;
    line_rd_grant = 1'b0;
    any_bank_conflict = 1'b0;

    for (int w = 0; w < WAYS; w++) begin
      logic wr_w, g0_w, g1_w, lr_w;
      int cnt_w;
      wr_w = line_wr_sram_fire && (line_wr_sram_way == WAY_WIDTH'(w));
      g0_w = gnt_want[0] && (gnt_req_way[0] == WAY_WIDTH'(w));
      g1_w = gnt_want[1] && (gnt_req_way[1] == WAY_WIDTH'(w));
      lr_w = line_rd_want && (line_rd_req_way == WAY_WIDTH'(w));
      cnt_w = (g0_w ? 1 : 0) + (g1_w ? 1 : 0) + (lr_w ? 1 : 0);

      bank_en[w] = 1'b0;
      bank_we[w] = 1'b0;
      bank_addr[w] = '0;
      bank_wdata[w] = line_wr_data;

      if (wr_w) begin
        bank_en[w] = 1'b1;
        bank_we[w] = 1'b1;
        bank_addr[w] = {line_wr_addr[6 +: SET_WIDTH], line_wr_beat_idx};
        if (cnt_w > 0) any_bank_conflict = 1'b1;
      end else if (cnt_w > 0) begin
        if (cnt_w > 1) any_bank_conflict = 1'b1;
        bank_en[w] = 1'b1;
        bank_we[w] = 1'b0;
        case (rd_arb_rr_q)
          2'd0: begin
            if (g0_w) begin
              bank_addr[w] = gnt_req_sram_addr[0];
              gnt_grant[0] = 1'b1;
            end else if (g1_w) begin
              bank_addr[w] = gnt_req_sram_addr[1];
              gnt_grant[1] = 1'b1;
            end else begin
              bank_addr[w] = line_rd_req_sram_addr;
              line_rd_grant = 1'b1;
            end
          end
          2'd1: begin
            if (g1_w) begin
              bank_addr[w] = gnt_req_sram_addr[1];
              gnt_grant[1] = 1'b1;
            end else if (lr_w) begin
              bank_addr[w] = line_rd_req_sram_addr;
              line_rd_grant = 1'b1;
            end else begin
              bank_addr[w] = gnt_req_sram_addr[0];
              gnt_grant[0] = 1'b1;
            end
          end
          default: begin
            if (lr_w) begin
              bank_addr[w] = line_rd_req_sram_addr;
              line_rd_grant = 1'b1;
            end else if (g0_w) begin
              bank_addr[w] = gnt_req_sram_addr[0];
              gnt_grant[0] = 1'b1;
            end else begin
              bank_addr[w] = gnt_req_sram_addr[1];
              gnt_grant[1] = 1'b1;
            end
          end
        endcase
      end
    end
  end

  assign line_wr_ready = line_wr_pending_q ? 1'b1 : (line_wr_hit || line_wr_free_found);

  always_ff @(posedge clock) begin
    if (reset) begin
      line_wr_pending_q <= 1'b0;
      line_wr_addr_q <= '0;
      line_wr_set_q <= '0;
      line_wr_way_q <= '0;
      line_wr_dirty_q <= 1'b0;
      line_wr_expected_beat_q <= '0;
      line_wr_count_q <= '0;
      line_wr_written_beats_q <= 8'd0;

      line_rd_busy_q <= 1'b0;
      line_rd_set_q <= '0;
      line_rd_way_q <= '0;
      line_rd_issue_beat_q <= '0;
      line_rd_issue_count_q <= '0;
      line_rd_out_valid_q <= 1'b0;
      line_rd_out_beat_q <= '0;
      line_rd_out_count_q <= '0;
      line_rd_fresh_q <= 1'b0;
      line_rd_hold_valid_q <= 1'b0;
      line_rd_hold_q <= '0;

      rd_arb_rr_q <= 2'd0;
      protocol_error <= 1'b0;
      for (i = 0; i < SETS; i = i + 1) begin
        replacement_ptr[i] <= '0;
      end
    end else begin
      if (any_bank_conflict) begin
        rd_arb_rr_q <= (rd_arb_rr_q == 2'd2) ? 2'd0 : (rd_arb_rr_q + 2'd1);
      end

      if (dir_write_valid && dir_write_ready && dir_write_bad) begin
        protocol_error <= 1'b1;
      end

      if (entry_invalidate_valid && entry_invalidate_ready &&
          way_inv_bad[invalidate_way]) begin
        protocol_error <= 1'b1;
      end

      // Line writes may start at any beat (owner data streams the
      // requester's critical word first) and wrap; the eighth beat is LAST.
      if (line_wr_valid && line_wr_ready) begin
        if (!line_wr_pending_q) begin
          if (line_wr_last) begin
            protocol_error <= 1'b1;
          end else begin
            line_wr_count_q <= 3'd1;
            line_wr_addr_q <= line_wr_addr[31:6];
            line_wr_set_q <= line_wr_addr[6 +: SET_WIDTH];
            line_wr_way_q <= line_wr_hit ? line_wr_way :
                             line_wr_free_found ? line_wr_way : '0;
            line_wr_dirty_q <= line_wr_dirty;
            line_wr_expected_beat_q <= line_wr_beat_idx + 3'd1;
            line_wr_pending_q <= 1'b1;
            line_wr_written_beats_q <= (8'd1 << line_wr_beat_idx);
            if (!line_wr_hit && !line_wr_free_found)
              protocol_error <= 1'b1;
          end
        end else if ((line_wr_addr[31:6] != line_wr_addr_q[31:6]) ||
                     (line_wr_beat_idx != line_wr_expected_beat_q) ||
                     (line_wr_last != (line_wr_count_q == 3'd7))) begin
          protocol_error <= 1'b1;
        end else begin
          line_wr_expected_beat_q <= line_wr_beat_idx + 3'd1;
          line_wr_count_q <= line_wr_count_q + 3'd1;
          line_wr_written_beats_q <= line_wr_written_beats_q | (8'd1 << line_wr_beat_idx);
        end
        if (line_wr_pending_q && line_wr_last &&
            (line_wr_count_q == 3'd7)) begin
          line_wr_pending_q <= 1'b0;
          line_wr_written_beats_q <= 8'd0;
          replacement_ptr[line_wr_addr[6 +: SET_WIDTH]] <=
            line_wr_way_q + 1'b1;
        end
      end

      // Shared line_rd synchronous SRAM streamer
      if (line_rd_out_valid_q && !line_data_ready && line_rd_fresh_q) begin
        line_rd_hold_q <= bank_rdata[line_rd_way_q];
        line_rd_hold_valid_q <= 1'b1;
        line_rd_fresh_q <= 1'b0;
      end

      if (!line_rd_busy_q) begin
        if (line_rd_valid && line_rd_ready && line_rd_hit) begin
          line_rd_busy_q <= 1'b1;
          line_rd_set_q <= rd_set;
          line_rd_way_q <= line_rd_hit_way;
          line_rd_hold_valid_q <= 1'b0;
          if (line_rd_grant) begin
            line_rd_issue_beat_q <= line_rd_start_beat + 3'd1;
            line_rd_issue_count_q <= 4'd1;
            line_rd_out_valid_q <= 1'b1;
            line_rd_out_beat_q <= line_rd_start_beat;
            line_rd_out_count_q <= 3'd0;
            line_rd_fresh_q <= 1'b1;
          end else begin
            line_rd_issue_beat_q <= line_rd_start_beat;
            line_rd_issue_count_q <= 4'd0;
            line_rd_out_valid_q <= 1'b0;
            line_rd_out_beat_q <= line_rd_start_beat;
            line_rd_out_count_q <= 3'd0;
            line_rd_fresh_q <= 1'b0;
          end
        end
      end else begin
        if (line_rd_out_valid_q && line_data_ready && (line_rd_out_count_q == 3'd7)) begin
          line_rd_busy_q <= 1'b0;
          line_rd_out_valid_q <= 1'b0;
          line_rd_fresh_q <= 1'b0;
          line_rd_hold_valid_q <= 1'b0;
          line_rd_issue_beat_q <= '0;
          line_rd_issue_count_q <= '0;
          line_rd_out_beat_q <= '0;
          line_rd_out_count_q <= '0;
        end else if (line_rd_grant) begin
          line_rd_issue_beat_q <= line_rd_issue_beat_q + 3'd1;
          line_rd_issue_count_q <= line_rd_issue_count_q + 4'd1;
          line_rd_out_valid_q <= 1'b1;
          line_rd_out_beat_q <= line_rd_issue_beat_q;
          line_rd_out_count_q <= line_rd_issue_count_q[2:0];
          line_rd_fresh_q <= 1'b1;
          line_rd_hold_valid_q <= 1'b0;
        end else if (line_rd_out_valid_q && line_data_ready) begin
          line_rd_out_valid_q <= 1'b0;
          line_rd_fresh_q <= 1'b0;
          line_rd_hold_valid_q <= 1'b0;
        end
      end
    end
  end

  // ------------------------------------------------------------------
  // Grant read ports (same wrap/count protocol with synchronous SRAM).
  for (genvar gp = 0; gp < 2; gp++) begin : g_gnt_port
    always_ff @(posedge clock) begin
      if (reset) begin
        gnt_busy_q[gp] <= 1'b0;
        gnt_set_q[gp] <= '0;
        gnt_way_q[gp] <= '0;
        gnt_issue_beat_q[gp] <= '0;
        gnt_issue_count_q[gp] <= '0;
        gnt_out_valid_q[gp] <= 1'b0;
        gnt_out_beat_q[gp] <= '0;
        gnt_out_count_q[gp] <= '0;
        gnt_fresh_q[gp] <= 1'b0;
        gnt_hold_valid_q[gp] <= 1'b0;
        gnt_hold_q[gp] <= '0;
      end else begin
        if (gnt_out_valid_q[gp] && !gnt_data_ready[gp] && gnt_fresh_q[gp]) begin
          gnt_hold_q[gp] <= bank_rdata[gnt_way_q[gp]];
          gnt_hold_valid_q[gp] <= 1'b1;
          gnt_fresh_q[gp] <= 1'b0;
        end

        if (!gnt_busy_q[gp]) begin
          if (gnt_rd_valid[gp] && gnt_rd_ready[gp] && gnt_hit_comb[gp]) begin
            gnt_busy_q[gp] <= 1'b1;
            gnt_set_q[gp] <= gnt_req_set[gp];
            gnt_way_q[gp] <= gnt_hit_way_comb[gp];
            gnt_hold_valid_q[gp] <= 1'b0;
            if (gnt_grant[gp]) begin
              gnt_issue_beat_q[gp] <= gnt_rd_start_beat[gp] + 3'd1;
              gnt_issue_count_q[gp] <= 4'd1;
              gnt_out_valid_q[gp] <= 1'b1;
              gnt_out_beat_q[gp] <= gnt_rd_start_beat[gp];
              gnt_out_count_q[gp] <= 3'd0;
              gnt_fresh_q[gp] <= 1'b1;
            end else begin
              gnt_issue_beat_q[gp] <= gnt_rd_start_beat[gp];
              gnt_issue_count_q[gp] <= 4'd0;
              gnt_out_valid_q[gp] <= 1'b0;
              gnt_out_beat_q[gp] <= gnt_rd_start_beat[gp];
              gnt_out_count_q[gp] <= 3'd0;
              gnt_fresh_q[gp] <= 1'b0;
            end
          end
        end else begin
          if (gnt_out_valid_q[gp] && gnt_data_ready[gp] &&
              (gnt_out_count_q[gp] == 3'd7)) begin
            gnt_busy_q[gp] <= 1'b0;
            gnt_out_valid_q[gp] <= 1'b0;
            gnt_fresh_q[gp] <= 1'b0;
            gnt_hold_valid_q[gp] <= 1'b0;
            gnt_issue_beat_q[gp] <= '0;
            gnt_issue_count_q[gp] <= '0;
            gnt_out_beat_q[gp] <= '0;
            gnt_out_count_q[gp] <= '0;
          end else if (gnt_grant[gp]) begin
            gnt_issue_beat_q[gp] <= gnt_issue_beat_q[gp] + 3'd1;
            gnt_issue_count_q[gp] <= gnt_issue_count_q[gp] + 4'd1;
            gnt_out_valid_q[gp] <= 1'b1;
            gnt_out_beat_q[gp] <= gnt_issue_beat_q[gp];
            gnt_out_count_q[gp] <= gnt_issue_count_q[gp][2:0];
            gnt_fresh_q[gp] <= 1'b1;
            gnt_hold_valid_q[gp] <= 1'b0;
          end else if (gnt_out_valid_q[gp] && gnt_data_ready[gp]) begin
            gnt_out_valid_q[gp] <= 1'b0;
            gnt_fresh_q[gp] <= 1'b0;
            gnt_hold_valid_q[gp] <= 1'b0;
          end
        end
      end
    end
  end
endmodule
