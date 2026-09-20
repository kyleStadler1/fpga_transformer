`timescale 1ns / 1ps
module lm_head_wide_dma_tb #(parameter integer PORTS=3);
    import bitnet_board_pkg::*;
    import bitnet_layer_pkg::EMBEDDING_OFFSET;
    logic clk=0,resetn=0,cmd_valid=0,cmd_ready,ack=0,busy,done,cmd_capture=0;
    always #5 clk=~clk;
    logic [39:0] cmd_hidden_addr=0,cmd_logits_addr=0;
    logic [31:0] cmd_first_row=0,cmd_rows=0,selected_token,completed_rows,cycles,read_beats,write_beats;
    logic [15:0] selected_logit;
    logic [3:0] errors;
    logic [2:0] engine_errors;
    logic [39:0] m_axi_araddr [PORTS];
    logic [7:0] m_axi_arlen [PORTS];
    logic [2:0] m_axi_arsize [PORTS];
    logic [1:0] m_axi_arburst [PORTS];
    logic [5:0] m_axi_arid [PORTS];
    logic [3:0] m_axi_arcache [PORTS];
    logic [2:0] m_axi_arprot [PORTS];
    logic m_axi_arlock [PORTS];
    logic [3:0] m_axi_arqos [PORTS];
    logic m_axi_arvalid [PORTS], m_axi_arready [PORTS];
    logic [127:0] m_axi_rdata [PORTS];
    logic [1:0] m_axi_rresp [PORTS];
    logic [5:0] m_axi_rid [PORTS];
    logic m_axi_rlast [PORTS], m_axi_rvalid [PORTS], m_axi_rready [PORTS];
    logic [39:0] m_axi_awaddr [PORTS];
    logic [7:0] m_axi_awlen [PORTS];
    logic [2:0] m_axi_awsize [PORTS];
    logic [1:0] m_axi_awburst [PORTS];
    logic [5:0] m_axi_awid [PORTS];
    logic [3:0] m_axi_awcache [PORTS];
    logic [2:0] m_axi_awprot [PORTS];
    logic m_axi_awlock [PORTS];
    logic [3:0] m_axi_awqos [PORTS];
    logic m_axi_awvalid [PORTS], m_axi_awready [PORTS];
    logic [127:0] m_axi_wdata [PORTS];
    logic [15:0] m_axi_wstrb [PORTS];
    logic m_axi_wlast [PORTS], m_axi_wvalid [PORTS], m_axi_wready [PORTS];
    logic [1:0] m_axi_bresp [PORTS];
    logic [5:0] m_axi_bid [PORTS];
    logic m_axi_bvalid [PORTS], m_axi_bready [PORTS];
    logic [PORTS-1:0] [39:0] bus_araddr;
    logic [PORTS-1:0] [7:0] bus_arlen;
    logic [PORTS-1:0] [2:0] bus_arsize;
    logic [PORTS-1:0] [1:0] bus_arburst;
    logic [PORTS-1:0] [5:0] bus_arid;
    logic [PORTS-1:0] [3:0] bus_arcache;
    logic [PORTS-1:0] [2:0] bus_arprot;
    logic [PORTS-1:0]  bus_arlock;
    logic [PORTS-1:0] [3:0] bus_arqos;
    logic [PORTS-1:0]  bus_arvalid;
    logic [PORTS-1:0]  bus_arready;
    logic [PORTS-1:0] [127:0] bus_rdata;
    logic [PORTS-1:0] [1:0] bus_rresp;
    logic [PORTS-1:0] [5:0] bus_rid;
    logic [PORTS-1:0]  bus_rlast;
    logic [PORTS-1:0]  bus_rvalid;
    logic [PORTS-1:0]  bus_rready;
    logic [PORTS-1:0] [39:0] bus_awaddr;
    logic [PORTS-1:0] [7:0] bus_awlen;
    logic [PORTS-1:0] [2:0] bus_awsize;
    logic [PORTS-1:0] [1:0] bus_awburst;
    logic [PORTS-1:0] [5:0] bus_awid;
    logic [PORTS-1:0] [3:0] bus_awcache;
    logic [PORTS-1:0] [2:0] bus_awprot;
    logic [PORTS-1:0]  bus_awlock;
    logic [PORTS-1:0] [3:0] bus_awqos;
    logic [PORTS-1:0]  bus_awvalid;
    logic [PORTS-1:0]  bus_awready;
    logic [PORTS-1:0] [127:0] bus_wdata;
    logic [PORTS-1:0] [15:0] bus_wstrb;
    logic [PORTS-1:0]  bus_wlast;
    logic [PORTS-1:0]  bus_wvalid;
    logic [PORTS-1:0]  bus_wready;
    logic [PORTS-1:0] [1:0] bus_bresp;
    logic [PORTS-1:0] [5:0] bus_bid;
    logic [PORTS-1:0]  bus_bvalid;
    logic [PORTS-1:0]  bus_bready;
    logic [1:0] fault=0;
    lm_head_parallel_dma #(.PORTS(PORTS)) dut(.*);
    for(genvar p=0;p<PORTS;p++) begin : connect_memory
        assign bus_araddr[p]=m_axi_araddr[p];
        assign bus_arlen[p]=m_axi_arlen[p];
        assign bus_arsize[p]=m_axi_arsize[p];
        assign bus_arburst[p]=m_axi_arburst[p];
        assign bus_arid[p]=m_axi_arid[p];
        assign bus_arcache[p]=m_axi_arcache[p];
        assign bus_arprot[p]=m_axi_arprot[p];
        assign bus_arlock[p]=m_axi_arlock[p];
        assign bus_arqos[p]=m_axi_arqos[p];
        assign bus_arvalid[p]=m_axi_arvalid[p];
        assign m_axi_arready[p]=bus_arready[p];
        assign m_axi_rdata[p]=bus_rdata[p];
        assign m_axi_rresp[p]=bus_rresp[p];
        assign m_axi_rid[p]=bus_rid[p];
        assign m_axi_rlast[p]=bus_rlast[p];
        assign m_axi_rvalid[p]=bus_rvalid[p];
        assign bus_rready[p]=m_axi_rready[p];
        assign bus_awaddr[p]=m_axi_awaddr[p];
        assign bus_awlen[p]=m_axi_awlen[p];
        assign bus_awsize[p]=m_axi_awsize[p];
        assign bus_awburst[p]=m_axi_awburst[p];
        assign bus_awid[p]=m_axi_awid[p];
        assign bus_awcache[p]=m_axi_awcache[p];
        assign bus_awprot[p]=m_axi_awprot[p];
        assign bus_awlock[p]=m_axi_awlock[p];
        assign bus_awqos[p]=m_axi_awqos[p];
        assign bus_awvalid[p]=m_axi_awvalid[p];
        assign m_axi_awready[p]=bus_awready[p];
        assign bus_wdata[p]=m_axi_wdata[p];
        assign bus_wstrb[p]=m_axi_wstrb[p];
        assign bus_wlast[p]=m_axi_wlast[p];
        assign bus_wvalid[p]=m_axi_wvalid[p];
        assign m_axi_wready[p]=bus_wready[p];
        assign m_axi_bresp[p]=bus_bresp[p];
        assign m_axi_bid[p]=bus_bid[p];
        assign m_axi_bvalid[p]=bus_bvalid[p];
        assign bus_bready[p]=m_axi_bready[p];
    end
    axi_multiport_test_memory #(.PORTS(PORTS),.ADDRESS_BITS(18)) memory(.*);
    localparam integer MASK=(1<<18)-1;
    localparam logic [39:0] X=40'(SCRATCH_BASE+41'h10ff0),Y=40'(SCRATCH_BASE+41'h30ff0);
    logic [127:0] xcopy[0:319],wcopy[0:81919],expected[0:31],beat;
    logic [31:0] first,winner;
    logic [15:0] best;
    logic [39:0] weights_addr,output_addr;
    integer fd,ncases,n,cap,inplace,fmode,ee,parsed,out_beats,commands=0;
    integer start_ar,start_aw,target;
    integer port_reads[PORTS],port_writes[PORTS],write_hits[32];
    logic monitor=0;
    always @(posedge clk) if(resetn && monitor) begin
        for(integer p=0;p<PORTS;p++) begin
            if(m_axi_rvalid[p] && m_axi_rready[p]) port_reads[p]++;
            if(m_axi_wvalid[p] && m_axi_wready[p]) port_writes[p]++;
            if(m_axi_arvalid[p] && m_axi_arready[p]) begin
                if(!((m_axi_araddr[p]>=X && m_axi_araddr[p]+16*(int'(m_axi_arlen[p])+1)<=X+5120) ||
                     (m_axi_araddr[p]>=weights_addr && m_axi_araddr[p]+16*(int'(m_axi_arlen[p])+1)<=weights_addr+n*5120)))
                    $fatal(1,"Read escaped hidden/weight ranges");
            end
            if(m_axi_awvalid[p] && m_axi_awready[p]) begin
                if(!cap || m_axi_awaddr[p]<output_addr || m_axi_awaddr[p]+16*(int'(m_axi_awlen[p])+1)>output_addr+out_beats*16)
                    $fatal(1,"Write escaped capture range");
                for(integer j=0;j<=int'(m_axi_awlen[p]);j++) begin
                    integer index;
                    index=(m_axi_awaddr[p]-output_addr)/16+j;
                    write_hits[index]++;
                    if(write_hits[index]!=1) $fatal(1,"Ports wrote overlapping capture beats");
                end
            end
        end
    end
    task launch;
        @(negedge clk);#1;if(!cmd_ready) $fatal(1,"Not ready");cmd_valid=1;
        @(negedge clk);#1;cmd_valid=0;
    endtask
    initial begin
        repeat(3) @(negedge clk);#1;resetn=1;
        fd=$fopen("vectors.txt","r");if(!fd) $fatal(1,"Missing vectors");
        parsed=$fscanf(fd,"%d",ncases);if(parsed!=1) $fatal(1,"Bad vector count");
        repeat(ncases) begin
            monitor=0;
            parsed=$fscanf(fd,"%h %d %d %d %d %d %d %h %h",first,n,cap,inplace,fmode,target,ee,winner,best);
            if(parsed!=9 || n>256) $fatal(1,"Bad header");
            fault=2'(fmode);out_beats=(n+7)/8;
            weights_addr=40'(DDR_BASE+EMBEDDING_OFFSET+41'(first)*5120);output_addr=inplace ? X : Y;
            for(integer i=0;i<320;i++) begin
                parsed=$fscanf(fd,"%h",beat);if(parsed!=1) $fatal(1,"Hidden fixture");
                xcopy[i]=beat;memory.memory[((X+i*16)>>4)&MASK]=beat;
            end
            for(integer i=0;i<n*320;i++) begin
                parsed=$fscanf(fd,"%h",beat);if(parsed!=1) $fatal(1,"Weight fixture");
                wcopy[i]=beat;memory.memory[((weights_addr+i*16)>>4)&MASK]=beat;
            end
            for(integer i=0;i<out_beats;i++) begin
                parsed=$fscanf(fd,"%h",expected[i]);if(parsed!=1) $fatal(1,"Logit fixture");
                if(!inplace) memory.memory[((output_addr+i*16)>>4)&MASK]='1;
            end
            memory.memory[((output_addr-16)>>4)&MASK]='1;
            if(!inplace) memory.memory[((output_addr+out_beats*16)>>4)&MASK]='1;
            for(integer p=0;p<PORTS;p++) begin port_reads[p]=0;port_writes[p]=0;end
            for(integer i=0;i<32;i++) write_hits[i]=0;
            cmd_first_row=first;cmd_rows=n;cmd_hidden_addr=X;cmd_capture=cap!=0;cmd_logits_addr=cap ? output_addr : '1;
            start_ar=memory.accepted_ar;start_aw=memory.accepted_aw;monitor=1;
            launch();cmd_first_row='1;cmd_rows=0;cmd_hidden_addr=0;cmd_logits_addr=0;cmd_capture=!cmd_capture;
            wait(done);@(negedge clk);#1;monitor=0;
            if(busy || errors!==4'(ee) || memory.rc || memory.wc || memory.bc) $fatal(1,"Incomplete drain/error %h expected %h",errors,ee);
            if(ee) begin
                if(selected_token!==32'hffffffff || selected_logit!==0) $fatal(1,"Fault published token");
            end else if(selected_token!==winner || selected_logit!==best) $fatal(1,"Wrong exact argmax");
            begin
                integer active,observed_reads,observed_writes;
                active=0;observed_reads=0;observed_writes=0;
                for(integer p=0;p<PORTS;p++) begin
                    if(port_reads[p]) active++;
                    observed_reads+=port_reads[p];observed_writes+=port_writes[p];
                    $display("PORT case=%0d port=%0d reads=%0d writes=%0d",commands,p,port_reads[p],port_writes[p]);
                end
                if(n>=8*PORTS && !inplace && active!=PORTS) $fatal(1,"Unutilized port");
                if(inplace && active!=1) $fatal(1,"Unsafe in-place capture");
                if(completed_rows!=n || read_beats!=320*(active+n) || write_beats!=(cap ? out_beats : 0) || read_beats!=observed_reads || write_beats!=observed_writes)
                    $fatal(1,"Traffic/count mismatch");
            end
            if(cap) for(integer i=0;i<out_beats;i++) begin
                if(memory.memory[((output_addr+i*16)>>4)&MASK]!==expected[i] || write_hits[i]!=1) $fatal(1,"Wrong captured logit/padding");
            end
            if(!cap && memory.accepted_aw!=start_aw) $fatal(1,"Disabled capture wrote");
            if(memory.memory[((output_addr-16)>>4)&MASK]!=='1) $fatal(1,"Leading canary");
            if(!inplace && memory.memory[((output_addr+out_beats*16)>>4)&MASK]!=='1) $fatal(1,"Trailing canary");
            for(integer i=0;i<320;i++)
                if((!inplace || !cap || i>=out_beats) && memory.memory[((X+i*16)>>4)&MASK]!==xcopy[i]) $fatal(1,"Hidden modified");
            for(integer i=0;i<n*320;i++)
                if(memory.memory[((weights_addr+i*16)>>4)&MASK]!==wcopy[i]) $fatal(1,"Weights modified");
            $display("PROFILE case=%0d ports=%0d rows=%0d capture=%0d inplace=%0d fault=%0d cycles=%0d reads=%0d writes=%0d",commands,PORTS,n,cap,inplace,fmode,cycles,read_beats,write_beats);
            repeat(2) @(negedge clk);if(!done) $fatal(1,"Done not sticky");
            ack=1;@(negedge clk);#1;ack=0;if(done) $fatal(1,"ACK failed");commands++;
        end
        $display("PASS: %0d ports, %0d exact wide DMA commands",PORTS,commands);$finish;
    end
    initial begin #100000000; $fatal(1,"Watchdog");end
endmodule
