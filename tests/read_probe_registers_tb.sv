`timescale 1ns / 1ps
module read_probe_registers_tb;
    logic clk;
    logic resetn;
    logic [15:0] s_axi_awaddr;
    logic [2:0] s_axi_awprot;
    logic s_axi_awvalid;
    logic s_axi_awready;
    logic [31:0] s_axi_wdata;
    logic [3:0] s_axi_wstrb;
    logic s_axi_wvalid;
    logic s_axi_wready;
    logic [1:0] s_axi_bresp;
    logic s_axi_bvalid;
    logic s_axi_bready;
    logic [15:0] s_axi_araddr;
    logic [2:0] s_axi_arprot;
    logic s_axi_arvalid;
    logic s_axi_arready;
    logic [31:0] s_axi_rdata;
    logic [1:0] s_axi_rresp;
    logic s_axi_rvalid;
    logic s_axi_rready;
    logic cmd_valid;
    logic cmd_ready, busy, done, invalid_command;
    logic [3:0] errors;
    logic [3:0] cmd_mask;
    logic [39:0] cmd_addr [0:3];
    logic [31:0] cmd_bytes [0:3];
    logic [31:0] cycles;
    logic [31:0] port_cycles [0:3], beats [0:3];
    logic [31:0] address_stalls [0:3], data_stalls [0:3], memory_wait [0:3];
    logic [127:0] checksum [0:3];
    read_probe_registers dut(.*);
    always #5 clk=~clk;
    integer starts=0;
    always @(posedge clk) if(resetn && cmd_valid && cmd_ready) starts<=starts+1;
    initial begin #100000; $fatal(1,"Register test timeout"); end
    task automatic aw(input [15:0] addr);
        @(negedge clk);s_axi_awaddr=addr;s_axi_awvalid=1;
        do @(posedge clk); while(!s_axi_awready);
        @(negedge clk);s_axi_awvalid=0;
    endtask
    task automatic wd(input [31:0] value,input [3:0] strobe);
        @(negedge clk);s_axi_wdata=value;s_axi_wstrb=strobe;s_axi_wvalid=1;
        do @(posedge clk); while(!s_axi_wready);
        @(negedge clk);s_axi_wvalid=0;
    endtask
    task automatic wr(input [15:0] addr,input [31:0] value,input [3:0] strobe,input bit reversed,input [1:0] resp);
        if(reversed) begin wd(value,strobe);repeat(2) @(negedge clk);aw(addr);end
        else begin aw(addr);repeat(2) @(negedge clk);wd(value,strobe);end
        while(!s_axi_bvalid) @(negedge clk);
        repeat(3) begin
            if(!s_axi_bvalid || s_axi_bresp!=resp) $fatal(1,"Write response addr=%h",addr);
            @(negedge clk);
        end
        s_axi_bready=1;@(negedge clk);s_axi_bready=0;
    endtask
    task automatic rd(input [15:0] addr,input [31:0] value,input [1:0] resp);
        @(negedge clk);s_axi_araddr=addr;s_axi_arvalid=1;
        do @(posedge clk); while(!s_axi_arready);
        @(negedge clk);s_axi_arvalid=0;
        while(!s_axi_rvalid) @(negedge clk);
        repeat(3) begin
            if(!s_axi_rvalid || s_axi_rdata!==value || s_axi_rresp!=resp)
                $fatal(1,"Read addr=%h got=%h expected=%h",addr,s_axi_rdata,value);
            @(negedge clk);
        end
        s_axi_rready=1;@(negedge clk);s_axi_rready=0;
    endtask
    initial begin
        clk=0;resetn=0;s_axi_awaddr=0;s_axi_awprot=0;s_axi_awvalid=0;
        s_axi_wdata=0;s_axi_wstrb=0;s_axi_wvalid=0;s_axi_bready=0;
        s_axi_araddr=0;s_axi_arprot=0;s_axi_arvalid=0;s_axi_rready=0;
        cmd_ready=1;busy=0;done=0;invalid_command=0;errors=0;cycles=12345;
        for(integer p=0;p<4;p++) begin
            port_cycles[p]=100+p;beats[p]=200+p;address_stalls[p]=300+p;
            data_stalls[p]=0;memory_wait[p]=400+p;
            checksum[p]={32'h12345678,32'habcdabcd,32'hdeadbeef,32'h98765432};
        end
        repeat(3) @(negedge clk);resetn=1;
        rd(0,32'h44525031,0);rd(4,1,0);rd(8,100000000,0);rd(28,32'h00080010,0);
        wr(12,32'h12345678,15,0,0);wr(12,32'haabbccdd,5,1,0);rd(12,32'h12bb56dd,0);
        for(integer p=0;p<4;p++) begin
            wr(256+64*p,32'hfffffff0-p*16,15,p%2,0);
            wr(260+64*p,8,15,!(p%2),0);
            wr(264+64*p,4096+p*16,15,p%2,0);
            rd(256+64*p,32'hfffffff0-p*16,0);rd(260+64*p,8,0);rd(264+64*p,4096+p*16,0);
            rd(272+64*p,100+p,0);rd(276+64*p,200+p,0);rd(280+64*p,300+p,0);
            rd(284+64*p,0,0);rd(288+64*p,400+p,0);
            rd(292+64*p,32'h98765432,0);rd(296+64*p,32'hdeadbeef,0);
            rd(300+64*p,32'habcdabcd,0);rd(304+64*p,32'h12345678,0);
        end
        wr(24,15,15,0,0);rd(24,15,0);wr(16,1,0,0,0);
        if(starts!=0) $fatal(1,"Zero strobe launched");
        wr(16,1,1,1,0);if(starts!=1) $fatal(1,"Missing or repeated launch");
        busy=1;wr(256,0,15,0,2);wr(24,0,15,1,2);wr(16,1,1,0,2);
        rd(256,32'hfffffff0,0);rd(24,15,0);if(starts!=1) $fatal(1,"Busy launch");
        busy=0;cmd_ready=0;wr(16,1,1,1,2);cmd_ready=1;
        done=1;invalid_command=1;errors=4'b1010;rd(16,32'h00000a06,0);rd(20,12345,0);
        wr(1,0,15,0,2);rd(1,0,2);wr(512,0,15,1,2);rd(512,0,2);
        $display("PASS: probe AXI-Lite ordering, strobes, response stalls, descriptors, counters, busy rejection");
        $finish;
    end
endmodule
