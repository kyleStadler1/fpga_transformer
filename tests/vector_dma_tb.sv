`timescale 1ns / 1ps
// Exercise the vector DMA against the queued AXI test memory: reference
// results from the checkpoint trace, in-place results, canaries around the
// destination, rejected descriptors, AXI faults and reset recovery.
module vector_dma_tb;
    logic clk=0;
    always #5 clk=~clk;
    logic resetn=0, cmd_valid=0, cmd_ready, busy, done, ack=0;
    logic [2:0] cmd_op=0;
    logic [15:0] cmd_length=0, cmd_position=0;
    logic [31:0] cmd_epsilon=0;
    logic [39:0] cmd_a_addr, cmd_b_addr, cmd_y_addr;
    logic [6:0] errors;
    logic [31:0] cycles, read_beats, write_beats, read_wait, inverse;
    logic [39:0] m_axi_araddr;
    logic [7:0] m_axi_arlen;
    logic [2:0] m_axi_arsize;
    logic [1:0] m_axi_arburst;
    logic [5:0] m_axi_arid;
    logic [3:0] m_axi_arcache;
    logic [2:0] m_axi_arprot;
    logic m_axi_arlock;
    logic [3:0] m_axi_arqos;
    logic m_axi_arvalid, m_axi_arready;
    logic [127:0] m_axi_rdata;
    logic [1:0] m_axi_rresp;
    logic [5:0] m_axi_rid;
    logic m_axi_rlast, m_axi_rvalid, m_axi_rready;
    logic [39:0] m_axi_awaddr;
    logic [7:0] m_axi_awlen;
    logic [2:0] m_axi_awsize;
    logic [1:0] m_axi_awburst;
    logic [5:0] m_axi_awid;
    logic [3:0] m_axi_awcache;
    logic [2:0] m_axi_awprot;
    logic m_axi_awlock;
    logic [3:0] m_axi_awqos;
    logic m_axi_awvalid, m_axi_awready;
    logic [127:0] m_axi_wdata;
    logic [15:0] m_axi_wstrb;
    logic m_axi_wlast, m_axi_wvalid, m_axi_wready;
    logic [1:0] m_axi_bresp;
    logic [5:0] m_axi_bid;
    logic m_axi_bvalid, m_axi_bready;
    logic [1:0] fault=0;

    vector_dma dut(.*);
    axi_test_memory mem(.clk(clk),.resetn(resetn),.fault(fault),.araddr(m_axi_araddr),.arlen(m_axi_arlen),.arsize(m_axi_arsize),.arburst(m_axi_arburst),.arid(m_axi_arid),.arcache(m_axi_arcache),.arprot(m_axi_arprot),.arlock(m_axi_arlock),.arqos(m_axi_arqos),.arvalid(m_axi_arvalid),.arready(m_axi_arready),.rdata(m_axi_rdata),.rresp(m_axi_rresp),.rid(m_axi_rid),.rlast(m_axi_rlast),.rvalid(m_axi_rvalid),.rready(m_axi_rready),.awaddr(m_axi_awaddr),.awlen(m_axi_awlen),.awsize(m_axi_awsize),.awburst(m_axi_awburst),.awid(m_axi_awid),.awcache(m_axi_awcache),.awprot(m_axi_awprot),.awlock(m_axi_awlock),.awqos(m_axi_awqos),.awvalid(m_axi_awvalid),.awready(m_axi_awready),.wdata(m_axi_wdata),.wstrb(m_axi_wstrb),.wlast(m_axi_wlast),.wvalid(m_axi_wvalid),.wready(m_axi_wready),.bresp(m_axi_bresp),.bid(m_axi_bid),.bvalid(m_axi_bvalid),.bready(m_axi_bready));

    localparam logic [39:0] A=40'h800001000, B=40'h800009000, Y=40'h800011000;
    logic [127:0] expected [0:863];
    integer cases, count, length, operation, place, position=0, checked=0, tick=0;
    integer file_cases, file_a, file_b, file_y;
    logic [31:0] epsilon;
    logic [39:0] check_y;
    logic [127:0] beat;
    integer profile=0, profile_active=0, phase_core[0:15], phase_reduce[0:16];
    integer p_a_take, p_b_take, p_y_take, p_a_stall, p_b_stall, p_y_stall;
    integer p_square_wait, p_issue;

    always @(posedge clk) begin
        if (resetn && profile_active) begin
            case (dut.core.state)
                dut.core.IDLE: phase_core[0]++;
                dut.core.LOAD: phase_core[1]++;
                dut.core.SETTLE: phase_core[2]++;
                dut.core.MEAN: phase_core[3]++;
                dut.core.EPS_ALIGN: phase_core[4]++;
                dut.core.EPS_ROUND: phase_core[5]++;
                dut.core.ROOT: phase_core[6]++;
                dut.core.INVERSE: phase_core[7]++;
                dut.core.PRIME: phase_core[8]++;
                dut.core.PREFILL: phase_core[9]++;
                dut.core.RUN: phase_core[10]++;
                dut.core.FLUSH: phase_core[11]++;
                dut.core.EPS_PREPARE: phase_core[12]++;
                dut.core.EPS_ADD: phase_core[13]++;
                dut.core.EPS_SHIFT: phase_core[14]++;
                default: phase_core[15]++;
            endcase
            case (dut.core.reducer.state)
                dut.core.reducer.IDLE: phase_reduce[0]++;
                dut.core.reducer.BODY_INPUT: phase_reduce[1]++;
                dut.core.reducer.INPUT_VALUE: phase_reduce[2]++;
                dut.core.reducer.INPUT_ROUND: phase_reduce[3]++;
                dut.core.reducer.FLUSH_ALIGN: phase_reduce[4]++;
                dut.core.reducer.FLUSH_ROUND: phase_reduce[5]++;
                dut.core.reducer.MERGE_ALIGN: phase_reduce[6]++;
                dut.core.reducer.MERGE_ROUND: phase_reduce[7]++;
                dut.core.reducer.COMBINE_ALIGN: phase_reduce[8]++;
                dut.core.reducer.COMBINE_ROUND: phase_reduce[9]++;
                dut.core.reducer.SUM_ALIGN: phase_reduce[10]++;
                dut.core.reducer.SUM_ROUND: phase_reduce[11]++;
                dut.core.reducer.ADD: phase_reduce[12]++;
                dut.core.reducer.ALIGN: phase_reduce[13]++;
                dut.core.reducer.PREPARE_ROUND: phase_reduce[14]++;
                dut.core.reducer.FINISH_ADD: phase_reduce[15]++;
                dut.core.reducer.SHIFT_ROUND: phase_reduce[16]++;
                default: phase_reduce[0]++;
            endcase
            if (dut.core.a_valid && dut.core.a_ready) p_a_take++;
            if (dut.core.b_valid && dut.core.b_ready) p_b_take++;
            if (dut.core.out_valid && dut.core.out_ready) p_y_take++;
            if (dut.core.a_valid && !dut.core.a_ready) p_a_stall++;
            if (dut.core.b_valid && !dut.core.b_ready) p_b_stall++;
            if (dut.core.out_valid && !dut.core.out_ready) p_y_stall++;
            if (dut.core.state==dut.core.LOAD && dut.core.normalizing && dut.core.square_lane!=8)
                p_square_wait++;
            if (dut.core.issue_fire) p_issue++;
        end
    end

    always @(posedge clk) begin
        tick++;
        if (tick>4000000) $fatal(1,"Vector DMA simulation timeout");
    end

    task automatic launch;
        @(negedge clk); #1;
        if (!cmd_ready) $fatal(1,"DMA not ready");
        cmd_valid=1;
        @(negedge clk); #1; cmd_valid=0;
    endtask

    task automatic finish(input [6:0] expected_error, input logic check_data);
        wait (done); @(negedge clk); #1;
        if (profile) profile_active=0;
        if (errors!==expected_error || busy || mem.rc || mem.wc || mem.bc)
            $fatal(1,"DMA drain or error mismatch: op=%0d length=%0d position=%0d got %b expected %b",operation,length,position,errors,expected_error);
        if (!expected_error[0]) begin
            if (check_data)
                for (int index=0;index<count;index++)
                    if (mem.memory[((check_y+index*16)>>4)&32767]!==expected[index])
                        $fatal(1,"Result mismatch at beat %0d: %032h vs %032h",index,
                               mem.memory[((check_y+index*16)>>4)&32767],expected[index]);
            if (mem.memory[((check_y-16)>>4)&32767]!=='1 ||
                mem.memory[((check_y+count*16)>>4)&32767]!=='1)
                $fatal(1,"Write damaged canary");
            if (write_beats!=count) $fatal(1,"Write beat counter wrong: %0d vs %0d",write_beats,count);
            if (read_beats!=count*((operation==1||operation==2||operation==4) ? 2 : 1))
                $fatal(1,"Read beat counter wrong: %0d",read_beats);
        end else if (read_beats || write_beats || cycles) $fatal(1,"Rejected command generated work");
        repeat (4) @(negedge clk); #1;
        if (!done) $fatal(1,"Done not sticky");
        ack=1; @(negedge clk); #1; ack=0;
        if (done) $fatal(1,"Ack failed");
        checked++;
    endtask

    task automatic defaults;
        cmd_op=operation; cmd_length=length; cmd_epsilon=epsilon; cmd_position=position;
        cmd_a_addr=A; cmd_b_addr=B; cmd_y_addr=place ? A : Y; check_y=place ? A : Y;
    endtask

    initial begin
        if (!$value$plusargs("CASES=%d",cases)) $fatal(1,"Missing cases");
        profile=$test$plusargs("PROFILE");
        file_cases=$fopen("vector_dma_cases.txt","r");
        file_a=$fopen("vector_dma_a.hex","r"); file_b=$fopen("vector_dma_b.hex","r");
        file_y=$fopen("vector_dma_y.hex","r");
        if (!file_cases || !file_a || !file_b || !file_y) $fatal(1,"Missing vectors");
        repeat (3) @(negedge clk); #1; resetn=1;
        for (int c=0;c<cases;c++) begin
            if ($fscanf(file_cases,"%d %d %h %d %d",operation,length,epsilon,place,position)!=5)
                $fatal(1,"Missing case");
            count=length/8;
            for (int i=0;i<count;i++) begin
                if ($fscanf(file_a,"%h",beat)!=1) $fatal(1,"Missing first operand");
                mem.memory[((A+i*16)>>4)&32767]=beat;
                if ($fscanf(file_b,"%h",beat)!=1) $fatal(1,"Missing second operand");
                mem.memory[((B+i*16)>>4)&32767]=beat;
                if ($fscanf(file_y,"%h",beat)!=1) $fatal(1,"Missing answer");
                expected[i]=beat;
            end
            for (int i=-1;i<=count;i++)
                if (i<0 || i==count) mem.memory[(((place ? A : Y)+i*16)>>4)&32767]='1;
            defaults();
            if (profile) begin
                for (int i=0;i<=15;i++) phase_core[i]=0;
                for (int i=0;i<=16;i++) phase_reduce[i]=0;
                p_a_take=0; p_b_take=0; p_y_take=0; p_a_stall=0; p_b_stall=0; p_y_stall=0;
                p_square_wait=0; p_issue=0;
                profile_active=1;
            end
            launch();
            // Changing the descriptor after acceptance cannot alter this command.
            cmd_op=0; cmd_length=0; cmd_epsilon=0; cmd_position=6000; cmd_a_addr=0; cmd_b_addr=0; cmd_y_addr=0;
            finish(0,1);
            if (profile) begin
                $display("PROFILE op=%0d len=%0d total=%0d read_wait=%0d a_take=%0d b_take=%0d issue=%0d out_take=%0d a_stall=%0d b_stall=%0d downstream_stall=%0d square_serial=%0d core_state_cycles={IDLE:%0d,LOAD:%0d,SETTLE:%0d,MEAN:%0d,EPS_ALIGN:%0d,EPS_ROUND:%0d,ROOT:%0d,INVERSE:%0d,PRIME:%0d,PREFILL:%0d,RUN:%0d,FLUSH:%0d,EPS_PREPARE:%0d,EPS_ADD:%0d,EPS_SHIFT:%0d} reducer_cycles={BODY_INPUT:%0d,INPUT_VALUE:%0d,INPUT_ROUND:%0d,FLUSH_ALIGN:%0d,FLUSH_ROUND:%0d,MERGE_ALIGN:%0d,MERGE_ROUND:%0d,COMBINE_ALIGN:%0d,COMBINE_ROUND:%0d,SUM_ALIGN:%0d,SUM_ROUND:%0d,ADD:%0d,ALIGN:%0d,PREPARE_ROUND:%0d,FINISH_ADD:%0d,SHIFT_ROUND:%0d}",
                    operation,length,cycles,read_wait,p_a_take,p_b_take,p_issue,p_y_take,
                    p_a_stall,p_b_stall,p_y_stall,p_square_wait,
                    phase_core[0],phase_core[1],phase_core[2],phase_core[3],phase_core[4],phase_core[5],phase_core[6],phase_core[7],phase_core[8],phase_core[9],phase_core[10],phase_core[11],phase_core[12],phase_core[13],phase_core[14],
                    phase_reduce[1],phase_reduce[2],phase_reduce[3],phase_reduce[4],phase_reduce[5],phase_reduce[6],phase_reduce[7],phase_reduce[8],phase_reduce[9],phase_reduce[10],phase_reduce[11],phase_reduce[12],phase_reduce[13],phase_reduce[14],phase_reduce[15],phase_reduce[16]);
            end
        end
        // AXI read and write faults reach the status word.
        operation=1; length=128; epsilon=32'h3727c5ac; place=0;
        count=length/8;
        for (int i=-1;i<=count;i++) if (i<0 || i==count) mem.memory[((Y+i*16)>>4)&32767]='1;
        for (int f=1;f<=2;f++) begin
            fault=f; defaults(); launch(); finish(f==1 ? 7'b0100000 : 7'b1000000,0);
        end
        fault=0;
        begin
            integer before_ar, before_aw;
            before_ar=mem.accepted_ar; before_aw=mem.accepted_aw;
            for (int i=0;i<10;i++) begin
                defaults();
                case (i)
                    0: cmd_length=0;
                    1: cmd_length=6920;
                    2: cmd_length=12;
                    3: cmd_op=6;
                    4: cmd_op=7;
                    5: cmd_a_addr=A+16'd8;
                    6: begin cmd_y_addr=Y+16'd8; check_y=cmd_y_addr; end
                    7: cmd_a_addr=40'h7ffffff00;
                    8: begin cmd_y_addr=40'h87ffffff0; check_y=cmd_y_addr; end
                    // A result may share the first operand but never the second.
                    9: begin cmd_y_addr=B; check_y=B; end
                endcase
                launch(); finish(7'b0000001,0);
            end
            if (mem.accepted_ar!=before_ar || mem.accepted_aw!=before_aw)
                $fatal(1,"Rejected command touched AXI");
        end
        // Reject partial-head geometry, positions outside the context, and
        // overlap that could overwrite the next head before it is buffered.
        operation=5; length=2560; position=4095; place=0;
        for (int i=0;i<5;i++) begin
            defaults();
            case (i)
                0: cmd_position=4096;
                1: cmd_length=136;
                2: cmd_length=3328;
                3: cmd_y_addr=A+16;
                4: cmd_y_addr=A-16;
            endcase
            launch(); finish(1,0);
        end
        // RoPE must drain read/write response faults as the vector core does.
        operation=5; length=128; position=0; count=16; place=0;
        for (int i=-1;i<=count;i++) if (i<0 || i==count) mem.memory[((Y+i*16)>>4)&32767]='1;
        for (int f=1;f<=2;f++) begin
            fault=f; defaults(); launch(); finish(f==1 ? 7'b0100000 : 7'b1000000,0);
        end
        fault=0;
        // Reset while the reduction and the second pass are in flight.
        operation=4; length=2560; epsilon=32'h3727c5ac; place=0; count=length/8;
        for (int i=0;i<count;i++) begin
            mem.memory[((A+i*16)>>4)&32767]={8{16'h3f80}};
            mem.memory[((B+i*16)>>4)&32767]={8{16'h3f80}};
        end
        defaults(); launch(); repeat (200) @(negedge clk); #1;
        if (!busy) $fatal(1,"Reset case never started");
        resetn=0; repeat (3) @(negedge clk); #1;
        if (busy || done || errors || m_axi_arvalid || m_axi_awvalid || m_axi_wvalid)
            $fatal(1,"DMA reset failed");
        resetn=1;
        for (int i=-1;i<=count;i++) if (i<0 || i==count) mem.memory[((Y+i*16)>>4)&32767]='1;
        defaults(); launch(); finish(0,0);
        $display("PASS: %0d vector DMA commands, reference results, canaries, bounds, faults and reset",
                 checked);
        $finish;
    end
endmodule
