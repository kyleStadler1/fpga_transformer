`timescale 1ns / 1ps
// AXI-Lite registers for separate DDR probe firmware, identity DRP1.
module read_probe_registers #(
    parameter integer OUTSTANDING=8, BURST_BEATS=16, CLOCK_HZ=100000000
) (
    input logic clk,
    input logic resetn,
    input logic [15:0] s_axi_awaddr,
    input logic [2:0] s_axi_awprot,
    input logic s_axi_awvalid,
    output logic s_axi_awready,
    input logic [31:0] s_axi_wdata,
    input logic [3:0] s_axi_wstrb,
    input logic s_axi_wvalid,
    output logic s_axi_wready,
    output logic [1:0] s_axi_bresp,
    output logic s_axi_bvalid,
    input logic s_axi_bready,
    input logic [15:0] s_axi_araddr,
    input logic [2:0] s_axi_arprot,
    input logic s_axi_arvalid,
    output logic s_axi_arready,
    output logic [31:0] s_axi_rdata,
    output logic [1:0] s_axi_rresp,
    output logic s_axi_rvalid,
    input logic s_axi_rready,
    output logic cmd_valid,
    input logic cmd_ready, busy, done, invalid_command,
    input logic [3:0] errors,
    output logic [3:0] cmd_mask,
    output logic [39:0] cmd_addr [0:3],
    output logic [31:0] cmd_bytes [0:3],
    input logic [31:0] cycles,
    input logic [31:0] port_cycles [0:3], beats [0:3],
    input logic [31:0] address_stalls [0:3], data_stalls [0:3], memory_wait [0:3],
    input logic [127:0] checksum [0:3]
);
    import bitnet_board_pkg::*;
    logic aw_pending,w_pending;
    logic [15:0] write_addr;
    logic [31:0] write_data,scratch,ticks;
    logic [3:0] write_strobe;
    wire execute=aw_pending && w_pending && !s_axi_bvalid;
    assign s_axi_awready=resetn && !aw_pending && !s_axi_bvalid;
    assign s_axi_wready=resetn && !w_pending && !s_axi_bvalid;
    assign s_axi_arready=resetn && !s_axi_rvalid;
    function automatic [31:0] merge(input [31:0] old_value,new_value,input [3:0] strobe);
        for(integer b=0;b<4;b++) merge[b*8+:8]=strobe[b] ? new_value[b*8+:8] : old_value[b*8+:8];
    endfunction
    always_ff @(posedge clk) begin : registers
        integer port_index;
        logic [5:0] offset;
        logic [31:0] merged;
        if(!resetn) begin
            aw_pending<=0;w_pending<=0;write_addr<=0;write_data<=0;write_strobe<=0;
            s_axi_bvalid<=0;s_axi_bresp<=0;s_axi_rvalid<=0;s_axi_rresp<=0;s_axi_rdata<=0;
            cmd_valid<=0;cmd_mask<=0;scratch<=0;ticks<=0;
            for(integer p=0;p<4;p++) begin cmd_addr[p]<=0;cmd_bytes[p]<=0;end
        end else begin
            ticks<=ticks+1;
            if(cmd_valid && cmd_ready) cmd_valid<=0;
            if(s_axi_awvalid && s_axi_awready) begin aw_pending<=1;write_addr<=s_axi_awaddr;end
            if(s_axi_wvalid && s_axi_wready) begin w_pending<=1;write_data<=s_axi_wdata;write_strobe<=s_axi_wstrb;end
            if(s_axi_bvalid && s_axi_bready) s_axi_bvalid<=0;
            if(s_axi_rvalid && s_axi_rready) s_axi_rvalid<=0;
            if(execute) begin
                aw_pending<=0;w_pending<=0;s_axi_bvalid<=1;s_axi_bresp<=0;
                if(write_addr[1:0]!=0) s_axi_bresp<=2;
                else if(write_addr==16'h000c) scratch<=merge(scratch,write_data,write_strobe);
                else if(busy || cmd_valid) s_axi_bresp<=2;
                else if(write_addr==16'h0010) begin
                    if(write_strobe[0] && write_data[0]) begin
                        if(cmd_ready) cmd_valid<=1; else s_axi_bresp<=2;
                    end
                end else if(write_addr==16'h0018) begin
                    if(write_strobe[0]) cmd_mask<=write_data[3:0];
                end else if(write_addr>=16'h0100 && write_addr<16'h0200) begin
                    port_index=(write_addr-16'h0100)>>6;offset=write_addr[5:0];
                    case(offset)
                        0: cmd_addr[port_index][31:0]<=merge(cmd_addr[port_index][31:0],write_data,write_strobe);
                        4: begin
                            merged=merge({24'b0,cmd_addr[port_index][39:32]},write_data,write_strobe);
                            cmd_addr[port_index][39:32]<=merged[7:0];
                        end
                        8: cmd_bytes[port_index]<=merge(cmd_bytes[port_index],write_data,write_strobe);
                        default:s_axi_bresp<=2;
                    endcase
                end else s_axi_bresp<=2;
            end
            if(s_axi_arvalid && s_axi_arready) begin
                s_axi_rvalid<=1;s_axi_rresp<=0;s_axi_rdata<=0;
                if(s_axi_araddr[1:0]!=0) s_axi_rresp<=2;
                else case(s_axi_araddr)
                    16'h0000:s_axi_rdata<=32'h44525031;
                    16'h0004:s_axi_rdata<=1;
                    16'h0008:s_axi_rdata<=CLOCK_HZ;
                    16'h000c:s_axi_rdata<=scratch;
                    16'h0010:s_axi_rdata<={20'b0,errors,4'b0,cmd_valid,invalid_command,done,busy};
                    16'h0014:s_axi_rdata<=cycles;
                    16'h0018:s_axi_rdata<={28'b0,cmd_mask};
                    16'h001c:s_axi_rdata<=(OUTSTANDING<<16)|BURST_BEATS;
                    16'h0020:s_axi_rdata<=ticks;
                    default: begin
                        if(s_axi_araddr>=16'h0100 && s_axi_araddr<16'h0200) begin
                            port_index=(s_axi_araddr-16'h0100)>>6;offset=s_axi_araddr[5:0];
                            case(offset)
                                0:s_axi_rdata<=cmd_addr[port_index][31:0];
                                4:s_axi_rdata<={24'b0,cmd_addr[port_index][39:32]};
                                8:s_axi_rdata<=cmd_bytes[port_index];
                                16:s_axi_rdata<=port_cycles[port_index];
                                20:s_axi_rdata<=beats[port_index];
                                24:s_axi_rdata<=address_stalls[port_index];
                                28:s_axi_rdata<=data_stalls[port_index];
                                32:s_axi_rdata<=memory_wait[port_index];
                                36,40,44,48:s_axi_rdata<=checksum[port_index][((offset-36)*8)+:32];
                                default:s_axi_rresp<=2;
                            endcase
                        end else s_axi_rresp<=2;
                    end
                endcase
            end
        end
    end
endmodule
