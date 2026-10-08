`timescale 1ns / 1ps
module fp32_exp_negative_group_tb;
    logic clk=0,resetn=0,in_valid=0,in_ready,out_valid,out_ready=0,out_error;
    logic [3:0] in_slot=0,out_slot=0;
    logic [31:0] in_value=0,out_value;
    always #5 clk=~clk;

    fp32_exp_negative_group dut(.*);
    logic [68:0] vectors[0:31];
    integer count,accepted=0,received=0,cycles=0;
    logic [31:0] rng=32'h5a17c0de;
    integer fma_accepted[0:15];

    always @(posedge clk) begin
        if (!resetn) begin
            for (integer slot=0;slot<16;slot++) fma_accepted[slot]<=0;
        end else if (dut.operands_valid && dut.fma_ready) begin
            fma_accepted[dut.operands_tag]<=fma_accepted[dut.operands_tag]+1;
        end
    end

    task automatic reset_core;
        @(negedge clk); #1; resetn=0; in_valid=0; out_ready=0;
        repeat(3) @(negedge clk); #1;
        if (in_ready || out_valid) $fatal(1,"Group reset interface active");
        for (integer slot=0;slot<16;slot++) begin
            out_slot=4'(slot); #1;
            if (out_valid) $fatal(1,"Stale group result after reset in slot%0d",slot);
        end
        resetn=1;
    endtask

    task automatic send_batch(input integer first);
        for (integer slot=0;slot<16;slot++) begin
            @(negedge clk); #1;
            in_slot=4'(slot); in_value=vectors[first+slot][64:33]; in_valid=1;
            #1;
            if (!in_ready) $fatal(1,"Context slot%0d unavailable before batch input%0d resetn=%b state=%b accepted=%0d",slot,slot,resetn,dut.state[slot],accepted);
            @(posedge clk); #1;
            accepted++;
        end
        @(negedge clk); #1; in_valid=0;
        if (accepted>32) $fatal(1,"More than 32 context inputs");
    endtask

    initial begin
        if (!$value$plusargs("CASES=%d",count) || count!=32)
            $fatal(1,"Expected exactly two bounded 16-context batches");
        $readmemh("vectors.hex",vectors,0,count-1);
        repeat(3) @(negedge clk); #1; resetn=1;

        // Abort with all contexts occupied and shared FMA work in flight.
        send_batch(0);
        repeat(7) @(negedge clk);
        reset_core();

        // Refill all sixteen contexts at II=1. Hold slot zero's completed
        // result while the other contexts finish and preserve their results.
        out_slot=0; out_ready=0;
        send_batch(16);
        for (integer cycle=0;cycle<1000;cycle++) begin
            logic all_valid;
            all_valid=1;
            for (integer slot=0;slot<16;slot++) begin
                out_slot=4'(slot); #1;
                if (!out_valid) all_valid=0;
                else if ({out_error,out_value}!==vectors[16+slot][32:0])
                    $fatal(1,"Held group result mismatch slot%0d got=%h expected=%h",slot,{out_error,out_value},vectors[16+slot][32:0]);
            end
            out_slot=0; #1;
            if (all_valid) break;
            @(negedge clk); #1;
        end
        if (!out_valid) $fatal(1,"Timed out waiting for all 16 context results");
        begin
            logic [32:0] held;
            held={out_error,out_value};
            repeat(24) begin
                @(negedge clk); #1;
                if (!out_valid || {out_error,out_value}!==held)
                    $fatal(1,"Selected context output changed under stall");
            end
        end

        // Drain in slot order with deterministic backpressure and check every
        // result against the host's exact SLEEF sequence.
        for (integer slot=0;slot<16;slot++) begin
            out_slot=4'(slot); #1;
            if (!out_valid || {out_error,out_value}!==vectors[16+slot][32:0])
                $fatal(1,"Context result mismatch before drain slot%0d",slot);
            rng={rng[30:0],rng[31]^rng[21]^rng[1]^rng[0]};
            repeat(rng[2:0]) begin
                @(negedge clk); #1;
                if (!out_valid || {out_error,out_value}!==vectors[16+slot][32:0])
                    $fatal(1,"Context result changed during drain stall slot%0d",slot);
            end
            out_ready=1; @(posedge clk); #1; out_ready=0; received++;
        end
        if (received!=16) $fatal(1,"Missing context results");
        for (integer slot=0;slot<16;slot++) begin
            out_slot=4'(slot); #1;
            if (out_valid) $fatal(1,"Context slot%0d did not release",slot);
            if (vectors[16+slot][64] && vectors[16+slot][63:33]!=31'd0 &&
                vectors[16+slot][63:33]<31'h42d00000) begin
                if (fma_accepted[slot]!=13)
                    $fatal(1,"Context slot%0d issued %0d FMA operations, expected 13",slot,fma_accepted[slot]);
            end else if (fma_accepted[slot]!=0)
                $fatal(1,"Bypass slot%0d issued %0d FMA operations",slot,fma_accepted[slot]);
            $display("FMA_TAG_COUNT slot=%0d accepted=%0d",slot,fma_accepted[slot]);
        end
        $display("PASS: 16 overlapping exponential contexts, 32 total inputs, exact results, output stalls and active reset");
        $finish;
    end
endmodule
