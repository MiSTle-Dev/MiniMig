`timescale 1ns / 1ps
// Exercise the Companion's short STATUS polls and serialized STATUS/CORE_RW
// transactions through the production SPI receiver. Model native card latency.
module sd_card_tb;
  reg clk = 0, reset = 0;
  always #17.5 clk = ~clk;
  reg csn = 1, sck = 0, din = 0;
  wire dout, start, strobe, irq, busy, done;
  wire [7:0] data, reply;
  reg [7:0] rd = 0, wr = 0;
  reg [31:0] sector = 0;
  reg        ack = 0;

  mcu_spi spi (
      .clk           (clk),
      .reset         (reset),
      .spi_io_ss     (csn),
      .spi_io_clk    (sck),
      .spi_io_din    (din),
      .spi_io_dout   (dout),
      .mcu_sdc_strobe(strobe),
      .mcu_start     (start),
      .mcu_dout      (data),
      .mcu_sdc_din   (reply),
      .mcu_sys_din   (8'd0),
      .mcu_osd_din   (8'd0),
      .mcu_hid_din   (8'd0)
  );
  sd_card #(
      .IMAGE_FIFO_BITS(9)
  ) card (
      .clk                  (clk),
      .rstn                 (!reset),
      .data_strobe          (strobe),
      .data_start           (start),
      .data_in              (data),
      .data_out             (reply),
      .rstart               (rd),
      .wstart               (wr),
      .rsector              (sector),
      .irq                  (irq),
      .iack                 (ack),
      .rbusy                (busy),
      .rdone                (done),
      .inbyte               (8'h5a),
      .rom_image_accepted   (1'b0),
      .rom_image_data_strobe(1'b0)
  );

  reg [7:0] received;
  task transfer(input [7:0] value);
    for (integer i = 7; i >= 0; i = i - 1) begin
      #25;
      din = value[i];
      sck = 1;
      #25;
      received[i] = dout;
      sck         = 0;
    end
    #150;
  endtask
  task command(input [7:0] opcode);
    csn = 1;
    #150;
    csn = 0;
    transfer(3);
    transfer(opcode);
  endtask
  task send_address(input [31:0] value);
    for (integer i = 3; i >= 0; i = i - 1) transfer(value[8*i+:8]);
  endtask
  task poll_status(input expected_busy);
    command(1);
    transfer(0);
    if (received[1] !== expected_busy) $fatal(1, "wrong Companion busy bit %h", received);
    csn = 1;
  endtask
  task read_request;
    reg [31:0] address;
    if (!irq) $fatal(1, "missing translation IRQ");
    ack = 1;
    @(negedge clk);
    @(negedge clk);
    ack = 0;
    command(1);
    transfer(0);
    transfer(0);
    if (received !== (rd | wr)) $fatal(1, "wrong request mask %h", received);
    for (integer i = 3; i >= 0; i = i - 1) begin
      transfer(0);
      address[8*i+:8] = received;
    end
    csn = 1;
    if (address !== sector) $fatal(1, "wrong sector %h", address);
  endtask

  reg native_busy = 0, native_done = 0;
  task finish_transfer;
    @(negedge clk);
    native_done = 1;
    #1;
    if (!done) $fatal(1, "missing core completion");
    @(negedge clk);
    native_done = 0;
    native_busy = 0;
    if (busy) $fatal(1, "core still busy after completion");
  endtask
  initial begin
    force card.busy_int = native_busy;
    force card.done_int = native_done;
    #1;
    reset = 1;
    repeat (5) @(negedge clk);
    reset = 0;
    for (integer drive = 0; drive <= 4; drive = drive + 4) begin
      command(4);
      transfer(drive);
      send_address(32'h00100000);
    end
    csn = 1;
    repeat (3) @(negedge clk);

    // RESET withdrew DF0 after the MCU read its request but before it
    // acquired the filesystem lock. A short FTP poll can see the new write.
    rd     = 1;
    sector = 7;
    repeat (3) @(negedge clk);
    read_request;
    rd = 0;
    repeat (3) @(negedge clk);
    wr     = 8'h10;
    sector = 81;
    poll_status(0);
    command(2);
    send_address(32'h1234);
    transfer(0);
    transfer(0);
    if (received[0] !== 0 || busy || card.wstart_int || card.rstart_int)
      $fatal(1, "late DF0 translation started an IDE transfer");
    csn = 1;

    // A short poll must also preserve a valid outstanding translation.
    read_request;
    poll_status(0);
    command(2);
    send_address(32'h12345678);
    if (!busy || !card.wstart_int || card.lsector !== 32'h12345678) $fatal(1, "wrong IDE start");
    wr          = 0;
    native_busy = 1;
    transfer(0);
    transfer(0);
    if (received[0] !== 1) $fatal(1, "CORE_RW released the MCU lock early");
    finish_transfer;
    transfer(0);
    transfer(0);
    if (received[0] !== 0) $fatal(1, "CORE_RW did not release the MCU lock");
    poll_status(0);

    // Direct requests can queue behind an MCU transfer. Reset may cancel
    // a queued request, but an accepted one must drain before an image swap.
    command(6);
    transfer(4);
    send_address(32'h2000);
    csn = 1;
    repeat (3) @(negedge clk);
    native_busy = 1;
    rd          = 8'h10;
    poll_status(1);
    if (busy || irq) $fatal(1, "queued direct read acknowledged early");
    rd = 0;
    repeat (2) @(negedge clk);
    native_busy = 0;
    poll_status(0);
    if (busy || card.rstart_int) $fatal(1, "withdrawn direct read started");
    rd = 8'h10;
    repeat (3) @(negedge clk);
    if (!busy || !card.rstart_int || card.lsector !== 32'h2051) $fatal(1, "direct launch not acknowledged");
    rd          = 0;
    native_busy = 1;
    poll_status(1);
    finish_transfer;
    poll_status(0);
    $display("PASS SD card SPI polling, stale translation, direct mapping and cancellation");
    $finish;
  end
endmodule
// @formatter: verible
