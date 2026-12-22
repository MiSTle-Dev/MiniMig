// tg68k_fpu_sync.sv
//
// Connects the coprocessor sequencer (tg68k_fpu, 28 MHz) to the TG68K, which
// runs on the synchronous clock of four times that rate.
//
// Numbering the clk cycles between two rising clk28 edges 0 to 3:
//
//           __          __          __          __          __
// clk    __/  \________/  \________/  \________/  \________/  \_______
//          |  cycle 0  |  cycle 1  |  cycle 2  |  cycle 3  |
// clk28  __/-----------------------\_______________________/----------
//
// While the CPU waits for the FPU it only advances on the clk edge that ends
// cycle 3, so CPU and sequencer step together and every path from clk28 to
// the CPU has the full clk28 period. Flags for the sequencer are set at the
// end of cycle 1 and kept beyond the clk28 edge, so they have two clk periods
// of setup time.

module tg68k_fpu_sync (
  input             clk,
  input             clk28,
  input             reset_n,
  input             settled,     // at least two clocks since the last CPU step
  output reg        step = 0,    // advances the CPU while idle is high
  input             idle,        // CPU waits for a request
  input             ack,         // memory access ends with this clock

  input      [15:0] cp_opcode,
  input      [15:0] cp_word1,
  input      [31:0] cp_opc_pc,
  input             cp_super,
  input      [31:0] cp_rdata,
  input      [31:0] cp_reg,
  output      [1:0] cp_bus,
  output      [1:0] cp_size,
  output     [31:0] cp_addr,
  output     [31:0] cp_wdata,
  output      [3:0] cp_regnr,
  output            cp_regwr,
  output            cp_done,
  output            cp_trap,
  output      [3:0] cp_format,
  output      [7:0] cp_vector
);

  // Cycle 1 follows the clk edge that first sees the toggle change.
  reg toggle28 = 0;
  reg toggle_a = 0, toggle_b = 0;
  reg cycle2 = 0, cycle3 = 0, cycle0 = 0;
  wire cycle1 = toggle_a ^ toggle_b;

  always @(posedge clk28) toggle28 <= ~toggle28;

  always @(posedge clk) begin
    toggle_a <= toggle28;
    toggle_b <= toggle_a;
    cycle2 <= cycle1;
    cycle3 <= cycle2;
    cycle0 <= cycle3;
  end

  reg ce28 = 0;                  // CPU takes the request at the next clk28 edge
  reg ack28 = 0, ack_pending = 0;
  reg reset28 = 1;
  reg [1:0] reset_count = 3;     // stretches a short RESET instruction

  always @(posedge clk) begin
    step <= cycle2 && ce28;

    if (cycle1) begin
      ce28 <= idle && settled;
      ack28 <= ack_pending;
      ack_pending <= 0;
      reset28 <= reset_count != 0;
      if (reset_count != 0) reset_count <= reset_count - 1'd1;
    end else if (cycle0) begin
      ce28 <= 0;
      ack28 <= 0;
    end

    if (ack) ack_pending <= 1;
    if (!reset_n) begin
      reset_count <= 3;
      ack_pending <= 0;
    end
  end

  tg68k_fpu sequencer (
      .clk(clk28),
      .reset(reset28),
      .cp_active(ce28),
      .cp_ce(ce28),
      .cp_ack(ack28),
      .cp_opcode(cp_opcode),
      .cp_word1(cp_word1),
      .cp_opc_pc(cp_opc_pc),
      .cp_super(cp_super),
      .cp_rdata(cp_rdata),
      .cp_reg(cp_reg),
      .cp_bus(cp_bus),
      .cp_size(cp_size),
      .cp_addr(cp_addr),
      .cp_wdata(cp_wdata),
      .cp_regnr(cp_regnr),
      .cp_regwr(cp_regwr),
      .cp_done(cp_done),
      .cp_trap(cp_trap),
      .cp_format(cp_format),
      .cp_vector(cp_vector)
  );
endmodule
// vim: ts=2 sw=2 tw=120 et
