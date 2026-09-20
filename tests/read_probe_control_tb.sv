`timescale 1ns / 1ps
module read_probe_control_tb #(parameter WRAPPER=0);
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
    if(WRAPPER) begin : flattened
        wire [3:0] write_awvalid,write_wvalid;
        read_probe_wrapper dut(
            .clk(clk),
            .resetn(resetn),
            .s_axi_awaddr(s_axi_awaddr),
            .s_axi_awprot(s_axi_awprot),
            .s_axi_awvalid(s_axi_awvalid),
            .s_axi_awready(s_axi_awready),
            .s_axi_wdata(s_axi_wdata),
            .s_axi_wstrb(s_axi_wstrb),
            .s_axi_wvalid(s_axi_wvalid),
            .s_axi_wready(s_axi_wready),
            .s_axi_bresp(s_axi_bresp),
            .s_axi_bvalid(s_axi_bvalid),
            .s_axi_bready(s_axi_bready),
            .s_axi_araddr(s_axi_araddr),
            .s_axi_arprot(s_axi_arprot),
            .s_axi_arvalid(s_axi_arvalid),
            .s_axi_arready(s_axi_arready),
            .s_axi_rdata(s_axi_rdata),
            .s_axi_rresp(s_axi_rresp),
            .s_axi_rvalid(s_axi_rvalid),
            .s_axi_rready(s_axi_rready),
            .irq(),
            .m_axi_araddr(m_axi_araddr[0]),
            .m_axi_arlen(m_axi_arlen[0]),
            .m_axi_arsize(m_axi_arsize[0]),
            .m_axi_arburst(m_axi_arburst[0]),
            .m_axi_arid(m_axi_arid[0]),
            .m_axi_arcache(m_axi_arcache[0]),
            .m_axi_arprot(m_axi_arprot[0]),
            .m_axi_arlock(m_axi_arlock[0]),
            .m_axi_arqos(m_axi_arqos[0]),
            .m_axi_arvalid(m_axi_arvalid[0]),
            .m_axi_arready(m_axi_arready[0]),
            .m_axi_rdata(m_axi_rdata[0]),
            .m_axi_rresp(m_axi_rresp[0]),
            .m_axi_rid(m_axi_rid[0]),
            .m_axi_rlast(m_axi_rlast[0]),
            .m_axi_rvalid(m_axi_rvalid[0]),
            .m_axi_rready(m_axi_rready[0]),
            .m_axi_awaddr(),
            .m_axi_awlen(),
            .m_axi_awsize(),
            .m_axi_awburst(),
            .m_axi_awid(),
            .m_axi_awcache(),
            .m_axi_awprot(),
            .m_axi_awlock(),
            .m_axi_awqos(),
            .m_axi_awvalid(write_awvalid[0]),
            .m_axi_awready('0),
            .m_axi_wdata(),
            .m_axi_wstrb(),
            .m_axi_wlast(),
            .m_axi_wvalid(write_wvalid[0]),
            .m_axi_wready('0),
            .m_axi_bresp('0),
            .m_axi_bid('0),
            .m_axi_bvalid('0),
            .m_axi_bready(),
            .mvm_axi_araddr(m_axi_araddr[1]),
            .mvm_axi_arlen(m_axi_arlen[1]),
            .mvm_axi_arsize(m_axi_arsize[1]),
            .mvm_axi_arburst(m_axi_arburst[1]),
            .mvm_axi_arid(m_axi_arid[1]),
            .mvm_axi_arcache(m_axi_arcache[1]),
            .mvm_axi_arprot(m_axi_arprot[1]),
            .mvm_axi_arlock(m_axi_arlock[1]),
            .mvm_axi_arqos(m_axi_arqos[1]),
            .mvm_axi_arvalid(m_axi_arvalid[1]),
            .mvm_axi_arready(m_axi_arready[1]),
            .mvm_axi_rdata(m_axi_rdata[1]),
            .mvm_axi_rresp(m_axi_rresp[1]),
            .mvm_axi_rid(m_axi_rid[1]),
            .mvm_axi_rlast(m_axi_rlast[1]),
            .mvm_axi_rvalid(m_axi_rvalid[1]),
            .mvm_axi_rready(m_axi_rready[1]),
            .mvm_axi_awaddr(),
            .mvm_axi_awlen(),
            .mvm_axi_awsize(),
            .mvm_axi_awburst(),
            .mvm_axi_awid(),
            .mvm_axi_awcache(),
            .mvm_axi_awprot(),
            .mvm_axi_awlock(),
            .mvm_axi_awqos(),
            .mvm_axi_awvalid(write_awvalid[1]),
            .mvm_axi_awready('0),
            .mvm_axi_wdata(),
            .mvm_axi_wstrb(),
            .mvm_axi_wlast(),
            .mvm_axi_wvalid(write_wvalid[1]),
            .mvm_axi_wready('0),
            .mvm_axi_bresp('0),
            .mvm_axi_bid('0),
            .mvm_axi_bvalid('0),
            .mvm_axi_bready(),
            .vec_axi_araddr(m_axi_araddr[2]),
            .vec_axi_arlen(m_axi_arlen[2]),
            .vec_axi_arsize(m_axi_arsize[2]),
            .vec_axi_arburst(m_axi_arburst[2]),
            .vec_axi_arid(m_axi_arid[2]),
            .vec_axi_arcache(m_axi_arcache[2]),
            .vec_axi_arprot(m_axi_arprot[2]),
            .vec_axi_arlock(m_axi_arlock[2]),
            .vec_axi_arqos(m_axi_arqos[2]),
            .vec_axi_arvalid(m_axi_arvalid[2]),
            .vec_axi_arready(m_axi_arready[2]),
            .vec_axi_rdata(m_axi_rdata[2]),
            .vec_axi_rresp(m_axi_rresp[2]),
            .vec_axi_rid(m_axi_rid[2]),
            .vec_axi_rlast(m_axi_rlast[2]),
            .vec_axi_rvalid(m_axi_rvalid[2]),
            .vec_axi_rready(m_axi_rready[2]),
            .vec_axi_awaddr(),
            .vec_axi_awlen(),
            .vec_axi_awsize(),
            .vec_axi_awburst(),
            .vec_axi_awid(),
            .vec_axi_awcache(),
            .vec_axi_awprot(),
            .vec_axi_awlock(),
            .vec_axi_awqos(),
            .vec_axi_awvalid(write_awvalid[2]),
            .vec_axi_awready('0),
            .vec_axi_wdata(),
            .vec_axi_wstrb(),
            .vec_axi_wlast(),
            .vec_axi_wvalid(write_wvalid[2]),
            .vec_axi_wready('0),
            .vec_axi_bresp('0),
            .vec_axi_bid('0),
            .vec_axi_bvalid('0),
            .vec_axi_bready(),
            .attn_axi_araddr(m_axi_araddr[3]),
            .attn_axi_arlen(m_axi_arlen[3]),
            .attn_axi_arsize(m_axi_arsize[3]),
            .attn_axi_arburst(m_axi_arburst[3]),
            .attn_axi_arid(m_axi_arid[3]),
            .attn_axi_arcache(m_axi_arcache[3]),
            .attn_axi_arprot(m_axi_arprot[3]),
            .attn_axi_arlock(m_axi_arlock[3]),
            .attn_axi_arqos(m_axi_arqos[3]),
            .attn_axi_arvalid(m_axi_arvalid[3]),
            .attn_axi_arready(m_axi_arready[3]),
            .attn_axi_rdata(m_axi_rdata[3]),
            .attn_axi_rresp(m_axi_rresp[3]),
            .attn_axi_rid(m_axi_rid[3]),
            .attn_axi_rlast(m_axi_rlast[3]),
            .attn_axi_rvalid(m_axi_rvalid[3]),
            .attn_axi_rready(m_axi_rready[3]),
            .attn_axi_awaddr(),
            .attn_axi_awlen(),
            .attn_axi_awsize(),
            .attn_axi_awburst(),
            .attn_axi_awid(),
            .attn_axi_awcache(),
            .attn_axi_awprot(),
            .attn_axi_awlock(),
            .attn_axi_awqos(),
            .attn_axi_awvalid(write_awvalid[3]),
            .attn_axi_awready('0),
            .attn_axi_wdata(),
            .attn_axi_wstrb(),
            .attn_axi_wlast(),
            .attn_axi_wvalid(write_wvalid[3]),
            .attn_axi_wready('0),
            .attn_axi_bresp('0),
            .attn_axi_bid('0),
            .attn_axi_bvalid('0),
            .attn_axi_bready()
        );
        always @(posedge clk) if(resetn && (|write_awvalid || |write_wvalid))
            $fatal(1,"Read-only wrapper issued write traffic");
    assign cmd_ready=dut.u_flat.u_core.cmd_ready;
    assign busy=dut.u_flat.u_core.busy;
    assign done=dut.u_flat.u_core.done;
    assign invalid_command=dut.u_flat.u_core.invalid_command;
    assign errors=dut.u_flat.u_core.errors;
    assign cycles=dut.u_flat.u_core.cycles;
    assign port_cycles=dut.u_flat.u_core.port_cycles;
    assign beats=dut.u_flat.u_core.beats;
    assign address_stalls=dut.u_flat.u_core.address_stalls;
    assign data_stalls=dut.u_flat.u_core.data_stalls;
    assign memory_wait=dut.u_flat.u_core.memory_wait;
    assign checksum=dut.u_flat.u_core.checksum;
    end else begin : direct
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
    end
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
        rd(28,WRAPPER ? 32'h00080040 : 32'h00080010,0);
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
