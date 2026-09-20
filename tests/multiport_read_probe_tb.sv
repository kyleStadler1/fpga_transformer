`timescale 1ns / 1ps
module multiport_read_probe_tb;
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
    multiport_read_probe dut(.*);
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
    task automatic run(input integer mask,input bit invalid);
        integer before_ar[0:3];
        logic [127:0] expected;
        begin
            @(negedge clk);
            for(integer p=0;p<4;p++) before_ar[p]=ar_count[p];
            if(!cmd_ready) $fatal(1,"Not ready");
            cmd_mask=mask;cmd_valid=1;
            @(negedge clk);cmd_valid=0;
            for(integer t=0;t<20000 && !done;t++) @(negedge clk);
            if(!done || busy || invalid_command!=invalid) $fatal(1,"Completion failed");
            if(errors != ((!invalid && inject_error && mask[2]) ? 4'b0100 : 0))
                $fatal(1,"Error mask mismatch");
            for(integer p=0;p<4;p++) begin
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
    initial begin
        for(integer p=0;p<4;p++) begin
            cmd_addr[p]=DDR_BASE+4080+8192*p;cmd_bytes[p]=4224+16*p;
        end
        repeat(3) @(negedge clk);resetn=1;
        for(integer mask=1;mask<16;mask++) run(mask,0);
        run(0,1);
        cmd_addr[1]=DDR_LIMIT-16;run(15,1);
        cmd_addr[1]=DDR_BASE+4080+8192;
        cmd_bytes[0]=17;run(15,1);cmd_bytes[0]=4224;
        inject_error=1;run(15,0);inject_error=0;run(15,0);
        $display("PASS: 20 read probe commands, all port masks, boundaries, invalid descriptors, AXI errors and drain");
        $finish;
    end
endmodule
