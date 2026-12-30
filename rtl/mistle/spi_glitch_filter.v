/*
    spi_glitch_filter.v

    Glitch filter for the asynchronous clock and select lines of the FPGA
    Companion on ECP5.

    The delay line is built from instantiated LUT4 primitives. Written as a
    plain vector the synthesis merges all stages into a single net, even with
    syn_keep, and the filter silently vanishes. nomerge keeps Map from removing
    the pass-through LUTs again. Check the .mrp for "optimized away" after changes.

    The output only changes once the input, the middle and the end of the
    delay line agree and otherwise keeps its value. Pulses shorter than the
    delay line are thus suppressed. The output function fits into a single
    LUT4, so it has no internal races between several LUTs.

    The delay adds to the round trip of MISO, which has to stay below half a
    SPI clock (25 ns at 20 MHz). Keep the line short.
*/

module spi_glitch_filter #(
  parameter STAGES = 6      // even, roughly 0.8 ns per stage
) (
  input  in,
  output out
);

`ifdef VERILATOR
assign out = in;
`else
wire [STAGES:0] d /* synthesis syn_keep=1 nomerge="on" */;
assign d[0] = in;

genvar i;
generate
  for(i=0;i<STAGES;i=i+1) begin : stage
    // Z = A
    LUT4 #(.init(16'hAAAA)) dly (.A(d[i]), .B(1'b0), .C(1'b0), .D(1'b0), .Z(d[i+1]))
      /* synthesis syn_noprune=1 */;
  end
endgenerate

// A,B,C = taps, D = output: set if all taps are 1, clear if all are 0
//   D=0: only ABC=111 -> 8'h80,  D=1: all but ABC=000 -> 8'hFE
wire q /* synthesis syn_keep=1 nomerge="on" */;
LUT4 #(.init(16'hFE80)) hold (.A(d[0]), .B(d[STAGES/2]), .C(d[STAGES]), .D(q), .Z(q))
  /* synthesis syn_noprune=1 */;

assign out = q;
`endif

endmodule
