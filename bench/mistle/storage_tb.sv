`timescale 1ns / 1ps
module storage_tb;
  reg clk = 0;
  always #5 clk = ~clk;
  reg reset = 1, amiga_reset = 0;
  reg [ 7:0] mounted = 0;
  reg [63:0] image_size = 0;
  wire cmd_req, dat_req, hdd_present;
  wire [15:0] hd_in, hd_out, metadata;
  wire [2:0] hd_addr;
  wire hd_wr, hd_status, hd_write, hd_read;
  reg  [ 2:0] address = 7;
  reg  [15:0] guest_in = 0;
  wire [15:0] guest_out;
  reg rd = 0, hwr = 0, lwr = 0;
  wire drq, nrdy;
  wire [1:0] irq;
  ide backend (
      .clk(clk),
      .clk_en(1'b1),
      .reset(reset || amiga_reset),
      .hdd_present(hdd_present),
      .drq(drq),
      .address_in(address),
      .sel_secondary(1'b0),
      .data_in(guest_in),
      .data_out(guest_out),
      .data_oe(),
      .rd(rd),
      .hwr(hwr),
      .lwr(lwr),
      .sel_ide(1'b1),
      .intreq(irq),
      .intreq_ack(2'b0),
      .nrdy(nrdy),
      .hdd0_ena(2'b11),
      .hdd1_ena(2'b0),
      .fifo_rd(),
      .fifo_wr(),
      .hdd_cmd_req(cmd_req),
      .hdd_dat_req(dat_req),
      .hdd_addr(hd_addr),
      .hdd_data_out(hd_out),
      .hdd_data_in(hd_in),
      .hdd_wr(hd_wr),
      .hdd_status_wr(hd_status),
      .hdd_data_wr(hd_write),
      .hdd_data_rd(hd_read),
      .hdd_step(),
      .command_metadata(metadata)
  );
  reg [3:0] fdc_rd = 0, fdc_wr = 0;
  reg [31:0] fdc_sector = 0;
  wire fdc_busy, fdc_done, fdc_strobe;
  wire [7:0] sd_rd, sd_wr, write_data;
  wire [31:0] sector;
  reg busy = 0, done = 0, sd_error = 0, strobe = 0;
  reg [8:0] byte_addr = 0;
  reg [7:0] read_data = 0;
  // The guest needs 32 * 256 * 7 clocks to drain a full READ MULTIPLE block.
  localparam integer TIMEOUT_CYCLES = 80000;
  sdc_controller #(
      .TIMEOUT_CYCLES(TIMEOUT_CYCLES)
  ) dut (
      .clk(clk),
      .reset(reset),
      .amiga_reset(amiga_reset),
      .image_mounted(mounted),
      .image_size(image_size),
      .hdd_cmd_req(cmd_req),
      .hdd_dat_req(dat_req),
      .hdd_data_in(hd_in),
      .hdd_metadata(metadata),
      .hdd_present(hdd_present),
      .hdd_addr(hd_addr),
      .hdd_data_out(hd_out),
      .hdd_wr(hd_wr),
      .hdd_status_wr(hd_status),
      .hdd_data_wr(hd_write),
      .hdd_data_rd(hd_read),
      .fdc_rd(fdc_rd),
      .fdc_wr(fdc_wr),
      .fdc_sector(fdc_sector),
      .fdc_write_data(8'h5a),
      .fdc_busy(fdc_busy),
      .fdc_done(fdc_done),
      .fdc_strobe(fdc_strobe),
      .sd_rd(sd_rd),
      .sd_wr(sd_wr),
      .sd_sector(sector),
      .sd_busy(busy),
      .sd_done(done),
      .sd_error(sd_error),
      .sd_strobe(strobe),
      .sd_addr(byte_addr),
      .sd_read_data(read_data),
      .sd_write_data(write_data)
  );
  integer requests = 0, writes = 0, count = 0, phase = 0, selected = 0;
  integer fdc_bytes = 0, fdc_completions = 0, hdd_bytes = 0;
  reg [31:0] active_sector;
  reg active_write;
  reg [7:0] written[0:511];
  reg fail_next = 0, active_error = 0;
  reg stall_transport = 0;
  reg delay_accept = 0;
  reg [31:0] rdb_sector[0:1];
  reg [15:0] rdb_heads[0:1];
  reg [15:0] rdb_sectors[0:1];
  reg [15:0] rdb_cylinders[0:1];
  function [7:0] disk_byte(input integer slot, input [31:0] lba, input integer index);
    begin
      disk_byte = (index ^ lba ^ (slot * 31));
      if (lba == rdb_sector[slot == 5]) begin
        disk_byte = 0;
        case (index)
          0:  disk_byte = "R";
          1:  disk_byte = "D";
          2:  disk_byte = "S";
          3:  disk_byte = "K";
          66: disk_byte = rdb_cylinders[slot == 5][15:8];
          67: disk_byte = rdb_cylinders[slot == 5][7:0];
          70: disk_byte = rdb_sectors[slot == 5][15:8];
          71: disk_byte = rdb_sectors[slot == 5][7:0];
          74: disk_byte = rdb_heads[slot == 5][15:8];
          75: disk_byte = rdb_heads[slot == 5][7:0];
        endcase
      end
    end
  endfunction
  // Byte-accurate transport model with held addresses and a delayed completion.
  always @(negedge clk) begin
    strobe = 0;
    done = 0;
    sd_error = 0;
    if (reset) begin
      busy  = 0;
      phase = 0;
    end else if (!busy && delay_accept) begin
      // MCU transfers advance the shared address without a core acknowledgement.
      byte_addr = byte_addr + 1'b1;
    end else if (!busy && (|sd_rd || |sd_wr)) begin
      if (((sd_rd | sd_wr) & ((sd_rd | sd_wr) - 1)) != 0) $fatal(1, "nonexclusive request");
      selected = 0;
      for (integer i = 0; i < 8; i = i + 1) if (sd_rd[i] || sd_wr[i]) selected = i;
      active_sector = sector;
      active_write = |sd_wr;
      active_error = fail_next;
      fail_next = 0;
      busy = 1;
      count = 0;
      phase = 0;
      byte_addr = 0;
      requests = requests + 1;
      if (active_write) writes = writes + 1;
    end else if (busy && !stall_transport) begin
      phase = phase + 1;
      if (phase == 4 && count < 512) begin
        byte_addr = count;
        read_data = disk_byte(selected, active_sector, count);
        strobe = !active_write;
      end
      if (phase == 8) begin
        phase = 0;
        if (count < 512) begin
          if (active_write) written[count] = write_data;
          count = count + 1;
          if (count < 512) byte_addr = count;
        end else begin
          done = 1;
          sd_error = active_error;
          busy = 0;
        end
      end
    end
  end
  always @(posedge clk) begin
    if (fdc_busy && (!busy || selected >= 4)) $fatal(1, "false floppy acknowledgement");
    if (fdc_strobe) begin
      fdc_bytes = fdc_bytes + 1;
      if (selected >= 4) $fatal(1, "HDD data leaked to floppy");
    end
    if (fdc_done) fdc_completions = fdc_completions + 1;
    if (dut.owner == 1 && strobe) hdd_bytes = hdd_bytes + 1;
    if (hd_write && $isunknown(hd_out)) $fatal(1, "unknown data reached IDE FIFO");
    if (amiga_reset && (|sd_rd[3:0] || |sd_wr)) $fatal(1, "guest SD request during reset");
    if (amiga_reset && (hd_write || hd_status || hd_wr || hd_read)) $fatal(1, "stale service during reset");
  end
  task tick(input integer cycles);
    repeat (cycles) @(posedge clk);
  endtask
  task reg_write(input [2:0] addr, input [7:0] value);
    @(negedge clk);
    address = addr;
    guest_in = {value, 8'b0};
    hwr = 1;
    lwr = 0;
    tick(2);
    @(negedge clk);
    hwr = 0;
    tick(3);
  endtask
  task issue(input [7:0] command, input integer drive, input [31:0] lba, input [7:0] sectors);
    reg_write(2, sectors);
    reg_write(3, lba[7:0]);
    reg_write(4, lba[15:8]);
    reg_write(5, lba[23:16]);
    reg_write(6, {3'b111, drive[0], lba[27:24]});
    reg_write(7, command);
  endtask
  task await_drq;
    integer timeout;
    timeout = 0;
    // DRQ for a full block follows all 32 simulated SD reads and FIFO fills.
    while (!drq && timeout < 200000) begin
      tick(1);
      timeout = timeout + 1;
    end
    if (!drq) $fatal(1, "DRQ timeout state=%0d cmd=%h meta=%h", dut.state, dut.command, metadata);
    tick(3);
  endtask
  task read_word(output [15:0] value);
    @(negedge clk);
    address = 0;
    rd = 0;
    tick(3);
    @(negedge clk);
    rd = 1;
    tick(1);
    #1;
    value = guest_out;
    @(negedge clk);
    rd = 0;
    tick(3);
  endtask
  task write_word(input [15:0] value);
    @(negedge clk);
    address = 0;
    guest_in = value;
    hwr = 1;
    lwr = 1;
    tick(2);
    @(negedge clk);
    hwr = 0;
    lwr = 0;
    address = 7;  // A concurrent controller FIFO read must be independent of the guest bus.
    tick(2);
  endtask
  task read_sector(input integer slot, input [31:0] lba);
    reg [15:0] value, expected;
    await_drq;
    for (integer i = 0; i < 256; i = i + 1) begin
      read_word(value);
      expected = {disk_byte(slot, lba, 2 * i), disk_byte(slot, lba, 2 * i + 1)};
      if (value !== expected)
        $fatal(1, "sector %0d word %0d got %h expected %h state %0d", lba, i, value, expected, dut.state);
    end
  endtask
  task idle;
    integer timeout;
    timeout = 0;
    while ((dut.state != 0 || metadata[9] || busy) && timeout < 30000) begin
      tick(1);
      timeout = timeout + 1;
    end
    if (timeout == 30000) $fatal(1, "idle timeout state=%0d meta=%h", dut.state, metadata);
    tick(4);
  endtask
  task check_multiple_read(input integer drive, block_size, total);
    integer start_requests;
    start_requests = requests;
    issue(8'hc4, drive, 20, total);
    for (integer sec = 0; sec < total; sec = sec + 1) begin
      if (sec % block_size == 0) begin
        await_drq;
        if (requests != start_requests + (sec + block_size < total ? sec + block_size : total))
          $fatal(1, "wrong read block size at sector %0d", sec);
      end else if (!drq) $fatal(1, "DRQ dropped inside read block at sector %0d", sec);
      read_sector(4 + drive, 20 + sec);
      if ((sec == total - 1 || (sec + 1) % block_size == 0) && drq)
        $fatal(1, "DRQ still asserted after read block at sector %0d", sec);
    end
    idle;
    if (backend.error || requests != start_requests + total) $fatal(1, "multiple read failed");
  endtask
  task check_multiple_write(input integer drive, block_size, total);
    integer start_requests;
    start_requests = requests;
    issue(8'hc5, drive, 200, total);
    fork
      begin
        // Stream a complete block without waiting for individual SD writes.
        for (integer sec = 0; sec < total; sec = sec + 1) begin
          if (sec % block_size == 0) begin
            await_drq;
            if (requests != start_requests + sec || busy) $fatal(1, "early write block at sector %0d", sec);
          end
          for (integer i = 0; i < 256; i = i + 1) begin
            if (!drq) $fatal(1, "DRQ dropped inside write block at sector %0d word %0d", sec, i);
            write_word({sec[7:0], i[7:0]});
          end
          if ((sec == total - 1 || (sec + 1) % block_size == 0) && drq)
            $fatal(1, "DRQ still asserted after write block at sector %0d", sec);
        end
      end
      begin
        for (integer sec = 0; sec < total; sec = sec + 1) begin
          @(posedge done);
          if (!active_write || selected != 4 + drive || active_sector != 200 + sec)
            $fatal(1, "wrong multiple write target at sector %0d", sec);
          for (integer i = 0; i < 256; i = i + 1)
            if (written[2*i] !== sec[7:0] || written[2*i+1] !== i[7:0])
              $fatal(1, "multiple write payload at sector %0d word %0d", sec, i);
        end
      end
    join
    idle;
    if (backend.error || requests != start_requests + total) $fatal(1, "multiple write failed");
  endtask
  task check_reset_status(input [7:0] expected);
    @(negedge clk);
    address = 7;
    rd = 1;
    #1;
    if (guest_out !== {expected, 8'h00} || irq !== 0 || cmd_req || dat_req || drq)
      $fatal(1, "IDE reset status %h expected %h, IRQ %b", guest_out, expected, irq);
    @(negedge clk);
    address = 6;
    #1;
    if (guest_out !== 16'ha000) $fatal(1, "stale drive/head after reset: %h", guest_out);
    @(negedge clk);
    rd = 0;
  endtask
  task collide_with_ide(input floppy_write);
    integer prior_requests, prior_bytes, prior_done;
    prior_requests = requests;
    prior_bytes = fdc_bytes;
    prior_done = fdc_completions;
    delay_accept = 1;
    issue(8'h20, 0, 81, 1);
    wait (dut.sector_request);
    // Paula asserts its request on the same rising edge that grants IDE.
    @(posedge clk);
    fdc_sector <= 7;
    fdc_rd <= floppy_write ? 0 : 1;
    fdc_wr <= floppy_write ? 1 : 0;
    tick(32);
    if (sd_rd !== 8'h10 || sd_wr !== 0 || sector !== 81) $fatal(1, "IDE grant changed while pending");
    delay_accept = 0;
    // Like Paula, take busy alone as acknowledgement.
    wait (fdc_busy);
    @(posedge clk);
    fdc_rd <= 0;
    fdc_wr <= 0;
    if (selected != 0 || active_sector != 7 || active_write != floppy_write) $fatal(1, "wrong floppy transfer");
    read_sector(4, 81);
    idle;
    if (requests != prior_requests + 2 || fdc_completions != prior_done + 1 ||
        fdc_bytes != prior_bytes + (floppy_write ? 0 : 512)) $fatal(1, "lost floppy transfer");
    if (floppy_write)
      for (integer i = 0; i < 512; i = i + 1)
        if (written[i] !== 8'h5a) $fatal(1, "wrong floppy payload at %0d", i);
  endtask
  task mount_image(input integer drive, input [63:0] bytes);
    @(negedge clk);
    image_size = bytes;
    mounted = 8'h10 << drive;
    tick(1);
    @(negedge clk);
    mounted = 0;
  endtask
  task probe_done(input integer drive);
    wait (dut.examined[drive]);
    tick(4);
  endtask
  task check_identify(input integer drive, input [28:0] capacity,
                      input [15:0] cylinders, heads, sectors, multi);
    reg [15:0] actual, expected;
    issue(8'hec, drive, 0, 1);
    await_drq;
    for (integer i = 0; i < 256; i = i + 1) begin
      read_word(actual);
      expected = 16'bx;
      case (i)
        1, 54: expected = cylinders;
        3, 55: expected = heads;
        6, 56: expected = sectors;
        47: expected = 16'h8020;
        57, 60: expected = capacity[15:0];
        58, 61: expected = {3'b0, capacity[28:16]};
        59: expected = multi == 0 ? 0 : 16'h0100 | multi;
      endcase
      if (expected !== 16'bx && actual !== {expected[7:0], expected[15:8]})
        $fatal(1, "IDENTIFY drive %0d word %0d got %h expected %h", drive, i, actual, expected);
    end
    idle;
  endtask
  integer before_requests;
  task check_rdb_search(input integer blocks, location, reads, input expected_present);
    before_requests = requests;
    rdb_sector[1] = location;
    mount_image(1, 512 * blocks);
    probe_done(1);
    if (dut.present[1] !== expected_present || requests != before_requests + reads || active_sector != reads - 1)
      $fatal(1, "RDB at %0d in %0d blocks: present=%b reads=%0d last=%0d",
             location, blocks, dut.present[1], requests - before_requests, active_sector);
  endtask
  task reject_image(input [63:0] bytes);
    before_requests = requests;
    mount_image(1, bytes);
    tick(20);
    issue(8'hec, 1, 0, 1);
    idle;
    if (dut.present[1] !== 0 || dut.mounted[1] !== 0 || requests != before_requests || !backend.error)
      $fatal(1, "invalid image accepted: %h", bytes);
  endtask
  initial begin
    rdb_sector[0] = 0;
    rdb_sector[1] = 1;
    rdb_cylinders[0] = 64;
    rdb_cylinders[1] = 64;
    rdb_heads[0] = 2;
    rdb_heads[1] = 4;
    rdb_sectors[0] = 11;
    rdb_sectors[1] = 17;
    tick(8);
    @(negedge clk);
    reset = 0;
    if (dut.multiple[0] !== 16 || dut.multiple[1] !== 16) $fatal(1, "cold reset multiple mode");
    check_reset_status(8'h00);
    // The RAM is initially unknown: validity must prevent a command from consuming it.
    before_requests = requests;
    issue(8'hec, 0, 0, 1);
    idle;
    if (!backend.error || requests != before_requests) $fatal(1, "uninitialized media was exposed");
    // Ejection on the first eligible probe cycle must override the old image size.
    amiga_reset = 1;
    mount_image(1, 512 * 32);
    amiga_reset = 0;
    image_size = 0;
    mounted = 8'h20;
    tick(1);
    @(negedge clk);
    mounted = 0;
    tick(10);
    if (requests != before_requests) $fatal(1, "started an RDB search on an ejected image");
    @(negedge clk);
    image_size = 64'd411648 * 512;
    mounted = 8'h10;
    tick(1);
    @(negedge clk);
    mounted = 0;
    image_size = 64'd1000 * 512;
    mounted = 8'h20;
    tick(1);
    @(negedge clk);
    mounted = 0;
    wait (dut.examined == 3);
    tick(4);
    if (requests != before_requests + 3) $fatal(1, "expected one master and two slave probe reads");
    check_identify(0, 411648, 64, 2, 11, 16);
    check_identify(1, 1000, 64, 4, 17, 16);
    // The RDB supplies geometry only. Guest LBA 0 still maps to image sector 0.
    issue(8'h20, 1, 0, 1);
    read_sector(5, 0);
    idle;
    issue(8'h20, 0, 411647, 1);
    read_sector(4, 411647);
    idle;
    before_requests = requests;
    issue(8'h20, 0, 411648, 1);
    idle;
    if (requests != before_requests || !backend.error) $fatal(1, "out-of-range read accepted");
    issue(8'h20, 1, 999, 1);
    read_sector(5, 999);
    idle;
    // CHS increment on drive 1 must use its geometry (4 heads, 17 sectors).
    reg_write(2, 2);
    reg_write(3, 17);
    reg_write(4, 0);
    reg_write(5, 0);
    reg_write(6, 8'hb0);
    reg_write(7, 8'h20);
    read_sector(5, 16);
    read_sector(5, 17);
    idle;
    // The default is 16 sectors, even though IDENTIFY advertises 32.
    check_multiple_read(0, 16, 17);
    check_multiple_write(1, 16, 17);
    issue(8'hc6, 0, 0, 32);
    idle;
    if (backend.error) $fatal(1, "32-sector multiple mode rejected");
    check_identify(0, 411648, 64, 2, 11, 32);
    check_identify(1, 1000, 64, 4, 17, 16);
    issue(8'hc6, 0, 0, 64);
    idle;
    if (!backend.error || dut.multiple[0] !== 32) $fatal(1, "oversize setting changed mode");
    // Wrap the FIFO twice, then transfer a one-sector final block.
    check_multiple_read(0, 32, 65);
    check_multiple_write(0, 32, 65);
    issue(8'hc6, 0, 0, 0);
    idle;
    check_identify(0, 411648, 64, 2, 11, 0);
    check_identify(1, 1000, 64, 4, 17, 16);
    before_requests = requests;
    issue(8'hc4, 0, 20, 1);
    idle;
    if (requests != before_requests || !backend.error) $fatal(1, "disabled multiple read accepted");
    issue(8'hc5, 0, 20, 1);
    idle;
    if (requests != before_requests || !backend.error) $fatal(1, "disabled multiple write accepted");
    issue(8'hc6, 0, 0, 2);
    idle;
    issue(8'hc6, 0, 0, 3);
    idle;
    if (dut.multiple[0] != 2 || !backend.error) $fatal(1, "invalid multiple setting changed mode");
    check_multiple_read(0, 2, 3);
    issue(8'h30, 1, 99, 1);
    await_drq;
    for (integer i = 0; i < 256; i = i + 1) write_word({i[7:0], ~i[7:0]});
    idle;
    for (integer i = 0; i < 256; i = i + 1)
    if (written[2*i] !== i[7:0] || written[2*i+1] !== ~i[7:0])
      $fatal(1, "write byte order at %0d %h %h", i, written[2*i], written[2*i+1]);
    check_multiple_write(0, 2, 3);
    // Replacing drive 1 restores its default without changing drive 0.
    issue(8'hc6, 1, 0, 4);
    idle;
    check_identify(1, 1000, 64, 4, 17, 4);
    @(negedge clk);
    image_size = 512 * 2000;
    mounted = 8'h20;
    tick(1);
    @(negedge clk);
    mounted = 0;
    wait (dut.examined == 3);
    tick(4);
    check_identify(1, 2000, 64, 4, 17, 16);
    check_identify(0, 411648, 64, 2, 11, 2);
    // Concurrent floppy/HDD activity keeps payload/completion ownership separate.
    issue(8'h20, 0, 80, 1);
    @(negedge clk);
    fdc_sector = 7;
    fdc_rd = 1;
    wait (fdc_busy);
    @(negedge clk);
    fdc_rd = 0;
    read_sector(4, 80);
    idle;
    if (fdc_bytes != 512 || fdc_completions != 1) $fatal(1, "floppy arbitration %0d %0d", fdc_bytes, fdc_completions);
    collide_with_ide(0);
    collide_with_ide(1);
    // A floppy translation may never return after CPU RESET. No SD busy/done
    // will arrive to release the grant, and the next IDE command must still run.
    before_requests = requests;
    delay_accept = 1;
    @(negedge clk);
    fdc_rd = 1;
    wait (sd_rd == 1);
    @(negedge clk);
    amiga_reset = 1;
    tick(1);
    fdc_rd <= 0;
    tick(3);
    @(negedge clk);
    amiga_reset = 0;
    if (sd_rd || sd_wr || dut.owner != dut.OWN_IDLE) $fatal(1, "reset left a stale floppy grant");
    check_reset_status(8'h40);
    delay_accept = 0;
    issue(8'h20, 0, 82, 1);
    read_sector(4, 82);
    idle;
    if (requests != before_requests + 1) $fatal(1, "withdrawn floppy request reached SD");
    // Cancel a queued IDE write before the Companion supplies its translation.
    before_requests = requests;
    delay_accept = 1;
    issue(8'h30, 1, 83, 1);
    await_drq;
    for (integer i = 0; i < 256; i = i + 1) write_word(i);
    wait (sd_wr == 8'h20);
    @(negedge clk);
    amiga_reset = 1;
    tick(4);
    @(negedge clk);
    amiga_reset = 0;
    delay_accept = 0;
    check_reset_status(8'h40);
    if (requests != before_requests || sd_wr || dut.owner != dut.OWN_IDLE)
      $fatal(1, "cancelled IDE write reached SD");
    // Reset cancels Amiga service while allowing an accepted SD transaction to drain.
    issue(8'h20, 0, 90, 1);
    wait (busy);
    @(negedge clk);
    amiga_reset = 1;
    tick(10);
    @(negedge clk);
    amiga_reset = 0;
    idle;
    issue(8'h20, 0, 91, 1);
    read_sector(4, 91);
    idle;
    // A replacement CPU command cancels the old generation while its sector is in flight.
    before_requests = requests;
    issue(8'h20, 0, 92, 1);
    wait (busy);
    issue(8'h20, 0, 93, 1);
    // While BSY is asserted the stable IDE protects taskfile registers; only the new generation is accepted.
    read_sector(4, 92);
    idle;
    if (requests != before_requests + 2) $fatal(1, "replacement generation reused an old sector transaction");
    issue(8'h20, 0, 93, 1);
    read_sector(4, 93);
    idle;
    // Ejecting media while busy aborts the guest command and drains only the accepted transfer.
    issue(8'h20, 1, 90, 1);
    wait (busy);
    @(negedge clk);
    image_size = 0;
    mounted = 8'h20;
    tick(1);
    @(negedge clk);
    mounted = 0;
    idle;
    if (!backend.error) $fatal(1, "eject left guest busy or failed to abort");
    // A zero sector count means 256 sectors, including the last image sector.
    issue(8'h20, 0, 411392, 0);
    for (integer sec = 0; sec < 256; sec = sec + 1) read_sector(4, 411392 + sec);
    idle;
    // Failed native writes propagate an error instead of success.
    fail_next = 1;
    issue(8'h30, 0, 100, 1);
    await_drq;
    for (integer i = 0; i < 256; i = i + 1) write_word(16'h1234);
    idle;
    if (!backend.error) $fatal(1, "SD write failure not propagated");
    // Probe through sector 15, never sector 16 or beyond the end of a short image.
    check_rdb_search(1000, 15, 16, 1);
    check_identify(1, 1000, 64, 4, 17, 16);
    check_rdb_search(1000, 16, 16, 0);
    check_rdb_search(3, 3, 3, 0);
    check_rdb_search(1, 0, 1, 1);
    // NanoMig takes the low 5 head bits and low 8 sector bits from the first RDSK.
    rdb_heads[1] = 16'h0131;
    rdb_sectors[1] = 16'h0111;
    check_rdb_search(3000, 0, 1, 1);
    check_identify(1, 3000, 64, 17, 17, 16);
    // A 1.8 GiB image with unusable CHS still exposes the full image through LBA.
    rdb_cylinders[1] = 0;
    rdb_heads[1] = 32;
    rdb_sectors[1] = 256;
    check_rdb_search(3774464, 0, 1, 1);
    check_identify(1, 3774464, 0, 0, 0, 16);
    issue(8'h20, 1, 3774463, 1);
    read_sector(5, 3774463);
    idle;
    if (active_sector !== 3774463) $fatal(1, "truncated last LBA with zero CHS");
    before_requests = requests;
    issue(8'h20, 1, 3774463, 2);
    idle;
    if (!backend.error || requests != before_requests) $fatal(1, "image end crossing accepted with zero CHS");
    reject_image(0);
    reject_image(511);
    reject_image(64'h2000000001);
    reject_image(64'h2000000200);

    // A partial trailing sector contributes neither capacity nor an RDB probe location.
    rdb_sector[1] = 1;
    before_requests = requests;
    mount_image(1, 1023);
    probe_done(1);
    if (dut.present[1] !== 0 || requests != before_requests + 1 || active_sector !== 0)
      $fatal(1, "RDB search reached a partial sector");
    rdb_sector[1] = 0;
    mount_image(1, 513);
    probe_done(1);
    check_identify(1, 1, 0, 0, 0, 16);
    issue(8'h20, 1, 0, 1);
    read_sector(5, 0);
    idle;
    before_requests = requests;
    issue(8'h20, 1, 1, 1);
    idle;
    if (!backend.error || backend.tfr[1] !== 8'h10 || requests != before_requests)
      $fatal(1, "partial sector read did not return IDNF");
    issue(8'h30, 1, 0, 2);
    idle;
    if (!backend.error || backend.tfr[1] !== 8'h10 || requests != before_requests)
      $fatal(1, "write crossing into partial sector did not return IDNF");

    // The count for a maximum LBA28 image needs bit 28; its last sector is valid.
    rdb_cylinders[1] = 16'hffff;
    rdb_heads[1] = 16;
    rdb_sectors[1] = 255;
    mount_image(1, 64'h2000000000);
    probe_done(1);
    check_identify(1, 29'h10000000, 16'hffff, 16, 255, 16);
    issue(8'h20, 1, 32'h0fffffff, 1);
    read_sector(5, 32'h0fffffff);
    idle;
    before_requests = requests;
    issue(8'h20, 1, 32'h0fffffff, 2);
    idle;
    if (!backend.error || requests != before_requests) $fatal(1, "LBA28 end crossing accepted");

    // Exercise the last addressable head and sector with a full 16-bit cylinder count.
    reg_write(2, 1);
    reg_write(3, 255);
    reg_write(4, 8'hfe);
    reg_write(5, 8'hff);
    reg_write(6, 8'hbf);
    reg_write(7, 8'h20);
    read_sector(5, 65535 * 16 * 255 - 1);
    idle;
    rdb_cylinders[1] = 64;
    rdb_heads[1] = 4;
    rdb_sectors[1] = 17;

    // Remount mid-search. Drain the old transfer, then restart at sector zero.
    rdb_sector[1] = 15;
    mount_image(1, 512 * 3000);
    wait (busy && active_sector == 2);
    rdb_sector[1] = 0;
    mount_image(1, 512 * 3500);
    probe_done(1);
    check_identify(1, 3500, 64, 4, 17, 16);

    // Remount on the exact probe-commit cycle must invalidate the old row.
    mount_image(1, 512 * 3000);
    wait (dut.state == dut.PROBE_FINISH);
    mount_image(1, 512 * 4000);
    #1;
    if (dut.present[1] !== 0 || dut.examined[1] !== 0) $fatal(1, "stale probe won over remount");
    probe_done(1);
    check_identify(1, 4000, 64, 4, 17, 16);

    // A mount on the other drive takes the single write port; retry this probe's commit.
    mount_image(0, 512 * 5000);
    wait (dut.state == dut.PROBE_FINISH);
    mount_image(1, 512 * 6000);
    #1;
    if (dut.state !== dut.PROBE_FINISH || dut.present[0] !== 0)
      $fatal(1, "probe did not defer to other-drive mount");
    probe_done(0);
    probe_done(1);
    check_identify(0, 5000, 64, 2, 11, 16);
    check_identify(1, 6000, 64, 4, 17, 16);

    // Warm reset cancels a partial write block, retains media and restores the default mode.
    issue(8'hc6, 1, 0, 32);
    idle;
    check_identify(1, 6000, 64, 4, 17, 32);
    before_requests = requests;
    issue(8'hc5, 1, 200, 32);
    await_drq;
    for (integer i = 0; i < 384; i = i + 1) write_word(i);
    if (!drq) $fatal(1, "partial write block lost DRQ");
    @(negedge clk);
    amiga_reset = 1;
    tick(4);
    @(negedge clk);
    amiga_reset = 0;
    check_reset_status(8'h40);
    if (drq || dat_req || requests != before_requests) $fatal(1, "partial write survived reset");
    check_identify(1, 6000, 64, 4, 17, 16);
    // Reset on the commit cycle must not discard the result or repeat either read.
    before_requests = requests;
    rdb_sector[1] = 1;
    mount_image(1, 512 * 7000);
    wait (dut.state == dut.PROBE_FINISH && active_sector == 1);
    @(negedge clk);
    amiga_reset = 1;
    tick(4);
    @(negedge clk);
    if (!dut.present[1] || !dut.examined[1]) $fatal(1, "reset blocked RDB commit");
    amiga_reset = 0;
    idle;
    if (requests != before_requests + 2) $fatal(1, "reset repeated RDB search");
    check_identify(1, 7000, 64, 4, 17, 16);
    // Mount while reset is held. A stale floppy request must not block or interrupt the probe.
    @(negedge clk);
    amiga_reset = 1;
    fdc_rd = 1;
    before_requests = requests;
    mount_image(1, 512 * 7500);
    probe_done(1);
    if (dut.present[1] !== 1 || requests != before_requests + 2 || active_sector != 1)
      $fatal(1, "failed to probe during reset");
    @(negedge clk);
    fdc_rd = 0;
    amiga_reset = 0;
    check_identify(1, 7500, 64, 4, 17, 16);
    rdb_sector[1] = 0;

    // Cold reset invalidates retained RAM; commands cannot use it before a new mount/probe.
    @(negedge clk);
    reset = 1;
    tick(4);
    @(negedge clk);
    reset = 0;
    before_requests = requests;
    issue(8'hec, 1, 0, 1);
    idle;
    if (dut.present !== 0 || !backend.error || requests != before_requests)
      $fatal(1, "cold reset exposed retained RAM");
    mount_image(1, 512 * 8000);
    probe_done(1);
    check_identify(1, 8000, 64, 4, 17, 16);

    // An accepted SD read may outlive the IDE timeout. Complete the ATA error
    // once, retain transport ownership until it drains, then allow a new command.
    @(negedge clk);
    stall_transport = 1;
    issue(8'h20, 1, 1, 1);
    wait (busy);
    tick(TIMEOUT_CYCLES + 100);
    #1;
    if (dut.state != dut.IDLE || metadata[9] || drq || !backend.error || backend.tfr[1] != 8'h40)
      $fatal(1, "read timeout failed to finish ATA error state=%0d meta=%h", dut.state, metadata);
    if (dut.owner != dut.OWN_HDD || !busy)
      $fatal(1, "timeout released an undrained SD transaction");
    @(negedge clk);
    stall_transport = 0;
    idle;
    check_identify(1, 8000, 64, 4, 17, 16);

    // A guest that never supplies write data must lose DRQ and BSY on timeout.
    before_requests = requests;
    issue(8'h30, 1, 2, 1);
    await_drq;
    tick(TIMEOUT_CYCLES + 100);
    #1;
    if (dut.state != dut.IDLE || metadata[9] || drq || !backend.error || backend.tfr[1] != 8'h40)
      $fatal(1, "write-data timeout failed to finish ATA error state=%0d meta=%h", dut.state, metadata);
    if (requests != before_requests) $fatal(1, "write-data timeout started an SD transaction");
    check_identify(1, 8000, 64, 4, 17, 16);
    $display("PASS storage: IDE/FIFO, bounds, CHS, multiple mode, arbitration, reset, remount, geometry RAM, timeout");
    $finish;
  end
  initial begin
    #60000000;
    $fatal(1, "global timeout state=%0d", dut.state);
  end
endmodule
// vim: ts=2 sw=2 tw=120 et
