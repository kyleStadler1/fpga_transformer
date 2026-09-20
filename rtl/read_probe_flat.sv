// Separate read-only DDR probe with the same four flattened AXI interfaces.
`timescale 1ns / 1ps
module read_probe_flat # (parameter integer CLOCK_HZ=100000000, OUTSTANDING=8, BURST_BEATS=64) (
    input wire clk,
    input wire resetn,
    input wire [15:0] s_axi_awaddr,
    input wire [2:0] s_axi_awprot,
    input wire s_axi_awvalid,
    output wire s_axi_awready,
    input wire [31:0] s_axi_wdata,
    input wire [3:0] s_axi_wstrb,
    input wire s_axi_wvalid,
    output wire s_axi_wready,
    output wire [1:0] s_axi_bresp,
    output wire s_axi_bvalid,
    input wire s_axi_bready,
    input wire [15:0] s_axi_araddr,
    input wire [2:0] s_axi_arprot,
    input wire s_axi_arvalid,
    output wire s_axi_arready,
    output wire [31:0] s_axi_rdata,
    output wire [1:0] s_axi_rresp,
    output wire s_axi_rvalid,
    input wire s_axi_rready,
    output wire irq,
    output wire [39:0] m_axi_araddr,
    output wire [7:0] m_axi_arlen,
    output wire [2:0] m_axi_arsize,
    output wire [1:0] m_axi_arburst,
    output wire [5:0] m_axi_arid,
    output wire [3:0] m_axi_arcache,
    output wire [2:0] m_axi_arprot,
    output wire m_axi_arlock,
    output wire [3:0] m_axi_arqos,
    output wire m_axi_arvalid,
    input wire m_axi_arready,
    input wire [127:0] m_axi_rdata,
    input wire [1:0] m_axi_rresp,
    input wire [5:0] m_axi_rid,
    input wire m_axi_rlast,
    input wire m_axi_rvalid,
    output wire m_axi_rready,
    output wire [39:0] m_axi_awaddr,
    output wire [7:0] m_axi_awlen,
    output wire [2:0] m_axi_awsize,
    output wire [1:0] m_axi_awburst,
    output wire [5:0] m_axi_awid,
    output wire [3:0] m_axi_awcache,
    output wire [2:0] m_axi_awprot,
    output wire m_axi_awlock,
    output wire [3:0] m_axi_awqos,
    output wire m_axi_awvalid,
    input wire m_axi_awready,
    output wire [127:0] m_axi_wdata,
    output wire [15:0] m_axi_wstrb,
    output wire m_axi_wlast,
    output wire m_axi_wvalid,
    input wire m_axi_wready,
    input wire [1:0] m_axi_bresp,
    input wire [5:0] m_axi_bid,
    input wire m_axi_bvalid,
    output wire m_axi_bready,
    output wire [39:0] mvm_axi_araddr,
    output wire [7:0] mvm_axi_arlen,
    output wire [2:0] mvm_axi_arsize,
    output wire [1:0] mvm_axi_arburst,
    output wire [5:0] mvm_axi_arid,
    output wire [3:0] mvm_axi_arcache,
    output wire [2:0] mvm_axi_arprot,
    output wire mvm_axi_arlock,
    output wire [3:0] mvm_axi_arqos,
    output wire mvm_axi_arvalid,
    input wire mvm_axi_arready,
    input wire [127:0] mvm_axi_rdata,
    input wire [1:0] mvm_axi_rresp,
    input wire [5:0] mvm_axi_rid,
    input wire mvm_axi_rlast,
    input wire mvm_axi_rvalid,
    output wire mvm_axi_rready,
    output wire [39:0] mvm_axi_awaddr,
    output wire [7:0] mvm_axi_awlen,
    output wire [2:0] mvm_axi_awsize,
    output wire [1:0] mvm_axi_awburst,
    output wire [5:0] mvm_axi_awid,
    output wire [3:0] mvm_axi_awcache,
    output wire [2:0] mvm_axi_awprot,
    output wire mvm_axi_awlock,
    output wire [3:0] mvm_axi_awqos,
    output wire mvm_axi_awvalid,
    input wire mvm_axi_awready,
    output wire [127:0] mvm_axi_wdata,
    output wire [15:0] mvm_axi_wstrb,
    output wire mvm_axi_wlast,
    output wire mvm_axi_wvalid,
    input wire mvm_axi_wready,
    input wire [1:0] mvm_axi_bresp,
    input wire [5:0] mvm_axi_bid,
    input wire mvm_axi_bvalid,
    output wire mvm_axi_bready,
    output wire [39:0] vec_axi_araddr,
    output wire [7:0] vec_axi_arlen,
    output wire [2:0] vec_axi_arsize,
    output wire [1:0] vec_axi_arburst,
    output wire [5:0] vec_axi_arid,
    output wire [3:0] vec_axi_arcache,
    output wire [2:0] vec_axi_arprot,
    output wire vec_axi_arlock,
    output wire [3:0] vec_axi_arqos,
    output wire vec_axi_arvalid,
    input wire vec_axi_arready,
    input wire [127:0] vec_axi_rdata,
    input wire [1:0] vec_axi_rresp,
    input wire [5:0] vec_axi_rid,
    input wire vec_axi_rlast,
    input wire vec_axi_rvalid,
    output wire vec_axi_rready,
    output wire [39:0] vec_axi_awaddr,
    output wire [7:0] vec_axi_awlen,
    output wire [2:0] vec_axi_awsize,
    output wire [1:0] vec_axi_awburst,
    output wire [5:0] vec_axi_awid,
    output wire [3:0] vec_axi_awcache,
    output wire [2:0] vec_axi_awprot,
    output wire vec_axi_awlock,
    output wire [3:0] vec_axi_awqos,
    output wire vec_axi_awvalid,
    input wire vec_axi_awready,
    output wire [127:0] vec_axi_wdata,
    output wire [15:0] vec_axi_wstrb,
    output wire vec_axi_wlast,
    output wire vec_axi_wvalid,
    input wire vec_axi_wready,
    input wire [1:0] vec_axi_bresp,
    input wire [5:0] vec_axi_bid,
    input wire vec_axi_bvalid,
    output wire vec_axi_bready,
    output wire [39:0] attn_axi_araddr,
    output wire [7:0] attn_axi_arlen,
    output wire [2:0] attn_axi_arsize,
    output wire [1:0] attn_axi_arburst,
    output wire [5:0] attn_axi_arid,
    output wire [3:0] attn_axi_arcache,
    output wire [2:0] attn_axi_arprot,
    output wire attn_axi_arlock,
    output wire [3:0] attn_axi_arqos,
    output wire attn_axi_arvalid,
    input wire attn_axi_arready,
    input wire [127:0] attn_axi_rdata,
    input wire [1:0] attn_axi_rresp,
    input wire [5:0] attn_axi_rid,
    input wire attn_axi_rlast,
    input wire attn_axi_rvalid,
    output wire attn_axi_rready,
    output wire [39:0] attn_axi_awaddr,
    output wire [7:0] attn_axi_awlen,
    output wire [2:0] attn_axi_awsize,
    output wire [1:0] attn_axi_awburst,
    output wire [5:0] attn_axi_awid,
    output wire [3:0] attn_axi_awcache,
    output wire [2:0] attn_axi_awprot,
    output wire attn_axi_awlock,
    output wire [3:0] attn_axi_awqos,
    output wire attn_axi_awvalid,
    input wire attn_axi_awready,
    output wire [127:0] attn_axi_wdata,
    output wire [15:0] attn_axi_wstrb,
    output wire attn_axi_wlast,
    output wire attn_axi_wvalid,
    input wire attn_axi_wready,
    input wire [1:0] attn_axi_bresp,
    input wire [5:0] attn_axi_bid,
    input wire attn_axi_bvalid,
    output wire attn_axi_bready
);
    wire [39:0] probe_araddr [0:3];
    wire [7:0] probe_arlen [0:3];
    wire [2:0] probe_arsize [0:3];
    wire [1:0] probe_arburst [0:3];
    wire [5:0] probe_arid [0:3];
    wire [3:0] probe_arcache [0:3];
    wire [2:0] probe_arprot [0:3];
    wire probe_arlock [0:3];
    wire [3:0] probe_arqos [0:3];
    wire probe_arvalid [0:3];
    wire probe_arready [0:3];
    wire [127:0] probe_rdata [0:3];
    wire [1:0] probe_rresp [0:3];
    wire [5:0] probe_rid [0:3];
    wire probe_rlast [0:3], probe_rvalid [0:3];
    wire probe_rready [0:3];

assign m_axi_araddr=probe_araddr[0];
assign m_axi_arlen=probe_arlen[0];
assign m_axi_arsize=probe_arsize[0];
assign m_axi_arburst=probe_arburst[0];
assign m_axi_arid=probe_arid[0];
assign m_axi_arcache=probe_arcache[0];
assign m_axi_arprot=probe_arprot[0];
assign m_axi_arlock=probe_arlock[0];
assign m_axi_arqos=probe_arqos[0];
assign m_axi_arvalid=probe_arvalid[0];
assign probe_arready[0]=m_axi_arready;
assign probe_rdata[0]=m_axi_rdata;
assign probe_rresp[0]=m_axi_rresp;
assign probe_rid[0]=m_axi_rid;
assign probe_rlast[0]=m_axi_rlast;
assign probe_rvalid[0]=m_axi_rvalid;
assign m_axi_rready=probe_rready[0];
assign m_axi_awaddr=0;
assign m_axi_awlen=0;
assign m_axi_awsize=0;
assign m_axi_awburst=0;
assign m_axi_awid=0;
assign m_axi_awcache=0;
assign m_axi_awprot=0;
assign m_axi_awlock=0;
assign m_axi_awqos=0;
assign m_axi_awvalid=0;
assign m_axi_wdata=0;
assign m_axi_wstrb=0;
assign m_axi_wlast=0;
assign m_axi_wvalid=0;
assign m_axi_bready=1'b1;
assign mvm_axi_araddr=probe_araddr[1];
assign mvm_axi_arlen=probe_arlen[1];
assign mvm_axi_arsize=probe_arsize[1];
assign mvm_axi_arburst=probe_arburst[1];
assign mvm_axi_arid=probe_arid[1];
assign mvm_axi_arcache=probe_arcache[1];
assign mvm_axi_arprot=probe_arprot[1];
assign mvm_axi_arlock=probe_arlock[1];
assign mvm_axi_arqos=probe_arqos[1];
assign mvm_axi_arvalid=probe_arvalid[1];
assign probe_arready[1]=mvm_axi_arready;
assign probe_rdata[1]=mvm_axi_rdata;
assign probe_rresp[1]=mvm_axi_rresp;
assign probe_rid[1]=mvm_axi_rid;
assign probe_rlast[1]=mvm_axi_rlast;
assign probe_rvalid[1]=mvm_axi_rvalid;
assign mvm_axi_rready=probe_rready[1];
assign mvm_axi_awaddr=0;
assign mvm_axi_awlen=0;
assign mvm_axi_awsize=0;
assign mvm_axi_awburst=0;
assign mvm_axi_awid=0;
assign mvm_axi_awcache=0;
assign mvm_axi_awprot=0;
assign mvm_axi_awlock=0;
assign mvm_axi_awqos=0;
assign mvm_axi_awvalid=0;
assign mvm_axi_wdata=0;
assign mvm_axi_wstrb=0;
assign mvm_axi_wlast=0;
assign mvm_axi_wvalid=0;
assign mvm_axi_bready=1'b1;
assign vec_axi_araddr=probe_araddr[2];
assign vec_axi_arlen=probe_arlen[2];
assign vec_axi_arsize=probe_arsize[2];
assign vec_axi_arburst=probe_arburst[2];
assign vec_axi_arid=probe_arid[2];
assign vec_axi_arcache=probe_arcache[2];
assign vec_axi_arprot=probe_arprot[2];
assign vec_axi_arlock=probe_arlock[2];
assign vec_axi_arqos=probe_arqos[2];
assign vec_axi_arvalid=probe_arvalid[2];
assign probe_arready[2]=vec_axi_arready;
assign probe_rdata[2]=vec_axi_rdata;
assign probe_rresp[2]=vec_axi_rresp;
assign probe_rid[2]=vec_axi_rid;
assign probe_rlast[2]=vec_axi_rlast;
assign probe_rvalid[2]=vec_axi_rvalid;
assign vec_axi_rready=probe_rready[2];
assign vec_axi_awaddr=0;
assign vec_axi_awlen=0;
assign vec_axi_awsize=0;
assign vec_axi_awburst=0;
assign vec_axi_awid=0;
assign vec_axi_awcache=0;
assign vec_axi_awprot=0;
assign vec_axi_awlock=0;
assign vec_axi_awqos=0;
assign vec_axi_awvalid=0;
assign vec_axi_wdata=0;
assign vec_axi_wstrb=0;
assign vec_axi_wlast=0;
assign vec_axi_wvalid=0;
assign vec_axi_bready=1'b1;
assign attn_axi_araddr=probe_araddr[3];
assign attn_axi_arlen=probe_arlen[3];
assign attn_axi_arsize=probe_arsize[3];
assign attn_axi_arburst=probe_arburst[3];
assign attn_axi_arid=probe_arid[3];
assign attn_axi_arcache=probe_arcache[3];
assign attn_axi_arprot=probe_arprot[3];
assign attn_axi_arlock=probe_arlock[3];
assign attn_axi_arqos=probe_arqos[3];
assign attn_axi_arvalid=probe_arvalid[3];
assign probe_arready[3]=attn_axi_arready;
assign probe_rdata[3]=attn_axi_rdata;
assign probe_rresp[3]=attn_axi_rresp;
assign probe_rid[3]=attn_axi_rid;
assign probe_rlast[3]=attn_axi_rlast;
assign probe_rvalid[3]=attn_axi_rvalid;
assign attn_axi_rready=probe_rready[3];
assign attn_axi_awaddr=0;
assign attn_axi_awlen=0;
assign attn_axi_awsize=0;
assign attn_axi_awburst=0;
assign attn_axi_awid=0;
assign attn_axi_awcache=0;
assign attn_axi_awprot=0;
assign attn_axi_awlock=0;
assign attn_axi_awqos=0;
assign attn_axi_awvalid=0;
assign attn_axi_wdata=0;
assign attn_axi_wstrb=0;
assign attn_axi_wlast=0;
assign attn_axi_wvalid=0;
assign attn_axi_bready=1'b1;
assign irq=1'b0;
read_probe_control #(.CLOCK_HZ(CLOCK_HZ),.OUTSTANDING(OUTSTANDING),.BURST_BEATS(BURST_BEATS)) u_core(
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
    .m_axi_araddr(probe_araddr),
    .m_axi_arlen(probe_arlen),
    .m_axi_arsize(probe_arsize),
    .m_axi_arburst(probe_arburst),
    .m_axi_arid(probe_arid),
    .m_axi_arcache(probe_arcache),
    .m_axi_arprot(probe_arprot),
    .m_axi_arlock(probe_arlock),
    .m_axi_arqos(probe_arqos),
    .m_axi_arvalid(probe_arvalid),
    .m_axi_arready(probe_arready),
    .m_axi_rdata(probe_rdata),
    .m_axi_rresp(probe_rresp),
    .m_axi_rid(probe_rid),
    .m_axi_rlast(probe_rlast),
    .m_axi_rvalid(probe_rvalid),
    .m_axi_rready(probe_rready)
);
endmodule
