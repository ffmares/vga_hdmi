`timescale 1ns/1ps
module tb_i2c;
    reg clk=0,rst=1;
    always #5 clk=~clk;
    tri1 scl,sda;
    reg slave_low=0,stretch_low=0;
    assign sda=slave_low ? 1'b0:1'bz;
    assign scl=stretch_low ? 1'b0:1'bz;
    wire done,error;
    adv7511_config #(.QUARTER_CYCLES(8),.STARTUP_CYCLES(32),.STRETCH_TICKS(64)) dut(.*);
    bit in_transfer=0;
    int bits=0, bytes=0, transactions=0, nack_byte=-1;
    bit injected=0;
    reg [7:0] shift=0, received[0:2];
    reg [7:0] regs[0:255];
    always @(negedge sda) if(scl && !rst) begin
        in_transfer=1;bits=0;bytes=0;shift=0;
    end
    always @(posedge scl) if(in_transfer && !rst) begin
        if(bits<8) begin
            shift={shift[6:0],sda};bits++;
            if(bits==8 && bytes<3) received[bytes]=shift;
        end else begin
            if(sda) injected=1;
            bits=0;bytes++;
        end
    end
    always @(negedge scl) begin
        if(in_transfer && bits==8 && !rst)
            slave_low=!(bytes==nack_byte && !injected);
        else slave_low=0;
    end
    always @(posedge sda) if(scl && in_transfer && !rst) begin
        in_transfer=0;
        if(bytes==3) begin
            if(received[0]!=8'h72) $fatal(1,"Wrong device address");
            regs[received[1]]=received[2];transactions++;
        end
    end
    task reset_test(input int nack_at);
        @(negedge clk);rst=1;slave_low=0;stretch_low=0;in_transfer=0;
        repeat(5) @(negedge clk);
        bits=0;bytes=0;transactions=0;nack_byte=nack_at;injected=0;
        for(int i=0;i<256;i++)regs[i]=0;
        rst=0;
    endtask
    task verify;
        wait(done); repeat(5) @(negedge clk);
        if(error || transactions<46 || !scl || !sda) $fatal(1,"Configuration did not finish cleanly");
        if(regs['h41]!='h10 || regs['h15]!=1 || regs['h16]!='h38 || regs['h48]!=8 ||
           regs['h18]!='he7 || regs['h2f]!='h77 || regs['haf]!=6 || regs['h44]!='h10)
            $fatal(1,"Register contents incorrect");
    endtask
    initial begin
        reset_test(-1); verify();
        $display("PASS: normal I2C initialization");
        for(int n=0;n<3;n++) begin
            reset_test(n);verify();
            if(!injected) $fatal(1,"NACK was not injected");
            $display("PASS: NACK recovery for byte %0d",n);
        end
        reset_test(-1);
        wait(in_transfer); @(negedge scl); stretch_low=1;
        repeat(100) @(negedge clk);stretch_low=0;
        verify(); $display("PASS: clock stretching");
        reset_test(-1);stretch_low=1;
        wait(error);if(done)$fatal(1,"Done during timeout");
        repeat(10) @(negedge clk);stretch_low=0;
        verify(); $display("PASS: stuck-clock timeout and retry");
        $finish;
    end
    initial begin #10000000; $fatal(1,"I2C test timeout state=%0d",dut.state); end
endmodule
