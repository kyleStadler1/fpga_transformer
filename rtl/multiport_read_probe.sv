`timescale 1ns / 1ps
// Independent read-only AXI streams with simultaneous launch and an always-ready
// sink. No transformer compute. Results persist until the next command/reset.
// Reset requires the AXI fabric to be reset or quiescent as with axi_read_stream.
module multiport_read_probe #(
    parameter integer PORTS=4,
    parameter integer OUTSTANDING=8,
    parameter integer BURST_BEATS=16
) (
    input logic clk, resetn,
    input logic cmd_valid,
    output logic cmd_ready,
    input logic [PORTS-1:0] cmd_mask,
    input logic [39:0] cmd_addr [0:PORTS-1],
    input logic [31:0] cmd_bytes [0:PORTS-1],
    output logic busy, done, invalid_command,
    output logic [PORTS-1:0] errors,
    output logic [31:0] cycles,
    output logic [31:0] port_cycles [0:PORTS-1],
    output logic [31:0] beats [0:PORTS-1],
    output logic [31:0] address_stalls [0:PORTS-1],
    output logic [31:0] data_stalls [0:PORTS-1],
    output logic [31:0] memory_wait [0:PORTS-1],
    output logic [127:0] checksum [0:PORTS-1],
    output logic [39:0] m_axi_araddr [0:PORTS-1],
    output logic [7:0] m_axi_arlen [0:PORTS-1],
    output logic [2:0] m_axi_arsize [0:PORTS-1],
    output logic [1:0] m_axi_arburst [0:PORTS-1],
    output logic [5:0] m_axi_arid [0:PORTS-1],
    output logic [3:0] m_axi_arcache [0:PORTS-1],
    output logic [2:0] m_axi_arprot [0:PORTS-1],
    output logic m_axi_arlock [0:PORTS-1],
    output logic [3:0] m_axi_arqos [0:PORTS-1],
    output logic m_axi_arvalid [0:PORTS-1],
    input logic m_axi_arready [0:PORTS-1],
    input logic [127:0] m_axi_rdata [0:PORTS-1],
    input logic [1:0] m_axi_rresp [0:PORTS-1],
    input logic [5:0] m_axi_rid [0:PORTS-1],
    input logic m_axi_rlast [0:PORTS-1], m_axi_rvalid [0:PORTS-1],
    output logic m_axi_rready [0:PORTS-1]
);
    import bitnet_board_pkg::*;
    logic [PORTS-1:0] pending, child_ready, child_done, child_error;
    logic descriptor_ok;
    wire launch = cmd_valid && cmd_ready;
    assign cmd_ready = resetn && !busy && (&child_ready);
    always_comb begin
        descriptor_ok = |cmd_mask;
        for (integer i=0;i<PORTS;i++) begin
            if (cmd_mask[i] && (cmd_addr[i][3:0]!=0 || cmd_bytes[i]==0 ||
                cmd_bytes[i][3:0]!=0 || {1'b0,cmd_addr[i]}<DDR_BASE ||
                ({1'b0,cmd_addr[i]}+{9'b0,cmd_bytes[i]})>DDR_LIMIT))
                descriptor_ok=0;
        end
    end
    initial if (PORTS<1 || PORTS>4) $fatal(1,"PORTS must be 1..4");
    for (genvar p=0;p<PORTS;p++) begin : ports
        wire [127:0] data;
        wire data_valid;
        wire [31:0] child_cycles, child_beats, child_as, child_ds, child_wait;
        axi_read_stream #(.OUTSTANDING(OUTSTANDING),.BURST_BEATS(BURST_BEATS)) reader (
            .clk(clk),.resetn(resetn),
            .cmd_valid(launch && descriptor_ok && cmd_mask[p]),.cmd_ready(child_ready[p]),
            .cmd_addr(cmd_addr[p]),.cmd_bytes(cmd_bytes[p]),.busy(),
            .done(child_done[p]),.error(child_error[p]),
            .data(data),.data_valid(data_valid),.data_ready(1'b1),.data_last(),
            .cycles(child_cycles),.beats(child_beats),.address_stalls(child_as),
            .data_stalls(child_ds),.memory_wait(child_wait),
            .m_axi_araddr(m_axi_araddr[p]),
            .m_axi_arlen(m_axi_arlen[p]),
            .m_axi_arsize(m_axi_arsize[p]),
            .m_axi_arburst(m_axi_arburst[p]),
            .m_axi_arid(m_axi_arid[p]),
            .m_axi_arcache(m_axi_arcache[p]),
            .m_axi_arprot(m_axi_arprot[p]),
            .m_axi_arlock(m_axi_arlock[p]),
            .m_axi_arqos(m_axi_arqos[p]),
            .m_axi_arvalid(m_axi_arvalid[p]),
            .m_axi_arready(m_axi_arready[p]),
            .m_axi_rdata(m_axi_rdata[p]),
            .m_axi_rresp(m_axi_rresp[p]),
            .m_axi_rid(m_axi_rid[p]),
            .m_axi_rlast(m_axi_rlast[p]),
            .m_axi_rvalid(m_axi_rvalid[p]),
            .m_axi_rready(m_axi_rready[p])
        );
        always_ff @(posedge clk) begin
            if (!resetn || launch) begin
                port_cycles[p]<=0; beats[p]<=0; address_stalls[p]<=0;
                data_stalls[p]<=0; memory_wait[p]<=0; checksum[p]<=0;
            end else begin
                if (busy && pending[p] && data_valid) checksum[p]<=checksum[p]^data;
                if (busy && pending[p] && child_done[p]) begin
                    port_cycles[p]<=child_cycles; beats[p]<=child_beats;
                    address_stalls[p]<=child_as; data_stalls[p]<=child_ds;
                    memory_wait[p]<=child_wait;
                end
            end
        end
    end
    always_ff @(posedge clk) begin
        if (!resetn) begin
            pending<=0; busy<=0; done<=0; invalid_command<=0; errors<=0; cycles<=0;
        end else if (launch) begin
            pending<=descriptor_ok ? cmd_mask : '0;
            busy<=descriptor_ok; done<=!descriptor_ok;
            invalid_command<=!descriptor_ok; errors<=0; cycles<=0;
        end else if (busy) begin
            cycles<=cycles+1;
            pending<=pending & ~child_done;
            errors<=errors | (pending & child_done & child_error);
            if ((pending & ~child_done)==0) begin busy<=0; done<=1; end
        end
    end
endmodule
