// Optional local dual-port USB host. Keyboard/mouse decoding is excluded at elaboration.
module usb_joysticks #(
    parameter ENABLE = 0
) (
    input clk_usb,
    input clk,
    input reset,
    inout [1:0] usb_dp,
    inout [1:0] usb_dn,
    output [11:0] joy0,
    output [11:0] joy1,
    output [1:0] connected
);
  generate
    if (ENABLE) begin : enabled
      wire [1:0] dp, dn, oe;
      wire [1:0] right, left, down, up, a, b, x, y, sel, start;
      (* ASYNC_REG = "TRUE" *) reg [11:0] sync1[0:1];
      (* ASYNC_REG = "TRUE" *) reg [11:0] sync2[0:1];
      (* ASYNC_REG = "TRUE" *) reg [1:0] reset_usb = 2'b11;
      always @(posedge clk_usb or posedge reset)
        if (reset) reset_usb <= 2'b11;
        else reset_usb <= {reset_usb[0], 1'b0};

      // The shared host latches complete game reports per port and clears them on disconnect.
      usb_hid_host #(
          .PORTS(2),
          .FULL_SPEED(1),
          .KEYBOARD_SUPPORT(0),
          .MOUSE_SUPPORT(0),
          .GAME_SUPPORT(1),
          .DUAL_ROM(0),
          .MEMORY_FILE("../../rtl/usb_hid_host/rom/usb_hid_host_rom.mem")
      ) host (
          .clk(clk_usb),
          .reset(reset_usb[1]),
          .usb_dp_i(usb_dp),
          .usb_dm_i(usb_dn),
          .usb_dp_o(dp),
          .usb_dm_o(dn),
          .usb_oe(oe),
          .typ(),
          .full_report(),
          .report_port(),
          .connerr(),
          .port_connected(),
          .key_modifiers(),
          .key_0(),
          .key_1(),
          .key_2(),
          .key_3(),
          .key_4(),
          .key_5(),
          .mouse_btn(),
          .mouse_dx(),
          .mouse_dy(),
          .game_extra(),
          .dbg_hid_report(),
          .rom_b_dout(),
          .game_r(right),
          .game_l(left),
          .game_d(down),
          .game_u(up),
          .game_a(a),
          .game_b(b),
          .game_x(x),
          .game_y(y),
          .game_sel(sel),
          .game_sta(start),
          .rom_b_clk(clk_usb),
          .rom_b_en(1'b0),
          .rom_b_we(1'b0),
          .rom_b_addr(11'd0),
          .rom_b_din(8'd0)
      );
      for (genvar i = 0; i < 2; i = i + 1) begin : port_host
        wire [9:0] game = {start[i], sel[i], y[i], x[i], b[i], a[i], up[i], down[i], left[i], right[i]};
        assign usb_dp[i] = oe[i] ? dp[i] : 1'bz;
        assign usb_dn[i] = oe[i] ? dn[i] : 1'bz;
        always @(posedge clk) begin
          if (reset) begin
            sync1[i] <= 12'hfff;
            sync2[i] <= 12'hfff;
          end else begin
            sync1[i] <= {2'b11, ~game};
            sync2[i] <= sync1[i];
          end
        end
        assign connected[i] = sync2[i] != 12'hfff;
      end
      assign joy0 = sync2[0];
      assign joy1 = sync2[1];
    end else begin : disabled
      assign usb_dp = 2'bzz;
      assign usb_dn = 2'bzz;
      assign joy0 = 12'hfff;
      assign joy1 = 12'hfff;
      assign connected = 2'b0;
    end
  endgenerate
endmodule
// vim: ts=2 sw=2 tw=120 et
