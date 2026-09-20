`timescale 1ns / 1ps
module read_probe_control_tb;
    localparam PORTS=4;
    import bitnet_board_pkg::*;
    logic clk=0; always #5 clk=~clk;
    logic resetn=0, cmd_valid=0, cmd_ready;
    logic [3:0] cmd_mask=0, errors;
    logic [39:0] cmd_addr[0:3];
    logic [31:0] cmd_bytes[0:3];
    logic busy,done,invalid_command;
    logic [31:0] cycles,port_cycles[0:3],beats[0:3],address_stalls[0:3],data_stalls[0:3],memory_wait[0:3];
    logic [127:0] checksum[0:3];
    logic [39:0] m_axi_araddr [0:PORTS-1];
    logic [7:0] m_axi_arlen [0:PORTS-1];
    logic [2:0] m_axi_arsize [0:PORTS-1];
    logic [1:0] m_axi_arburst [0:PORTS-1];
    logic [5:0] m_axi_arid [0:PORTS-1];
    logic [3:0] m_axi_arcache [0:PORTS-1];
    logic [2:0] m_axi_arprot [0:PORTS-1];
    logic m_axi_arlock [0:PORTS-1];
    logic [3:0] m_axi_arqos [0:PORTS-1];
    logic m_axi_arvalid [0:PORTS-1];
    logic m_axi_arready [0:PORTS-1];
    logic [127:0] m_axi_rdata [0:PORTS-1];
    logic [1:0] m_axi_rresp [0:PORTS-1];
    logic [5:0] m_axi_rid [0:PORTS-1];
    logic m_axi_rlast [0:PORTS-1], m_axi_rvalid [0:PORTS-1];
    logic m_axi_rready [0:PORTS-1];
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
    read_probe_control dut(.*);
    assign cmd_ready=dut.cmd_ready;
    assign busy=dut.busy;
    assign done=dut.done;
    assign invalid_command=dut.invalid_command;
    assign errors=dut.errors;
    assign cycles=dut.cycles;
    assign port_cycles=dut.port_cycles;
    assign beats=dut.beats;
    assign address_stalls=dut.address_stalls;
    assign data_stalls=dut.data_stalls;
    assign memory_wait=dut.memory_wait;
    assign checksum=dut.checksum;
    integer tick=0, ar_count[0:3], remaining[0:3];
    logic [39:0] address[0:3];
    logic inject_error=0;
    function automatic [127:0] pattern(input logic [39:0] a);
        return {a[31:0]^32'h98765432,a[31:0]+32'd13,~a[31:0],a[31:0]};
    endfunction
    always @(posedge clk) tick<=tick+1;
    for(genvar p=0;p<4;p++) begin
        assign m_axi_arready[p]=remaining[p]==0 && tick%5!=p;
        assign m_axi_rvalid[p]=remaining[p]!=0 && tick%7!=p;
        assign m_axi_rdata[p]=pattern(address[p]);
        assign m_axi_rresp[p]=(inject_error && p==2) ? 2'b10 : 0;
        assign m_axi_rid[p]=0;
        assign m_axi_rlast[p]=remaining[p]==1;
        always @(posedge clk) begin
            if(!resetn) begin remaining[p]<=0;ar_count[p]<=0;address[p]<=0;end
            else begin
                if(m_axi_arvalid[p] && m_axi_arready[p]) begin
                    if(m_axi_arsize[p]!=4 || m_axi_arburst[p]!=1 ||
                       ({1'b0,m_axi_araddr[p][11:0]}+((m_axi_arlen[p]+1)*16))>4096)
                        $fatal(1,"Invalid burst on port %0d",p);
                    remaining[p]<=m_axi_arlen[p]+1;
                    address[p]<=m_axi_araddr[p];ar_count[p]<=ar_count[p]+1;
                end
                if(m_axi_rvalid[p] && m_axi_rready[p]) begin
                    remaining[p]<=remaining[p]-1;address[p]<=address[p]+16;
                end
            end
        end
    end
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
    task automatic run(input integer mask,input bit invalid);
        integer before_ar[0:3];
        logic [127:0] expected;
        begin
            @(negedge clk);
            for(integer p=0;p<4;p++) before_ar[p]=ar_count[p];
            if(!cmd_ready) $fatal(1,"Not ready");
            for(integer p=0;p<4;p++) begin
                wr(256+64*p,cmd_addr[p][31:0],15,p%2,0);
                wr(260+64*p,{24'b0,cmd_addr[p][39:32]},15,!(p%2),0);
                wr(264+64*p,cmd_bytes[p],15,p%2,0);
            end
            wr(24,mask,15,0,0);wr(16,1,1,1,0);
            if(!invalid) begin
                if(!busy) $fatal(1,"Expected active reads");
                wr(256,0,15,0,2);wr(16,1,1,1,2);
            end
            for(integer t=0;t<20000 && !done;t++) @(negedge clk);
            if(!done || busy || invalid_command!=invalid) $fatal(1,"Completion failed");
            if(errors != ((!invalid && inject_error && mask[2]) ? 4'b0100 : 0))
                $fatal(1,"Error mask mismatch");
            rd(20,cycles,0);
            for(integer p=0;p<4;p++) begin
                rd(276+64*p,beats[p],0);
                rd(292+64*p,checksum[p][31:0],0);
                if(invalid || !mask[p]) begin
                    if(ar_count[p]!=before_ar[p] || beats[p]!=0 || checksum[p]!=0)
                        $fatal(1,"Inactive/invalid command issued traffic");
                end else begin
                    expected=0;
                    for(integer i=0;i<cmd_bytes[p]/16;i++) expected^=pattern(cmd_addr[p]+16*i);
                    if(checksum[p]!==expected || beats[p]!=cmd_bytes[p]/16 ||
                       data_stalls[p]!=0 || port_cycles[p]==0 || port_cycles[p]>cycles || remaining[p]!=0)
                        $fatal(1,"Data/counter/drain mismatch port %0d",p);
                end
            end
        end
    endtask
    initial begin #2000000; $fatal(1,"Integrated test timeout"); end
    initial begin
        s_axi_awaddr=0;s_axi_awprot=0;s_axi_awvalid=0;
        s_axi_wdata=0;s_axi_wstrb=0;s_axi_wvalid=0;s_axi_bready=0;
        s_axi_araddr=0;s_axi_arprot=0;s_axi_arvalid=0;s_axi_rready=0;
        for(integer p=0;p<4;p++) begin
            cmd_addr[p]=DDR_BASE+4080+8192*p;cmd_bytes[p]=4224+16*p;
        end
        repeat(3) @(negedge clk);resetn=1;
        rd(0,32'h44525031,0);
        for(integer mask=1;mask<16;mask++) run(mask,0);
        run(0,1);
        cmd_addr[1]=DDR_LIMIT-16;run(15,1);
        cmd_addr[1]=DDR_BASE+4080+8192;
        cmd_bytes[0]=17;run(15,1);cmd_bytes[0]=4224;
        inject_error=1;run(15,0);inject_error=0;run(15,0);
        $display("PASS: 20 integrated read probe commands, all port masks, boundaries, invalid descriptors, AXI errors and drain");
        $finish;
    end
endmodule
