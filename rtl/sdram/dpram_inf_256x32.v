// dpram_inf_256x32.v
// 2015, rok.krajnc@gmail.com
// inferrable dual-port memory

// Cache tag EBRs have synchronous write-through ports without output registers.
module dpram_inf_256x32 (
    input  wire        clock,
    input  wire        wren_a,
    input  wire [ 7:0] address_a,
    input  wire [31:0] data_a,
    output reg  [31:0] q_a,
    input  wire        wren_b,
    input  wire [ 7:0] address_b,
    input  wire [31:0] data_b,
    output reg  [31:0] q_b
);
  reg [31:0] mem[0:255];
  initial for (integer i = 0; i < 256; i = i + 1) mem[i] = 0;
  always @(posedge clock) begin
    if (wren_a) mem[address_a] <= data_a;
    if (wren_b) mem[address_b] <= data_b;
    q_a <= wren_a ? data_a : mem[address_a];
    q_b <= wren_b ? data_b : mem[address_b];
  end
endmodule

// @formatter: verible
