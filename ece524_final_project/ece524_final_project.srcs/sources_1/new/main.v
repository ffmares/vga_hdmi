`timescale 1ns/1ps
`default_nettype none
module main(
    input wire clk100MHz, input wire btn_center, input wire [3:0] sw,
    output wire [3:0] red, green, blue, output wire hsync, vsync,
    output wire hdmi_clk, output wire [15:0] hdmi_data,
    output wire hdmi_de, hdmi_hsync, hdmi_vsync,
    inout wire hdmi_scl, hdmi_sda, output wire [3:0] led
);
    wire clk100, pixel_clk, locked, pixel_rst, config_rst;
    IBUF input_buffer(.I(clk100MHz),.O(clk100));
    video_clock clocks(.clk100(clk100),.reset(btn_center),.pixel_clk(pixel_clk),.locked(locked));
    reset_sync pixel_reset(.clk(pixel_clk),.arst(btn_center | !locked),.rst(pixel_rst));
    reset_sync config_reset(.clk(clk100),.arst(btn_center),.rst(config_rst));
    (* ASYNC_REG="TRUE" *) reg [3:0] sw_meta, sw_sync;
    always @(posedge pixel_clk) begin
        if (pixel_rst) begin sw_meta<=0; sw_sync<=0; end
        else begin sw_meta<=sw; sw_sync<=sw_meta; end
    end
    wire [23:0] rgb;
    wire frame_end;
    video_core video(.clk(pixel_clk),.rst(pixel_rst),.controls(sw_sync),.rgb(rgb),
        .ycbcr(hdmi_data),.de(hdmi_de),.hs(hdmi_hsync),.vs(hdmi_vsync),.frame_end(frame_end));
    assign red=rgb[23:20]; assign green=rgb[15:12]; assign blue=rgb[7:4];
    assign hsync=hdmi_hsync; assign vsync=hdmi_vsync;
    // Inverted forwarded clock: transmitter samples half a pixel after data launch.
    ODDR #(.DDR_CLK_EDGE("SAME_EDGE"),.INIT(1'b0),.SRTYPE("SYNC"))
        clock_output(.C(pixel_clk),.CE(1'b1),.D1(1'b0),.D2(1'b1),.R(1'b0),.S(1'b0),.Q(hdmi_clk));
    wire config_done, config_error;
    adv7511_config config_hdmi(.clk(clk100),.rst(config_rst),.scl(hdmi_scl),.sda(hdmi_sda),
        .done(config_done),.error(config_error));
    reg [5:0] frames;
    always @(posedge pixel_clk)
        if (pixel_rst) frames<=0;
        else if (frame_end) frames <= frames==59 ? 6'd0 : frames+1'b1;
    assign led={frames[5],config_error,config_done,locked};
endmodule
`default_nettype wire
