`timescale 1ns/1ps
`default_nettype none
// Write-only ADV7511 initializer, 7-bit address 0x39. Open-drain bus.
// NACK/clock-stretch timeout releases the bus and retries the entire table.
// Reassert rst after reconnecting HDMI (HPD resets transmitter registers).
module adv7511_config #(
    parameter integer QUARTER_CYCLES=250, // 100 MHz / (4 * 100 kHz)
    parameter integer STARTUP_CYCLES=2000000,
    parameter integer STRETCH_TICKS=4000
)(input wire clk, input wire rst, inout wire scl, inout wire sda,
  output reg done, output reg error);
    reg scl_low, sda_low;
    assign scl = scl_low ? 1'b0 : 1'bz;
    assign sda = sda_low ? 1'b0 : 1'bz;
    (* ASYNC_REG="TRUE" *) reg [1:0] scl_sync, sda_sync;
    always @(posedge clk) begin
        if (rst) begin scl_sync<=3; sda_sync<=3; end
        else begin scl_sync<={scl_sync[0],scl}; sda_sync<={sda_sync[0],sda}; end
    end
    localparam integer QW=(QUARTER_CYCLES<2)?1:$clog2(QUARTER_CYCLES);
    localparam integer DW=(STARTUP_CYCLES<2)?1:$clog2(STARTUP_CYCLES);
    localparam integer TW=(STRETCH_TICKS<2)?1:$clog2(STRETCH_TICKS);
    localparam integer QLAST_INT=QUARTER_CYCLES-1;
    localparam [QW-1:0] QLAST=QLAST_INT[QW-1:0];
    localparam integer DLAST_INT=STARTUP_CYCLES-1;
    localparam [DW-1:0] DLAST=DLAST_INT[DW-1:0];
    localparam integer TLAST_INT=STRETCH_TICKS-1;
    localparam [TW-1:0] TLAST=TLAST_INT[TW-1:0];
    localparam [5:0] LAST=6'd45;
    reg [QW-1:0] quarter;
    reg [DW-1:0] delay_count;
    reg [TW-1:0] stretch;
    reg [3:0] state;
    reg [5:0] index;
    reg [1:0] byte_index;
    reg [2:0] bit_index;
    reg [7:0] data;
    reg nack;
    function [15:0] setting;
        input [5:0] addr;
        begin
            case(addr)
                0: setting=16'h4110; // power up, external DE/sync
                1: setting=16'h9803;
                2: setting=16'h9ae0;
                3: setting=16'h9c30;
                4: setting=16'h9d61; // fixed bits; clock divide = 1
                5: setting=16'ha2a4;
                6: setting=16'ha3a4;
                7: setting=16'he0d0;
                8: setting=16'hf900;
                9: setting=16'h1501; // 16-bit 4:2:2, separate sync
                10:setting=16'h1638; // 8 bits, style 1, output 4:4:4
                11:setting=16'h1702; // positive sync pass-through, 16:9
                12:setting=16'h4808; // right justified: D23:16=C, D15:8=Y
                13:setting=16'hba60; // zero input clock delay
                // BT.709 limited YCbCr -> full RGB, programming guide table 57.
                14:setting=16'h18e7;
                15:setting=16'h1934;
                16:setting=16'h1a04;
                17:setting=16'h1bad;
                18:setting=16'h1c00;
                19:setting=16'h1d00;
                20:setting=16'h1e1c;
                21:setting=16'h1f1b;
                22:setting=16'h201d;
                23:setting=16'h21dc;
                24:setting=16'h2204;
                25:setting=16'h23ad;
                26:setting=16'h241f;
                27:setting=16'h2524;
                28:setting=16'h2601;
                29:setting=16'h2735;
                30:setting=16'h2800;
                31:setting=16'h2900;
                32:setting=16'h2a04;
                33:setting=16'h2bad;
                34:setting=16'h2c08;
                35:setting=16'h2d7c;
                36:setting=16'h2e1b;
                37:setting=16'h2f77;
                38:setting=16'haf06; // HDMI mode, no HDCP
                39:setting=16'h4000; // disable optional packets/audio
                40:setting=16'h4c04; // 8-bit output
                41:setting=16'h5500; // AVI RGB output
                42:setting=16'h5628; // 16:9, active aspect matches picture
                43:setting=16'h5708; // RGB full range
                44:setting=16'h3c10; // VIC 16: 1080p60
                45:setting=16'h4410; // enable AVI infoframe only
                default:setting=16'h4110;
            endcase
        end
    endfunction
    wire [15:0] entry=setting(index);
    wire waiting_high=(state==4 || state==8 || state==12);
    always @(posedge clk) begin
        if (rst) begin
            scl_low<=0; sda_low<=0; done<=0; error<=0; quarter<=0;
            delay_count<=0; stretch<=0; state<=0; index<=0;
            byte_index<=0; bit_index<=7; data<=0; nack<=0;
        end else if (state==0) begin
            quarter<=0;
            if (delay_count==DLAST) begin delay_count<=0; state<=1; end
            else delay_count<=delay_count+1'b1;
        end else if (quarter==QLAST) begin
            quarter<=0;
            if ((waiting_high && !scl_sync[1]) || (state==1 && (!scl_sync[1] || !sda_sync[1]))) begin
                if (stretch==TLAST) begin
                    scl_low<=0; sda_low<=0; state<=0; index<=0; stretch<=0; error<=1;
                end else stretch<=stretch+1'b1;
            end else begin
                stretch<=0;
                case(state)
                    1: begin sda_low<=1; state<=2; nack<=0; byte_index<=0; data<=8'h72; bit_index<=7; end
                    2: begin scl_low<=1; sda_low<=!data[7]; state<=3; end
                    3: begin state<=4; scl_low<=0; end
                    // Data is prepared while SCL is low, before it is released.
                    4: state<=5;
                    5: begin scl_low<=1; state<=6; end
                    6: begin
                        if (bit_index==0) begin sda_low<=0; state<=7; end
                        else begin bit_index<=bit_index-1'b1; sda_low<=!data[bit_index-1'b1]; state<=3; end
                    end
                    7: begin scl_low<=0; state<=8; end
                    8: state<=9;
                    9: begin nack<=sda_sync[1]; scl_low<=1; state<=10; end
                    10: begin
                        if (nack || byte_index==2) begin sda_low<=1; state<=11; end
                        else begin
                            byte_index<=byte_index+1'b1;
                            data <= (byte_index==0) ? entry[15:8] : entry[7:0];
                            sda_low <= (byte_index==0) ? !entry[15] : !entry[7];
                            bit_index<=7; state<=3;
                        end
                    end
                    11: begin scl_low<=0; state<=12; end
                    12: state<=13;
                    13: begin sda_low<=0; state<=14; end
                    14: begin
                        if (nack) begin error<=1; index<=0; state<=0; end
                        else if (index==LAST) begin done<=1; error<=0; state<=15; end
                        else begin index<=index+1'b1; state<=1; end
                    end
                    default: state<=15;
                endcase
            end
        end else quarter<=quarter+1'b1;
    end
endmodule
`default_nettype wire
