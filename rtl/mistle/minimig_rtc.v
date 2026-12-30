// Real time clock. Is set by the FPGA Companion (e.g. from NTP) and then keeps
// running on its own, including the calendar. Same as in NanoMig.
module minimig_rtc #(
        parameter CLK_FREQUENCY = 28_571_429
) (
        input wire        clk,
        input wire [11:0] rtc,   // toggle bit, 3 bit index, 8 bit data
        output wire [51:0] regs   // digits: s, s10, m, m10, h, h10, d, d10, mon, mon10, y, y10, weekday
);

// 1.1.1978, a sunday, until the time is set. This is what the Amiga uses
// without a clock
reg [3:0] sec0  = 4'd0, sec1  = 4'd0;
reg [3:0] min0  = 4'd0, min1  = 4'd0;
reg [3:0] hour0 = 4'd0, hour1 = 4'd0;
reg [3:0] day0  = 4'd1, day1  = 4'd0;
reg [3:0] mon0  = 4'd1, mon1  = 4'd0;
reg [3:0] year0 = 4'd8, year1 = 4'd7;   // since 1900, tens are > 9 from 2000 on
reg [3:0] wday  = 4'd0;

assign regs = { wday, year1, year0, mon1, mon0, day1, day0,
                hour1, hour0, min1, min0, sec1, sec0 };

// hours, minutes and seconds are just BCD encoded. But months and days need preprocessing
// and the years ten digit can be > 9 which the bcd encoder already handles
wire [7:0] b2c_in =
           (rtc[10:8] == 3'd1)?(rtc[7:0]+8'd1):   // months 0..11 -> 1..12
           (rtc[10:8] == 3'd2)?{3'd0,rtc[4:0]}:   // days excl. weekday bits
           rtc[7:0];                              // years/h/m/s

// 8 bit to 2*4 digit double dabble algorithm. The add-3 step
// is omitted for the tens digit, allowing for the "digits" 10,11,...
// which is needed for years > 99
reg [7:0] bcd;  // 2 BCD digits: {tens, ones}
integer i;
always @(*) begin
   bcd = 8'h00;
   for (i = 7; i >= 0; i = i - 1) begin
      if (bcd[3:0] >= 5) bcd[3:0] = bcd[3:0] + 4'd3;
      bcd = {bcd[6:0], b2c_in[i]};
   end
end

// leap year: 10*year1 + year0 is a multiple of four, good for 1901 to 2059
wire leap = !year0[0] && (year0[1] == year1[0]);
wire [7:0] days =
           ({mon1,mon0} == 8'h02)?(leap?8'h29:8'h28):
           ({mon1,mon0} == 8'h04 || {mon1,mon0} == 8'h06 ||
            {mon1,mon0} == 8'h09 || {mon1,mon0} == 8'h11)?8'h30:
           8'h31;

reg        old_flg = 1'b0;
reg [24:0] cnt     = 25'd0;

always @(posedge clk) begin
   // check if new value is being provided externally
   old_flg <= rtc[11];
   if(old_flg != rtc[11]) begin
      case(rtc[10:8])
        3'd0: { year1, year0 } <= bcd;
        3'd1: { mon1,  mon0  } <= bcd;
        3'd2: begin
           { day1,  day0  } <= bcd;
           wday <= { 1'b0, rtc[7:5] };  // weekday is encoded in 3 msb of day
        end
        3'd3: { hour1, hour0 } <= bcd;
        3'd4: { min1,  min0  } <= bcd;
        3'd5: { sec1,  sec0  } <= bcd;
        default: ;
      endcase
      cnt <= 25'd0;
   end
   else if(cnt != CLK_FREQUENCY-1) cnt <= cnt + 25'd1;
   else begin
      cnt <= 25'd0;

      // advance by one second
      sec0 <= sec0 + 4'd1;
      if(sec0 >= 4'd9) begin
         sec0 <= 4'd0;
         sec1 <= sec1 + 4'd1;
         if(sec1 >= 4'd5) begin
            sec1 <= 4'd0;
            min0 <= min0 + 4'd1;
            if(min0 >= 4'd9) begin
               min0 <= 4'd0;
               min1 <= min1 + 4'd1;
               if(min1 >= 4'd5) begin
                  min1 <= 4'd0;
                  hour0 <= hour0 + 4'd1;
                  if(hour0 == 4'd9) begin
                     hour0 <= 4'd0;
                     hour1 <= hour1 + 4'd1;
                  end
                  if({hour1,hour0} >= 8'h23) begin
                     { hour1, hour0 } <= 8'h00;
                     wday <= (wday >= 4'd6)?4'd0:(wday + 4'd1);
                     day0 <= day0 + 4'd1;
                     if(day0 == 4'd9) begin
                        day0 <= 4'd0;
                        day1 <= day1 + 4'd1;
                     end
                     if({day1,day0} >= days) begin
                        { day1, day0 } <= 8'h01;
                        mon0 <= mon0 + 4'd1;
                        if(mon0 == 4'd9) begin
                           mon0 <= 4'd0;
                           mon1 <= mon1 + 4'd1;
                        end
                        if({mon1,mon0} >= 8'h12) begin
                           { mon1, mon0 } <= 8'h01;
                           year0 <= year0 + 4'd1;
                           if(year0 == 4'd9) begin
                              year0 <= 4'd0;
                              year1 <= year1 + 4'd1;
                           end
                        end
                     end
                  end
               end
            end
         end
      end
   end
end

endmodule
