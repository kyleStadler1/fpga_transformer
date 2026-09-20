`timescale 1ns / 1ps
// Complete AXI-Lite to four independent DDR read streams. Distinct DRP1 ABI.
module read_probe_control #(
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
    output logic [39:0] m_axi_araddr [0:3],
    output logic [7:0] m_axi_arlen [0:3],
    output logic [2:0] m_axi_arsize [0:3],
    output logic [1:0] m_axi_arburst [0:3],
    output logic [5:0] m_axi_arid [0:3],
    output logic [3:0] m_axi_arcache [0:3],
    output logic [2:0] m_axi_arprot [0:3],
    output logic m_axi_arlock [0:3],
    output logic [3:0] m_axi_arqos [0:3],
    output logic m_axi_arvalid [0:3],
    input logic m_axi_arready [0:3],
    input logic [127:0] m_axi_rdata [0:3],
    input logic [1:0] m_axi_rresp [0:3],
    input logic [5:0] m_axi_rid [0:3],
    input logic m_axi_rlast [0:3], m_axi_rvalid [0:3],
    output logic m_axi_rready [0:3]
);
    logic cmd_valid;
    logic cmd_ready;
    logic [3:0] cmd_mask;
    logic [39:0] cmd_addr [0:3];
    logic [31:0] cmd_bytes [0:3];
    logic busy, done, invalid_command;
    logic [3:0] errors;
    logic [31:0] cycles;
    logic [31:0] port_cycles [0:3];
    logic [31:0] beats [0:3];
    logic [31:0] address_stalls [0:3];
    logic [31:0] data_stalls [0:3];
    logic [31:0] memory_wait [0:3];
    logic [127:0] checksum [0:3];

    read_probe_registers #(.OUTSTANDING(OUTSTANDING),.BURST_BEATS(BURST_BEATS),.CLOCK_HZ(CLOCK_HZ)) registers(.*);
    multiport_read_probe #(.PORTS(4),.OUTSTANDING(OUTSTANDING),.BURST_BEATS(BURST_BEATS)) probe(.*);
endmodule
