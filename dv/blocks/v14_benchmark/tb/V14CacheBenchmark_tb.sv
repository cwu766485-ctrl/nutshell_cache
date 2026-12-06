`timescale 1ns/1ps

module V14CacheBenchmark_tb;
  import coherence_protocol_pkg::*;

  localparam int TXN_W = 3;
  localparam int NUM_MSHRS = 4;

  logic clock = 1'b0;
  always #5 clock = ~clock;
  logic reset;

  logic        cpu_req_valid  [0:1];
  logic        cpu_req_ready  [0:1];
  logic [31:0] cpu_req_addr   [0:1];
  logic        cpu_req_write  [0:1];
  logic [7:0]  cpu_req_wmask  [0:1];
  logic [63:0] cpu_req_wdata  [0:1];
  logic        cpu_resp_valid [0:1];
  logic        cpu_resp_ready [0:1];
  logic [31:0] cpu_resp_addr  [0:1];
  logic        cpu_resp_write [0:1];
  logic [63:0] cpu_resp_rdata [0:1];
  logic [TXN_W-1:0] cpu_resp_txn_id [0:1];

  logic        mmio_req_valid, mmio_req_write, mmio_resp_ready;
  logic [31:0] mmio_req_addr;
  logic [2:0]  mmio_req_size;
  logic [7:0]  mmio_req_wmask;
  logic [63:0] mmio_req_wdata;

  logic        mem_rd_req_valid, mem_rd_req_ready;
  logic [31:0] mem_rd_req_addr;
  logic [TXN_W-1:0] mem_rd_req_txn_id;
  logic        mem_rd_data_valid, mem_rd_data_ready, mem_rd_data_last;
  logic [TXN_W-1:0] mem_rd_data_txn_id;
  logic [2:0]  mem_rd_data_beat_idx;
  logic [63:0] mem_rd_data;

  logic        mem_wr_req_valid, mem_wr_req_ready;
  logic [31:0] mem_wr_req_addr;
  logic [TXN_W-1:0] mem_wr_req_txn_id;
  logic        mem_wr_data_valid, mem_wr_data_ready, mem_wr_data_last;
  logic [TXN_W-1:0] mem_wr_data_txn_id;
  logic [2:0]  mem_wr_data_beat_idx;
  logic [63:0] mem_wr_data;
  logic        mem_wr_rsp_valid, mem_wr_rsp_ready;
  logic [TXN_W-1:0] mem_wr_rsp_txn_id;

  logic fatal_error;
  logic [1:0] perf_hit_event, perf_miss_event, perf_snoop_event;
  logic       perf_dirty_writeback_event, perf_l2_refill_hit_event, perf_l2_refill_miss_event;

  CoherentCacheSubsystem #(
    .TXN_ID_WIDTH(TXN_W),
    .NUM_MSHRS   (NUM_MSHRS),
    .L1_SETS     (128),
    .L2_SETS     (512)
  ) dut (
    .clock                        (clock),
    .reset                        (reset),
    .external_fatal_error         (1'b0),
    .cpu_req_valid                (cpu_req_valid),
    .cpu_req_ready                (cpu_req_ready),
    .cpu_req_addr                 (cpu_req_addr),
    .cpu_req_write                (cpu_req_write),
    .cpu_req_wmask                (cpu_req_wmask),
    .cpu_req_wdata                (cpu_req_wdata),
    .cpu_resp_valid               (cpu_resp_valid),
    .cpu_resp_ready               (cpu_resp_ready),
    .cpu_resp_addr                (cpu_resp_addr),
    .cpu_resp_write               (cpu_resp_write),
    .cpu_resp_rdata               (cpu_resp_rdata),
    .cpu_resp_txn_id              (cpu_resp_txn_id),
    .mmio_req_valid               (mmio_req_valid),
    .mmio_req_ready               (1'b1),
    .mmio_req_addr                (mmio_req_addr),
    .mmio_req_size                (mmio_req_size),
    .mmio_req_write               (mmio_req_write),
    .mmio_req_wmask               (mmio_req_wmask),
    .mmio_req_wdata               (mmio_req_wdata),
    .mmio_resp_valid              (1'b0),
    .mmio_resp_ready              (mmio_resp_ready),
    .mmio_resp_rdata              (64'd0),
    .mem_rd_req_valid             (mem_rd_req_valid),
    .mem_rd_req_ready             (mem_rd_req_ready),
    .mem_rd_req_addr              (mem_rd_req_addr),
    .mem_rd_req_txn_id            (mem_rd_req_txn_id),
    .mem_rd_data_valid            (mem_rd_data_valid),
    .mem_rd_data_ready            (mem_rd_data_ready),
    .mem_rd_data_txn_id           (mem_rd_data_txn_id),
    .mem_rd_data_beat_idx         (mem_rd_data_beat_idx),
    .mem_rd_data                  (mem_rd_data),
    .mem_rd_data_last             (mem_rd_data_last),
    .mem_rd_data_error            (1'b0),
    .mem_wr_req_valid             (mem_wr_req_valid),
    .mem_wr_req_ready             (mem_wr_req_ready),
    .mem_wr_req_addr              (mem_wr_req_addr),
    .mem_wr_req_txn_id            (mem_wr_req_txn_id),
    .mem_wr_data_valid            (mem_wr_data_valid),
    .mem_wr_data_ready            (mem_wr_data_ready),
    .mem_wr_data_txn_id           (mem_wr_data_txn_id),
    .mem_wr_data_beat_idx         (mem_wr_data_beat_idx),
    .mem_wr_data                  (mem_wr_data),
    .mem_wr_data_last             (mem_wr_data_last),
    .mem_wr_rsp_valid             (mem_wr_rsp_valid),
    .mem_wr_rsp_ready             (mem_wr_rsp_ready),
    .mem_wr_rsp_txn_id            (mem_wr_rsp_txn_id),
    .mem_wr_rsp_error             (1'b0),
    .l2_victim_valid              (),
    .l2_victim_addr               (),
    .l2_victim_dir_state          (),
    .l2_victim_sharers            (),
    .l2_victim_owner_id           (),
    .l2_victim_dirty              (),
    .l1_victim_valid              (),
    .l1_victim_addr               (),
    .l1_victim_state              (),
    .l1_controller_protocol_error (),
    .l1_array_protocol_error      (),
    .directory_protocol_error     (),
    .directory_protocol_error_code(),
    .l2_protocol_error            (),
    .memory_adapter_protocol_error(),
    .memory_adapter_error         (),
    .fatal_error                  (fatal_error),
    .mmio_protocol_error          (),
    .perf_hit_event               (perf_hit_event),
    .perf_miss_event              (perf_miss_event),
    .perf_snoop_event             (perf_snoop_event),
    .perf_dirty_writeback_event   (perf_dirty_writeback_event),
    .perf_inflight                (),
    .perf_access_complete_event   (),
    .perf_l2_refill_hit_event     (perf_l2_refill_hit_event),
    .perf_l2_refill_miss_event    (perf_l2_refill_miss_event)
  );

  // -------------------------------------------------------------------------
  // Multi-slot backing memory model (supports 4 concurrent reads & writes)
  int mem_delay_cycles = 2;
  logic [63:0] mem_store [logic [28:0]];

  typedef struct {
    bit          active;
    logic [31:0] addr;
    logic [TXN_W-1:0] txn_id;
    int          countdown;
    logic [2:0]  beat;
  } rd_slot_t;
  rd_slot_t rd_slots [0:3];
  int rd_rr_ptr;

  typedef struct {
    bit          active;
    bit          data_done;
    logic [31:0] addr;
    logic [TXN_W-1:0] txn_id;
    int          countdown;
  } wr_slot_t;
  wr_slot_t wr_slots [0:3];

  function automatic logic [63:0] read_mem_word(input logic [31:0] byte_addr);
    logic [28:0] waddr = byte_addr[31:3];
    if (mem_store.exists(waddr)) return mem_store[waddr];
    return {32'hCAFE_0000, waddr[28:0], 3'b000};
  endfunction

  assign mem_rd_req_ready = !(rd_slots[0].active && rd_slots[1].active &&
                              rd_slots[2].active && rd_slots[3].active);
  assign mem_wr_req_ready = !(wr_slots[0].active && wr_slots[1].active &&
                              wr_slots[2].active && wr_slots[3].active);
  assign mem_wr_data_ready = 1'b1;

  always_comb begin
    int idx;
    mem_rd_data_valid    = 1'b0;
    mem_rd_data_txn_id   = '0;
    mem_rd_data_beat_idx = '0;
    mem_rd_data          = 64'd0;
    mem_rd_data_last     = 1'b0;
    for (int k = 0; k < 4; k++) begin
      idx = (rd_rr_ptr + k) & 3;
      if (!mem_rd_data_valid && rd_slots[idx].active && rd_slots[idx].countdown == 0) begin
        mem_rd_data_valid    = 1'b1;
        mem_rd_data_txn_id   = rd_slots[idx].txn_id;
        mem_rd_data_beat_idx = rd_slots[idx].beat;
        mem_rd_data          = read_mem_word({rd_slots[idx].addr[31:6], rd_slots[idx].beat, 3'b000});
        mem_rd_data_last     = (rd_slots[idx].beat == 3'd7);
      end
    end

    mem_wr_rsp_valid  = 1'b0;
    mem_wr_rsp_txn_id = '0;
    for (int k = 0; k < 4; k++) begin
      if (!mem_wr_rsp_valid && wr_slots[k].active && wr_slots[k].data_done && wr_slots[k].countdown == 0) begin
        mem_wr_rsp_valid  = 1'b1;
        mem_wr_rsp_txn_id = wr_slots[k].txn_id;
      end
    end
  end

  always @(posedge clock) begin
    if (reset) begin
      for (int i = 0; i < 4; i++) begin
        rd_slots[i].active <= 1'b0;
        wr_slots[i].active <= 1'b0;
        wr_slots[i].data_done <= 1'b0;
      end
      rd_rr_ptr <= 0;
    end else begin
      if (fatal_error) $fatal(1, "fatal_error asserted during benchmark");

      for (int i = 0; i < 4; i++) begin
        if (rd_slots[i].active && rd_slots[i].countdown > 0)
          rd_slots[i].countdown <= rd_slots[i].countdown - 1;
        if (wr_slots[i].active && wr_slots[i].data_done && wr_slots[i].countdown > 0)
          wr_slots[i].countdown <= wr_slots[i].countdown - 1;
      end

      if (mem_rd_req_valid && mem_rd_req_ready) begin
        for (int i = 0; i < 4; i++) begin
          if (!rd_slots[i].active) begin
            rd_slots[i].active    <= 1'b1;
            rd_slots[i].addr      <= mem_rd_req_addr;
            rd_slots[i].txn_id    <= mem_rd_req_txn_id;
            rd_slots[i].countdown <= (mem_delay_cycles > 0) ? (mem_delay_cycles - 1) : 0;
            rd_slots[i].beat      <= 3'd0;
            break;
          end
        end
      end

      if (mem_rd_data_valid && mem_rd_data_ready) begin
        int idx;
        for (int k = 0; k < 4; k++) begin
          idx = (rd_rr_ptr + k) & 3;
          if (rd_slots[idx].active && rd_slots[idx].countdown == 0) begin
            if (rd_slots[idx].beat == 3'd7) rd_slots[idx].active <= 1'b0;
            else rd_slots[idx].beat <= rd_slots[idx].beat + 3'd1;
            rd_rr_ptr <= (idx + 1) & 3;
            break;
          end
        end
      end

      if (mem_wr_req_valid && mem_wr_req_ready) begin
        for (int i = 0; i < 4; i++) begin
          if (!wr_slots[i].active) begin
            wr_slots[i].active    <= 1'b1;
            wr_slots[i].data_done <= 1'b0;
            wr_slots[i].addr      <= mem_wr_req_addr;
            wr_slots[i].txn_id    <= mem_wr_req_txn_id;
            wr_slots[i].countdown <= (mem_delay_cycles > 0) ? (mem_delay_cycles - 1) : 0;
            break;
          end
        end
      end

      if (mem_wr_data_valid && mem_wr_data_ready) begin
        for (int i = 0; i < 4; i++) begin
          if (wr_slots[i].active && !wr_slots[i].data_done && wr_slots[i].txn_id == mem_wr_data_txn_id) begin
            mem_store[{wr_slots[i].addr[31:6], mem_wr_data_beat_idx}] = mem_wr_data;
            if (mem_wr_data_last) wr_slots[i].data_done <= 1'b1;
            break;
          end
        end
      end

      if (mem_wr_rsp_valid && mem_wr_rsp_ready) begin
        for (int i = 0; i < 4; i++) begin
          if (wr_slots[i].active && wr_slots[i].data_done && wr_slots[i].countdown == 0) begin
            wr_slots[i].active <= 1'b0;
            break;
          end
        end
      end
    end
  end

  // -------------------------------------------------------------------------
  // Cycle & performance counters
  longint cyc_cnt;
  int     cnt_l1_hits, cnt_l1_misses, cnt_snoops, cnt_wb, cnt_l2_hits, cnt_l2_misses;

  always @(posedge clock) begin
    if (reset) begin
      cyc_cnt <= 0;
      cnt_l1_hits <= 0;
      cnt_l1_misses <= 0;
      cnt_snoops <= 0;
      cnt_wb <= 0;
      cnt_l2_hits <= 0;
      cnt_l2_misses <= 0;
    end else begin
      cyc_cnt <= cyc_cnt + 1;
      cnt_l1_hits   <= cnt_l1_hits + perf_hit_event[0] + perf_hit_event[1];
      cnt_l1_misses <= cnt_l1_misses + perf_miss_event[0] + perf_miss_event[1];
      cnt_snoops    <= cnt_snoops + perf_snoop_event[0] + perf_snoop_event[1];
      cnt_wb        <= cnt_wb + perf_dirty_writeback_event;
      cnt_l2_hits   <= cnt_l2_hits + perf_l2_refill_hit_event;
      cnt_l2_misses <= cnt_l2_misses + perf_l2_refill_miss_event;
    end
  end

  task automatic reset_dut(input int delay_cyc);
    mem_delay_cycles = delay_cyc;
    mem_store.delete();
    reset = 1'b1;
    for (int c = 0; c < 2; c++) begin
      cpu_req_valid[c]  = 1'b0;
      cpu_req_addr[c]   = '0;
      cpu_req_write[c]  = 1'b0;
      cpu_req_wmask[c]  = 8'hFF;
      cpu_req_wdata[c]  = 64'd0;
      cpu_resp_ready[c] = 1'b1;
    end
    repeat (6) @(posedge clock);
    @(negedge clock);
    reset = 1'b0;
    repeat (2) @(posedge clock);
  endtask

  task automatic clear_counters();
    @(negedge clock);
    cnt_l1_hits   = 0;
    cnt_l1_misses = 0;
    cnt_snoops    = 0;
    cnt_wb        = 0;
    cnt_l2_hits   = 0;
    cnt_l2_misses = 0;
  endtask

  task automatic do_op(
    input  int          core,
    input  logic [31:0] addr,
    input  logic        is_write,
    input  logic [63:0] wdata,
    output longint      lat_cyc
  );
    longint t_accept;
    @(negedge clock);
    cpu_req_valid[core] = 1'b1;
    cpu_req_addr[core]  = addr;
    cpu_req_write[core] = is_write;
    cpu_req_wmask[core] = 8'hFF;
    cpu_req_wdata[core] = wdata;
    @(posedge clock);
    while (!cpu_req_ready[core]) @(posedge clock);
    t_accept = cyc_cnt;
    @(negedge clock);
    cpu_req_valid[core] = 1'b0;
    @(posedge clock);
    while (!cpu_resp_valid[core]) @(posedge clock);
    lat_cyc = cyc_cnt - t_accept;
  endtask

  task automatic report_bench(
    input string  workload,
    input string  case_name,
    input int     ops,
    input longint window_cycles,
    input longint total_lat,
    input longint max_lat,
    input real    extra_speedup
  );
    real mean_lat = (ops > 0) ? (real'(total_lat) / real'(ops)) : 0.0;
    real opc      = (window_cycles > 0) ? (real'(ops) / real'(window_cycles)) : 0.0;
    $display("BENCH_V14,{\"workload\":\"%s\",\"case\":\"%s\",\"mem_delay\":%0d,\"ops\":%0d,\"window_cycles\":%0d,\"mean_latency_cycles\":%0.6f,\"max_latency_cycles\":%0d,\"ops_per_cycle\":%0.6f,\"l1_hits\":%0d,\"l1_misses\":%0d,\"l2_refill_hits\":%0d,\"l2_refill_misses\":%0d,\"snoops\":%0d,\"dirty_writebacks\":%0d,\"parallel_speedup_vs_serial\":%0.6f}",
      workload, case_name, mem_delay_cycles, ops, window_cycles, mean_lat, max_lat, opc,
      cnt_l1_hits, cnt_l1_misses, cnt_l2_hits, cnt_l2_misses, cnt_snoops, cnt_wb, extra_speedup);
  endtask

  // -------------------------------------------------------------------------
  // Benchmark kernels
  initial begin
    longint t0, t1, lat, tot_lat, max_lat;
    longint par_cyc, ser_cyc;

    // 1. B01_warm_l1
    reset_dut(2);
    do_op(0, 32'h8000_0000, 1'b0, 64'd0, lat);
    clear_counters();
    tot_lat = 0; max_lat = 0;
    t0 = cyc_cnt;
    for (int i = 0; i < 128; i++) begin
      do_op(0, 32'h8000_0000, 1'b0, 64'd0, lat);
      tot_lat += lat;
      if (lat > max_lat) max_lat = lat;
    end
    t1 = cyc_cnt;
    report_bench("B01_warm_l1", "core0_repeated_line", 128, t1 - t0, tot_lat, max_lat, 0.0);

    // 2. B03_working_set_sweep: 32KiB, 64KiB, 256KiB, 512KiB
    begin
      int sizes [0:3] = '{512, 1024, 4096, 8192};
      string names [0:3] = '{"32KiB", "64KiB", "256KiB", "512KiB"};
      for (int s = 0; s < 4; s++) begin
        reset_dut(2);
        for (int i = 0; i < sizes[s]; i++)
          do_op(0, 32'h8000_0000 + (i << 6), 1'b0, 64'd0, lat);
        clear_counters();
        tot_lat = 0; max_lat = 0;
        t0 = cyc_cnt;
        for (int i = 0; i < sizes[s]; i++) begin
          do_op(0, 32'h8000_0000 + (i << 6), 1'b0, 64'd0, lat);
          tot_lat += lat;
          if (lat > max_lat) max_lat = lat;
        end
        t1 = cyc_cnt;
        report_bench("B03_working_set_sweep", names[s], sizes[s], t1 - t0, tot_lat, max_lat, 0.0);
      end
    end

    // 3. B06_dual_core_parallel_miss vs B06_serial_cold_miss
    begin
      int delays [0:3] = '{2, 20, 50, 100};
      string dnames [0:3] = '{"memory_delay_2cy", "memory_delay_20cy", "memory_delay_50cy", "memory_delay_100cy"};
      for (int d = 0; d < 4; d++) begin
        // Parallel
        reset_dut(delays[d]);
        clear_counters();
        tot_lat = 0; max_lat = 0;
        t0 = cyc_cnt;
        for (int p = 0; p < 8; p++) begin
          longint lat0, lat1;
          fork
            do_op(0, 32'h8000_0000 + ((2*p)   << 6), 1'b0, 64'd0, lat0);
            do_op(1, 32'h8000_0000 + ((2*p+1) << 6), 1'b0, 64'd0, lat1);
          join
          tot_lat += lat0 + lat1;
          if (lat0 > max_lat) max_lat = lat0;
          if (lat1 > max_lat) max_lat = lat1;
        end
        t1 = cyc_cnt;
        par_cyc = t1 - t0;

        // Serial
        reset_dut(delays[d]);
        clear_counters();
        begin
          longint s_tot, s_max, s_t0, s_t1;
          s_tot = 0;
          s_max = 0;
          s_t0 = cyc_cnt;
          for (int i = 0; i < 16; i++) begin
            do_op(0, 32'h8000_0000 + (i << 6), 1'b0, 64'd0, lat);
            s_tot += lat;
            if (lat > s_max) s_max = lat;
          end
          s_t1 = cyc_cnt;
          ser_cyc = s_t1 - s_t0;
          report_bench("B06_serial_cold_miss", dnames[d], 16, ser_cyc, s_tot, s_max, 0.0);
        end

        // Report parallel after serial so speedup is known (re-read counters cleanly by running parallel stats)
        // Note: re-run parallel or compute directly:
        reset_dut(delays[d]);
        clear_counters();
        tot_lat = 0; max_lat = 0;
        t0 = cyc_cnt;
        for (int p = 0; p < 8; p++) begin
          longint lat0, lat1;
          fork
            do_op(0, 32'h8000_0000 + ((2*p)   << 6), 1'b0, 64'd0, lat0);
            do_op(1, 32'h8000_0000 + ((2*p+1) << 6), 1'b0, 64'd0, lat1);
          join
          tot_lat += lat0 + lat1;
          if (lat0 > max_lat) max_lat = lat0;
          if (lat1 > max_lat) max_lat = lat1;
        end
        t1 = cyc_cnt;
        par_cyc = t1 - t0;
        report_bench("B06_dual_core_parallel_miss", dnames[d], 16, par_cyc, tot_lat, max_lat, real'(ser_cyc) / real'(par_cyc));
      end
    end

    // 4. B07_ownership_ping_pong
    reset_dut(2);
    do_op(0, 32'h8000_0000, 1'b1, 64'h1, lat);
    clear_counters();
    tot_lat = 0; max_lat = 0;
    t0 = cyc_cnt;
    for (int i = 0; i < 64; i++) begin
      do_op(i & 1, 32'h8000_0000, 1'b1, 64'(i + 1), lat);
      tot_lat += lat;
      if (lat > max_lat) max_lat = lat;
    end
    t1 = cyc_cnt;
    report_bench("B07_ownership_ping_pong", "64_alternating_stores", 64, t1 - t0, tot_lat, max_lat, 0.0);

    // 5. B08_false_sharing
    reset_dut(2);
    do_op(0, 32'h8000_0000, 1'b0, 64'd0, lat);
    do_op(1, 32'h8000_0008, 1'b0, 64'd0, lat);
    clear_counters();
    tot_lat = 0; max_lat = 0;
    t0 = cyc_cnt;
    for (int i = 0; i < 32; i++) begin
      do_op(0, 32'h8000_0000, 1'b1, 64'(i), lat); tot_lat += lat; if (lat > max_lat) max_lat = lat;
      do_op(1, 32'h8000_0008, 1'b1, 64'(i), lat); tot_lat += lat; if (lat > max_lat) max_lat = lat;
    end
    t1 = cyc_cnt;
    report_bench("B08_false_sharing", "same_line_different_words", 64, t1 - t0, tot_lat, max_lat, 0.0);

    reset_dut(2);
    do_op(0, 32'h8000_0000, 1'b0, 64'd0, lat);
    do_op(1, 32'h8000_0040, 1'b0, 64'd0, lat);
    clear_counters();
    tot_lat = 0; max_lat = 0;
    t0 = cyc_cnt;
    for (int i = 0; i < 32; i++) begin
      do_op(0, 32'h8000_0000, 1'b1, 64'(i), lat); tot_lat += lat; if (lat > max_lat) max_lat = lat;
      do_op(1, 32'h8000_0040, 1'b1, 64'(i), lat); tot_lat += lat; if (lat > max_lat) max_lat = lat;
    end
    t1 = cyc_cnt;
    report_bench("B08_false_sharing", "different_lines", 64, t1 - t0, tot_lat, max_lat, 0.0);

    // 6. B09_hit_under_miss
    reset_dut(50);
    do_op(0, 32'h8000_0040, 1'b0, 64'd0, lat); // warm set 1
    clear_counters();
    begin
      longint miss_lat, hit_lat, m_t0, h_t0;
      @(negedge clock);
      cpu_req_valid[0] = 1'b1;
      cpu_req_addr[0]  = 32'h8000_0000; // cold miss set 0
      cpu_req_write[0] = 1'b0;
      @(posedge clock);
      while (!cpu_req_ready[0]) @(posedge clock);
      m_t0 = cyc_cnt;
      // Immediately issue hit to set 1 on next cycle
      @(negedge clock);
      cpu_req_addr[0]  = 32'h8000_0040;
      @(posedge clock);
      while (!cpu_req_ready[0]) @(posedge clock);
      h_t0 = cyc_cnt;
      @(negedge clock);
      cpu_req_valid[0] = 1'b0;
      @(posedge clock);
      while (!cpu_resp_valid[0]) @(posedge clock);
      hit_lat = cyc_cnt - h_t0;
      @(posedge clock);
      while (!cpu_resp_valid[0]) @(posedge clock);
      miss_lat = cyc_cnt - m_t0;
      report_bench("B09_hit_under_miss", "warm_hit_during_50cy_miss", 1, hit_lat, hit_lat, hit_lat, 0.0);
    end

    $display("PASS: V1.4 benchmark suite complete");
    $finish;
  end
endmodule
