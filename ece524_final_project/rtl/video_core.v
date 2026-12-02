`timescale 1ns/1ps
`default_nettype none
// 1080p60: 148.5 MHz, 2200 clocks/line, 1125 lines/frame, positive sync.
// All pixel processing is in one clock domain. No frame buffer or DSPs.
module video_core (
    input wire clk, input wire rst, input wire [3:0] controls,
    output reg [23:0] rgb, output reg [15:0] ycbcr,
    output reg de, output reg hs, output reg vs,
    output wire frame_end
);
    reg [11:0] x;
    reg [10:0] y;
    reg [3:0] mode;
    reg [10:0] box_x;
    reg direction;
    assign frame_end = (x == 12'd2199 && y == 11'd1124);
    always @(posedge clk) begin
        if (rst) begin
            x <= 0; y <= 0; mode <= 0; box_x <= 0; direction <= 0;
        end else begin
            if (x == 12'd2199) begin
                x <= 0;
                y <= (y == 11'd1124) ? 11'd0 : y + 1'b1;
            end else x <= x + 1'b1;
            // Controls and animation change only between complete frames.
            if (frame_end) begin
                mode <= controls;
                if (!mode[3]) begin
                    if (!direction) begin
                        if (box_x == 11'd1660) direction <= 1;
                        else box_x <= box_x + 11'd2;
                    end else begin
                        if (box_x == 0) direction <= 0;
                        else box_x <= box_x - 11'd2;
                    end
                end
            end
        end
    end
    reg [2:0] color;
    always @* begin
        case (mode[1:0])
            2'd0: begin // 8 equal width color bars
                if      (x < 240)  color = 0;
                else if (x < 480)  color = 1;
                else if (x < 720)  color = 2;
                else if (x < 960)  color = 3;
                else if (x < 1200) color = 4;
                else if (x < 1440) color = 5;
                else if (x < 1680) color = 6;
                else              color = 7;
            end
            2'd1: color = (x < 640) ? 3'd6 : ((x < 1280) ? 3'd0 : 3'd5); // France
            2'd2: color = (y < 360) ? 3'd0 : ((y < 720) ? 3'd6 : 3'd5); // Russia
            default: color = (x[6] ^ y[6]) ? 3'd0 : 3'd7;
        endcase
    end
    reg [23:0] base_rgb, base_ycc;
    // BT.709 limited range Y,Cb,Cr. Parallel palettes avoid RGB multipliers.
    always @* begin
        case (color)
            0: begin base_rgb=24'hffffff; base_ycc={8'd235,8'd128,8'd128}; end
            1: begin base_rgb=24'hffff00; base_ycc={8'd219,8'd16, 8'd138}; end
            2: begin base_rgb=24'h00ffff; base_ycc={8'd188,8'd154,8'd16 }; end
            3: begin base_rgb=24'h00ff00; base_ycc={8'd173,8'd42, 8'd26 }; end
            4: begin base_rgb=24'hff00ff; base_ycc={8'd78, 8'd214,8'd230}; end
            5: begin base_rgb=24'hff0000; base_ycc={8'd63, 8'd102,8'd240}; end
            6: begin base_rgb=24'h0000ff; base_ycc={8'd32, 8'd240,8'd118}; end
            default: begin base_rgb=0; base_ycc={8'd16,8'd128,8'd128}; end
        endcase
    end
    reg [23:0] rgb_p, ycc_p;
    reg de_p, hs_p, vs_p, odd_p, overlay_p;
    // Stage 1: pattern and geometry. Box edges are pair aligned for 4:2:2.
    always @(posedge clk) begin
        if (rst) begin
            rgb_p<=0; ycc_p<=0; de_p<=0; hs_p<=0; vs_p<=0; odd_p<=0; overlay_p<=0;
        end else begin
            rgb_p <= base_rgb; ycc_p <= base_ycc;
            de_p <= (x < 1920 && y < 1080);
            hs_p <= (x >= 2008 && x < 2052);
            vs_p <= (y >= 1084 && y < 1089);
            odd_p <= x[0];
            overlay_p <= mode[2] && x >= {1'b0,box_x} &&
                         x < ({1'b0,box_x} + 12'd256) && y >= 412 && y < 668;
        end
    end
    function [7:0] average;
        input [7:0] a,b;
        reg [8:0] unused_sum;
        begin unused_sum={1'b0,a}+{1'b0,b}; average=unused_sum[8:1]; end
    endfunction
    reg [23:0] mixed_rgb, mixed_ycc;
    always @* begin
        mixed_rgb = rgb_p; mixed_ycc = ycc_p;
        if (overlay_p) begin // alpha=1/2 white layer: add and shift only
            mixed_rgb={average(rgb_p[23:16],255),average(rgb_p[15:8],255),average(rgb_p[7:0],255)};
            mixed_ycc={average(ycc_p[23:16],235),average(ycc_p[15:8],128),average(ycc_p[7:0],128)};
        end
    end
    // Stage 2: mixer, blanking and ADV7511 byte packing, identical sync latency.
    always @(posedge clk) begin
        if (rst) begin rgb<=0; ycbcr<=16'h8010; de<=0; hs<=0; vs<=0; end
        else begin
            rgb <= de_p ? mixed_rgb : 24'd0;
            ycbcr <= de_p ? {odd_p ? mixed_ycc[7:0] : mixed_ycc[15:8], mixed_ycc[23:16]} : 16'h8010;
            de<=de_p; hs<=hs_p; vs<=vs_p;
        end
    end
endmodule
`default_nettype wire
