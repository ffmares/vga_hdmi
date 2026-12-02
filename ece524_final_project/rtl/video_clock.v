`timescale 1ns/1ps
`default_nettype none
module video_clock(input wire clk100, input wire reset, output wire pixel_clk, output wire locked);
    wire fb, fb_buf, pixel_raw;
    // VCO = 100/5 * 37.125 = 742.5 MHz; output = 742.5/5 = 148.5 MHz.
    MMCME2_BASE #(.CLKIN1_PERIOD(10.0), .DIVCLK_DIVIDE(5),
        .CLKFBOUT_MULT_F(37.125), .CLKOUT0_DIVIDE_F(5.0), .STARTUP_WAIT("FALSE"))
    mmcm(.CLKIN1(clk100),.CLKFBIN(fb_buf),.RST(reset),.PWRDWN(1'b0),
        .CLKFBOUT(fb),.CLKOUT0(pixel_raw),.LOCKED(locked),
        .CLKFBOUTB(),.CLKOUT0B(),.CLKOUT1(),.CLKOUT1B(),.CLKOUT2(),.CLKOUT2B(),
        .CLKOUT3(),.CLKOUT3B(),.CLKOUT4(),.CLKOUT5(),.CLKOUT6());
    BUFG feedback_buffer(.I(fb),.O(fb_buf));
    BUFG pixel_buffer(.I(pixel_raw),.O(pixel_clk));
endmodule

module reset_sync(input wire clk, input wire arst, output wire rst);
    (* ASYNC_REG="TRUE" *) reg [2:0] pipe = 3'b111;
    always @(posedge clk or posedge arst)
        if (arst) pipe<=3'b111; else pipe<={pipe[1:0],1'b0};
    assign rst=pipe[2];
endmodule
`default_nettype wire
