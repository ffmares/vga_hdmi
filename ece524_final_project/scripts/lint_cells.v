`timescale 1ns/1ps
// Interface declarations ONLY for portable structural checks. Not simulation
// models. Never add this file to a Vivado design; Vivado supplies real UNISIMs.
(* blackbox *) module IBUF(input I,output O); endmodule
(* blackbox *) module BUFG(input I,output O); endmodule
(* blackbox *) module ODDR #(parameter DDR_CLK_EDGE="SAME_EDGE", parameter INIT=1'b0, parameter SRTYPE="SYNC")
(input C,CE,D1,D2,R,S,output Q); endmodule
(* blackbox *) module MMCME2_BASE #(
parameter CLKIN1_PERIOD=10.0,parameter integer DIVCLK_DIVIDE=1,
parameter CLKFBOUT_MULT_F=5.0,parameter CLKOUT0_DIVIDE_F=1.0,
parameter STARTUP_WAIT="FALSE")
(input CLKIN1,CLKFBIN,RST,PWRDWN,output CLKFBOUT,CLKOUT0,LOCKED,
CLKFBOUTB,CLKOUT0B,CLKOUT1,CLKOUT1B,CLKOUT2,CLKOUT2B,CLKOUT3,CLKOUT3B,CLKOUT4,CLKOUT5,CLKOUT6);
endmodule
