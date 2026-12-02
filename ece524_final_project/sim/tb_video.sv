`timescale 1ns/1ps
module tb_video;
    reg clk=0, rst=1;
    reg [3:0] controls=0;
    wire [23:0] rgb;
    wire [15:0] ycbcr;
    wire de,hs,vs,frame_end;
    video_core dut(.*);
    always #5 clk=~clk;
    int mx=0,my=0,mode=0,bx=0,dir=0,frames=0;
    int active_count=0,hs_count=0,vs_count=0;
    int color,r,g,b,yy,cb,cr;
    bit valid_prev=0;
    bit exp_de=0,exp_hs=0,exp_vs=0;
    reg [23:0] exp_rgb=0;
    reg [15:0] exp_ycc=16'h8010;
    bit n_de,n_hs,n_vs;
    reg [23:0] n_rgb;
    reg [15:0] n_ycc;
    always @(posedge clk) begin
        if(rst) begin
            mx=0; my=0; mode=0; bx=0; dir=0; valid_prev=0;
            exp_de=0; exp_hs=0; exp_vs=0; exp_rgb=0; exp_ycc=16'h8010;
            #1;
            if(de || hs || vs || rgb!=0) $fatal(1,"Reset must blank video");
        end else begin
            // Independent software-style reference: division and full integer colors.
            n_de=(mx<1920 && my<1080);
            n_hs=(mx>=2008 && mx<2052); n_vs=(my>=1084 && my<1089);
            case(mode & 3)
                0: color=mx/240;
                1: case(mx/640) 0:color=6; 1:color=0; default:color=5; endcase
                2: case(my/360) 0:color=0; 1:color=6; default:color=5; endcase
                3: color=(((mx/64+my/64)%2)!=0) ? 0:7;
            endcase
            case(color)
                0:begin r=255;g=255;b=255;yy=235;cb=128;cr=128;end
                1:begin r=255;g=255;b=0;yy=219;cb=16;cr=138;end
                2:begin r=0;g=255;b=255;yy=188;cb=154;cr=16;end
                3:begin r=0;g=255;b=0;yy=173;cb=42;cr=26;end
                4:begin r=255;g=0;b=255;yy=78;cb=214;cr=230;end
                5:begin r=255;g=0;b=0;yy=63;cb=102;cr=240;end
                6:begin r=0;g=0;b=255;yy=32;cb=240;cr=118;end
                default:begin r=0;g=0;b=0;yy=16;cb=128;cr=128;end
            endcase
            if((mode & 4)!=0 && mx>=bx && mx<bx+256 && my>=412 && my<668) begin
                r=(r+255)/2;g=(g+255)/2;b=(b+255)/2;
                yy=(yy+235)/2;cb=(cb+128)/2;cr=(cr+128)/2;
            end
            n_rgb=n_de ? {8'(r),8'(g),8'(b)} : 24'd0;
            n_ycc=n_de ? {8'((mx%2)!=0 ? cr:cb),8'(yy)} : 16'h8010;
            if(frame_end !== (mx==2199 && my==1124)) $fatal(1,"Frame marker mismatch");
            #1;
            if(valid_prev && {de,hs,vs,rgb,ycbcr} !== {exp_de,exp_hs,exp_vs,exp_rgb,exp_ycc})
                $fatal(1,"Pixel mismatch at reference %0d,%0d mode %0d: RGB %h/%h YCC %h/%h sync %b%b%b/%b%b%b",mx,my,mode,rgb,exp_rgb,ycbcr,exp_ycc,de,hs,vs,exp_de,exp_hs,exp_vs);
            valid_prev=1;
            exp_rgb=n_rgb;exp_ycc=n_ycc;exp_de=n_de;exp_hs=n_hs;exp_vs=n_vs;
            active_count+=int'(n_de); hs_count+=int'(n_hs);vs_count+=int'(n_vs);
            if(mx==2199 && my==1124) begin
                if(active_count!=2073600 || hs_count!=49500 || vs_count!=11000)
                    $fatal(1,"Frame totals wrong");
                active_count=0;hs_count=0;vs_count=0;
                frames++;
                if((mode & 8)==0) begin
                    if(dir==0) begin if(bx==1660)dir=1;else bx+=2;end
                    else begin if(bx==0)dir=0;else bx-=2;end
                end
                mode=int'(controls);
                $display("Frame %0d passed; next mode=%0d",frames,mode);
            end
            if(mx==2199) begin mx=0;my=(my+1)%1125;end else mx++;
        end
    end
    initial begin
        repeat(4) @(negedge clk); rst=0;
        // Change switches mid-frame: output must stay stable until frame boundary.
        for(int m=0;m<16;m++) begin
            repeat(12345) @(negedge clk); controls=4'(m);
            wait(frames==m+2);
        end
        wait(frames==18); // Also inspect a complete frame of the last mode.
        @(negedge clk); rst=1;
        repeat(4) @(negedge clk); rst=0;
        repeat(5000) @(negedge clk);
        $display("PASS: full frames, all controls, blanking, sync, 4:2:2 phase, mixing, reset");
        $finish;
    end
    initial begin #600000000; $fatal(1,"Video test timeout"); end
endmodule
