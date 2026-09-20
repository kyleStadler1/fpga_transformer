`timescale 1ns/1ps
module lm_head_width_tb #(parameter integer PORTS=3);
    import bitnet_board_pkg::*;
    logic clk=0; always #5 clk=~clk;
    logic resetn=0,cmd_valid=0,cmd_ready,cmd_capture=0,ack=0,busy,done;
    logic [39:0] cmd_hidden_addr,cmd_logits_addr,child_hidden_addr,child_logits_addr[PORTS];
    logic [31:0] cmd_first_row,cmd_rows,selected_token,completed_rows,cycles,read_beats,write_beats;
    logic [15:0] selected_logit,child_logit[PORTS];
    logic [3:0] errors,child_errors[PORTS];
    logic [2:0] engine_errors,child_engine_errors[PORTS];
    logic [PORTS-1:0] child_cmd_valid,child_cmd_ready,child_done;
    logic [31:0] child_first_row[PORTS],child_rows[PORTS],child_token[PORTS],child_completed_rows[PORTS],child_read_beats[PORTS],child_write_beats[PORTS];
    logic child_capture;
    integer remaining[PORTS],accepts[PORTS],tick=0,checks=0;
    integer mode=0,fault_lane=-1,expected_rows;
    logic overlap_mode=0;
    logic [31:0] first_seen[PORTS],rows_seen[PORTS];
    lm_head_partition_controller #(.PORTS(PORTS)) dut(.*);
    for(genvar i=0;i<PORTS;i++) assign child_cmd_ready[i]=resetn && remaining[i]==0 && tick%(i+2)==0;
    always @(posedge clk) begin
        tick<=tick+1;
        for(integer i=0;i<PORTS;i++) begin
            if(!resetn) begin
                remaining[i]<=0;accepts[i]<=0;child_done[i]<=0;child_errors[i]<=0;child_engine_errors[i]<=0;
                child_token[i]<=0;child_completed_rows[i]<=0;child_read_beats[i]<=0;child_write_beats[i]<=0;child_logit[i]<=0;
                first_seen[i]<=0;rows_seen[i]<=0;
            end else if(child_cmd_valid[i] && child_cmd_ready[i]) begin
                if(child_rows[i]==0 || child_first_row[i]<123 || child_first_row[i]+child_rows[i]>123+expected_rows)
                    $fatal(1,"Child escaped vocabulary interval");
                if(child_hidden_addr!=SCRATCH_BASE+4096 || child_capture!=cmd_capture ||
                   child_logits_addr[i]!=(overlap_mode ? SCRATCH_BASE+4096 : SCRATCH_BASE+16384)+2*(child_first_row[i]-123))
                    $fatal(1,"Capture offset/input mismatch");
                if((child_first_row[i]-123)%8!=0) $fatal(1,"Capture partition is not beat aligned");
                if(overlap_mode && i!=0) $fatal(1,"In-place capture used multiple children");
                accepts[i]<=accepts[i]+1;first_seen[i]<=child_first_row[i];rows_seen[i]<=child_rows[i];
                remaining[i]<=3+(PORTS-i)*4;child_done[i]<=0;
                child_token[i]<=child_first_row[i];child_completed_rows[i]<=child_rows[i];
                child_read_beats[i]<=320+320*child_rows[i];child_write_beats[i]<=child_capture ? (child_rows[i]+7)/8 : 0;
                child_logit[i]<=mode==0 ? 16'h3f80 : mode==1 ? (i%2 ? 16'h8000 : 16'h0000) : 16'(16'h3f80+i);
                child_errors[i]<=fault_lane==i ? 4'h8 : 0;child_engine_errors[i]<=fault_lane==i ? 3'h2 : 0;
            end else if(remaining[i]>0) begin
                remaining[i]<=remaining[i]-1;
                if(remaining[i]==1) child_done[i]<=1;
            end
        end
    end
    task run_case(input integer rows,cap,alias_input,value_mode,failed_lane);
        integer before_count[PORTS],cursor,total_reads,total_writes,used,winner;
        logic expected_fault;
        @(negedge clk);
        expected_rows=rows;mode=value_mode;fault_lane=failed_lane;overlap_mode=alias_input!=0;
        cmd_hidden_addr=SCRATCH_BASE+4096;cmd_logits_addr=alias_input ? cmd_hidden_addr : SCRATCH_BASE+16384;
        cmd_first_row=123;cmd_rows=rows;cmd_capture=cap!=0;
        for(integer i=0;i<PORTS;i++) before_count[i]=accepts[i];
        if(!cmd_ready) $fatal(1,"Parent did not release command");
        cmd_valid=1;@(negedge clk);cmd_valid=0;
        cmd_rows=0;cmd_first_row='1;cmd_hidden_addr=0;cmd_logits_addr=0;
        wait(done);@(negedge clk);
        cursor=123;used=0;total_reads=0;total_writes=0;winner=0;expected_fault=0;
        for(integer i=0;i<PORTS;i++) begin
            if(remaining[i]!=0 || accepts[i]-before_count[i]>1) $fatal(1,"Early completion or repeated launch");
            if(accepts[i]!=before_count[i]) begin
                if(first_seen[i]!=cursor) $fatal(1,"Partition gap/overlap");
                cursor+=rows_seen[i];used++;
                total_reads+=320+320*rows_seen[i];total_writes+=cap ? (rows_seen[i]+7)/8 : 0;
                if(mode==2) winner=i;
                if(failed_lane==i) expected_fault=1;
            end
        end
        if(busy || cursor!=123+rows || completed_rows!=rows || read_beats!=total_reads || write_beats!=total_writes)
            $fatal(1,"Coverage/counter mismatch");
        if(cap && total_writes!=(rows+7)/8) $fatal(1,"Capture padding crossed partition");
        if(rows>=8*PORTS && !alias_input && used!=PORTS) $fatal(1,"Available ports idle");
        if(errors!=(expected_fault ? 8 : 0) || engine_errors!=(expected_fault ? 2 : 0)) $fatal(1,"Lost child fault");
        if(expected_fault) begin
            if(selected_token!==32'hffffffff) $fatal(1,"Fault produced winner");
        end else if(selected_token!=first_seen[winner] || selected_logit!=child_logit[winner]) $fatal(1,"Wrong argmax/tie");
        repeat(2) @(negedge clk);
        if(!done) $fatal(1,"Completion not held");
        ack=1;@(negedge clk);ack=0;checks++;
    endtask
    initial begin
        repeat(3) @(negedge clk);resetn=1;
        for(integer n=1;n<=65;n++) begin
            run_case(n,0,0,0,-1);run_case(n,1,0,1,-1);run_case(n,1,1,2,-1);
        end
        for(integer i=0;i<PORTS;i++) run_case(128,1,0,2,i);
        run_case(128,1,0,2,-1);run_case(128128,0,0,2,-1);
        $display("PASS: %0d ports, %0d width cases",PORTS,checks);$finish;
    end
    initial begin #1000000; $fatal(1,"Width test timeout");end
endmodule
