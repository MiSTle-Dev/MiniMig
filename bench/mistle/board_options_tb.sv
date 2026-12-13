`timescale 1ns / 1ps

// Use the production board and virtual tops. Model the PLL clocks and the
// chipset's PCM outputs, leaving unrelated components unbound in Icarus.
module board_options_tb #(
    parameter XL = 0
);
  reg clk = 0;
  always #5 clk = !clk;
  minimig_icepizero_top dut ();

  if (XL) begin : check_usb
    initial begin
      // Inject one held button on each port after reset, before the clock crossing.
      repeat (8) @(negedge clk);
      if (^dut.virtual_top.local_usb.enabled.host.single_rom.rom.mem[0] === 1'bx)
        $fatal(1, "USB host microcode missing");
      force dut.virtual_top.local_usb.enabled.host.game_r = 2'b01;
      force dut.virtual_top.local_usb.enabled.host.game_a = 2'b10;
      repeat (3) @(negedge clk);
      if ({dut.virtual_top.extjoya, dut.virtual_top.extjoyb} !== {12'hffe, 12'hfef})
        $fatal(1, "Wrong USB port, button mapping or polarity");
      force dut.virtual_top.clk28_rst = 1'b1;
      @(negedge clk);
      if ({dut.virtual_top.extjoya, dut.virtual_top.extjoyb} !== 24'hffffff) $fatal(1, "Joystick reset");
    end
  end

  initial begin
    if (dut.virtual_top.haveusbhid != XL || dut.virtual_top.usetoccata != XL ||
        dut.virtual_top.usepaulaaudiofilter != XL)
      $fatal(1, "Incorrect USB/Paula/Toccata defaults for XL=%d", XL);
    if (dut.virtual_top.clk_28_hz != 28571429) $fatal(1, "Incorrect audio clock");
    force dut.clk_28m = clk;
    force dut.clk_usb = clk;
    force dut.virtual_top.reset_out = 1'b0;
    force dut.virtual_top.clk28_rst = 1'b1;
    force dut.virtual_top.AUDIO_PAULA_L = 16'h7000;
    force dut.virtual_top.AUDIO_PAULA_R = 16'h9000;
    force dut.virtual_top.ldata_toc = 16'h2000;
    force dut.virtual_top.rdata_toc = 16'he000;
    force dut.virtual_top.gen_rtg.rtg.rtg_mode = 1'b0;
    repeat (3) @(negedge clk);
    if (dut.hdmi_inst.rtg_mode !== 1'b0) $fatal(1, "Missing default raster");
    if (XL && {dut.audio_l, dut.audio_r} !== 32'b0) $fatal(1, "Mixer reset");
    force dut.virtual_top.reset_out = 1'b1;
    force dut.virtual_top.clk28_rst = 1'b0;
    force dut.virtual_top.gen_rtg.rtg.rtg_mode = 1'b1;
    repeat (5) @(negedge clk);
    if (dut.hdmi_inst.rtg_mode !== 1'b1) $fatal(1, "Missing 720p raster");
    if ({dut.audio_l, dut.audio_r} !== (XL ? 32'h7fff8000 : 32'h70009000)) $fatal(1, "Incorrect HDMI audio mix");
    if ({dut.virtual_top.extjoya, dut.virtual_top.extjoyb} !== 24'hffffff) $fatal(1, "Idle joystick inputs");
    repeat (5) @(negedge clk);
    $display("PASS board options XL=%0d, raster select, HDMI audio and joysticks", XL);
    $finish;
  end
endmodule

// @formatter: verible
