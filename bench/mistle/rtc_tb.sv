`timescale 1ns/1ns
// sys_set_time() of the FPGA Companion -> sysctrl.v -> minimig_rtc

module rtc_tb;
reg clk = 0;
always #5 clk = !clk;

reg reset = 1, strobe = 0, start = 0;
reg [7:0] din = 0;
wire [11:0] rtc;
wire [51:0] regs;
integer errors = 0;

sysctrl sysctrl(.clk(clk), .reset(reset), .data_in_strobe(strobe),
  .data_in_start(start), .data_in(din), .int_in(8'd0), .buttons(2'b00),
  .rtc(rtc));

minimig_rtc #(.CLK_FREQUENCY(10)) dut(.clk(clk), .rtc(rtc), .regs(regs));

task tx(input [7:0] b, input first);
begin
   @(negedge clk) begin din = b; start = first; strobe = 1; end
   @(negedge clk) strobe = 0;
   repeat(3) @(negedge clk);
end
endtask

// month 1..12, weekday 0 = sunday
task set(input integer y, input integer mo, input integer d, input integer wd,
   input integer h, input integer mi, input integer s);
begin
   tx(8'd10, 1); tx(8'd0, 0); tx(8'd1, 0);
   tx(y-1900, 0); tx(mo-1, 0); tx(d + (wd << 5), 0);
   tx(h, 0); tx(mi, 0); tx(s, 0);
end
endtask

function integer dec(input [7:0] v); dec = 10*v[7:4] + v[3:0]; endfunction

task check(input integer y, input integer mo, input integer d, input integer wd,
     input integer h, input integer mi, input integer s);
begin
   $write("%0d-%02d-%02d wd%0d %02d:%02d:%02d", 1900+dec(regs[47:40]), dec(regs[39:32]),
    dec(regs[31:24]), regs[51:48], dec(regs[23:16]), dec(regs[15:8]), dec(regs[7:0]));
   if(1900+dec(regs[47:40]) != y || dec(regs[39:32]) != mo || dec(regs[31:24]) != d ||
      regs[51:48] != wd || dec(regs[23:16]) != h || dec(regs[15:8]) != mi || dec(regs[7:0]) != s) begin
      $write("  ERROR, expected %0d-%02d-%02d wd%0d %02d:%02d:%02d", y, mo, d, wd, h, mi, s);
      errors = errors + 1;
   end
   $write("\n");
end
endtask

task secs(input integer n); repeat(10*n) @(negedge clk); endtask

initial begin
   repeat(5) @(negedge clk);
   reset = 0;
   check(1978, 1, 1, 0, 0, 0, 0);
   set(2026,12,25,5, 21,38,57); check(2026,12,25,5, 21,38,57);
   secs(1);     check(2026,12,25,5, 21,38,58);
   secs(2);     check(2026,12,25,5, 21,39,0);
   secs(21*60); check(2026,12,25,5, 22,0,0);
   secs(3600);  check(2026,12,25,5, 23,0,0);
   secs(3600);  check(2026,12,26,6, 0,0,0);
   secs(86400); check(2026,12,27,0, 0,0,0);
   set(2026,12,31,4, 23,59,59); secs(1); check(2027,1,1,5, 0,0,0);
   set(2029,12,31,1, 23,59,59); secs(1); check(2030,1,1,2, 0,0,0);
   set(2027,2,28,0, 23,59,59);  secs(1); check(2027,3,1,1, 0,0,0);
   set(2028,2,28,1, 23,59,59);  secs(1); check(2028,2,29,2, 0,0,0);
   secs(86400);                          check(2028,3,1,3, 0,0,0);
   set(2030,2,28,4, 23,59,59);  secs(1); check(2030,3,1,5, 0,0,0);
   set(2032,2,28,6, 23,59,59);  secs(1); check(2032,2,29,0, 0,0,0);
   set(2027,4,30,5, 23,59,59);  secs(1); check(2027,5,1,6, 0,0,0);
   set(2027,5,31,1, 23,59,59);  secs(1); check(2027,6,1,2, 0,0,0);
   set(2027,9,30,4, 23,59,59);  secs(1); check(2027,10,1,5, 0,0,0);
   set(2027,10,9,6, 9,59,59);   secs(1); check(2027,10,9,6, 10,0,0);
   set(2027,10,9,6, 19,59,59);  secs(1); check(2027,10,9,6, 20,0,0);
   set(2027,10,9,6, 23,59,59);  secs(1); check(2027,10,10,0, 0,0,0);
   if (errors) $fatal(1, "%0d errors", errors);
   $display("PASS rtc");
   $finish;
end
endmodule
