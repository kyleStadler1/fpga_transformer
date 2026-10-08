`timescale 1ns / 1ps
// Sixteen independent SLEEF xexpf sequences share one II=1 FP32 FMA.
// Slots hold completed results until their caller retires them in score order.
module fp32_exp_negative_group (
    input logic clk,resetn,
    input logic in_valid,
    output logic in_ready,
    input logic [3:0] in_slot,
    input logic [31:0] in_value,
    output logic out_valid,
    input logic out_ready,
    input logic [3:0] out_slot,
    output logic [31:0] out_value,
    output logic out_error
);
    import bitnet_fp32_pkg::*;
    typedef enum logic [2:0] {EMPTY,READY,WAIT_FMA,RANGE,EMIT} state_t;
    state_t state [0:15];
    logic [3:0] operation [0:15];
    logic [31:0] input_q [0:15],q_float [0:15],residual [0:15];
    logic [31:0] polynomial [0:15],square [0:15],result [0:15];
    logic [7:0] power [0:15];
    logic error [0:15];
    logic [3:0] next_slot,issue_slot,fma_slot;
    logic issue_valid,fma_ready,fma_valid;
    logic selected_valid,selected_ready;
    logic [3:0] selected_slot;
    logic operands_valid,operands_ready;
    logic [3:0] operands_tag;
    logic [31:0] operands_a,operands_b,operands_c;
    logic [31:0] operand_a,operand_b,operand_c,fma_value;
    logic [7:0] scale_exponent;
    logic [8:0] scale_count;

    function automatic logic [31:0] encode_power(input logic [7:0] p);
        fp32_partial_t integer_q;
        begin
            integer_q='{special:1'b0,value:32'd0,sign:p!=0,
                        exponent:12'sd150,significand:{44'd0,p}};
            encode_power=fp32_round(integer_q);
        end
    endfunction

    // Search from the context after the last issue. This rotates fairly even
    // when a context takes the extra integer-range conversion cycle.
    always_comb begin
        issue_valid=0;
        issue_slot=next_slot;
        for (integer offset=0;offset<16;offset++) begin
            if (!issue_valid && state[4'(next_slot+4'(offset))]==READY) begin
                issue_valid=1;
                issue_slot=4'(next_slot+4'(offset));
            end
        end
    end
    // Reserve a selected context immediately. The selection and operand
    // stages each hold valid, tag and data together if their consumer stalls.
    assign operands_ready=!operands_valid || fma_ready;
    assign selected_ready=!selected_valid || operands_ready;
    assign in_ready=resetn && state[in_slot]==EMPTY;
    assign out_valid=resetn && state[out_slot]==EMIT;
    assign out_value=result[out_slot];
    assign out_error=error[out_slot];

    always_comb begin
        operand_a=0; operand_b=0; operand_c=0;
        scale_count={1'b0,power[selected_slot]}+(operation[selected_slot]==11 ? 9'd1 : 9'd0);
        scale_exponent=8'd127-8'(scale_count>>1);
        case (operation[selected_slot])
            0: begin operand_a=input_q[selected_slot]; operand_b=32'h3fb8aa3b; end
            1: begin operand_a=q_float[selected_slot]; operand_b=32'hbf317200; operand_c=input_q[selected_slot]; end
            2: begin operand_a=q_float[selected_slot]; operand_b=32'hb5bfbe8e; operand_c=residual[selected_slot]; end
            3: begin operand_a=32'h39502bda; operand_b=residual[selected_slot]; operand_c=32'h3ab696c9; end
            4: begin operand_a=polynomial[selected_slot]; operand_b=residual[selected_slot]; operand_c=32'h3c0888a6; end
            5: begin operand_a=polynomial[selected_slot]; operand_b=residual[selected_slot]; operand_c=32'h3d2aaa7a; end
            6: begin operand_a=polynomial[selected_slot]; operand_b=residual[selected_slot]; operand_c=32'h3e2aaaab; end
            7: begin operand_a=polynomial[selected_slot]; operand_b=residual[selected_slot]; operand_c=32'h3f000000; end
            8: begin operand_a=residual[selected_slot]; operand_b=residual[selected_slot]; end
            9: begin operand_a=square[selected_slot]; operand_b=polynomial[selected_slot]; operand_c=residual[selected_slot]; end
            10: begin operand_a=32'h3f800000; operand_b=polynomial[selected_slot]; operand_c=32'h3f800000; end
            11,12: begin operand_a=polynomial[selected_slot]; operand_b={1'b0,scale_exponent,23'd0}; end
            default: begin end
        endcase
    end
    fp32_fma_pipeline #(.TAG_WIDTH(4)) fused (
        .clk(clk),.resetn(resetn),.in_valid(operands_valid),.in_ready(fma_ready),
        .in_a(operands_a),.in_b(operands_b),.in_c(operands_c),.in_tag(operands_tag),
        .out_valid(fma_valid),.out_ready(1'b1),.out_value(fma_value),.out_tag(fma_slot)
    );
    always_ff @(posedge clk) begin
        if (!resetn) begin
            next_slot<=0;
            selected_valid<=0; selected_slot<=0;
            operands_valid<=0; operands_tag<=0;
            operands_a<=0; operands_b<=0; operands_c<=0;
            for (integer i=0;i<16;i++) begin
                state[i]<=EMPTY; operation[i]<=0;
                input_q[i]<=0; q_float[i]<=0; residual[i]<=0;
                polynomial[i]<=0; square[i]<=0; result[i]<=0;
                power[i]<=0; error[i]<=0;
            end
        end else begin
            for (integer i=0;i<16;i++)
                if (state[i]==RANGE) begin
                    q_float[i]<=encode_power(power[i]);
                    state[i]<=READY;
                end
            if (in_valid && in_ready) begin
                operation[in_slot]<=0;
                input_q[in_slot]<=in_value;
                error[in_slot]<=0;
                if (fp32_is_nan(in_value) || (!in_value[31] && in_value[30:0]!=0)) begin
                    result[in_slot]<=FP32_QNAN; error[in_slot]<=1; state[in_slot]<=EMIT;
                end else if (in_value[30:0]==0) begin
                    result[in_slot]<=32'h3f800000; state[in_slot]<=EMIT;
                end else if (in_value[30:0]>=31'h42d00000) begin
                    result[in_slot]<=0; state[in_slot]<=EMIT;
                end else state[in_slot]<=READY;
            end
            if (selected_ready) begin
                selected_valid<=issue_valid;
                if (issue_valid) begin
                    selected_slot<=issue_slot;
                    state[issue_slot]<=WAIT_FMA;
                    next_slot<=issue_slot+1'b1;
                end
            end
            if (operands_ready) begin
                operands_valid<=selected_valid;
                if (selected_valid) begin
                    operands_a<=operand_a;
                    operands_b<=operand_b;
                    operands_c<=operand_c;
                    operands_tag<=selected_slot;
                end
            end
            if (fma_valid) begin
                operation[fma_slot]<=operation[fma_slot]+1'b1;
                state[fma_slot]<=READY;
                case (operation[fma_slot])
                    0: begin
                        if (fma_value[30:23]<126) power[fma_slot]<=0;
                        else power[fma_slot]<=8'(fp32_round_shift({40'd0,1'b1,fma_value[22:0]},
                                                   13'sd150-13'({5'd0,fma_value[30:23]})));
                        state[fma_slot]<=RANGE;
                    end
                    1,2: residual[fma_slot]<=fma_value;
                    8: square[fma_slot]<=fma_value;
                    12: begin result[fma_slot]<=fma_value; state[fma_slot]<=EMIT; end
                    default: polynomial[fma_slot]<=fma_value;
                endcase
            end
            if (out_valid && out_ready) state[out_slot]<=EMPTY;
        end
    end
endmodule
