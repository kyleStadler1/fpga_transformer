# Standalone resource/timing estimate; this does not accept a board image.
if {$argc!=1 || [lindex $argv 0] ni {2 3 4}} {error "Usage: -tclargs PORTS (2, 3 or 4)"}
set ports [lindex $argv 0]
set root [file normalize [file join [file dirname [info script]] ..]]
set output [file join $root build head-width-synth-$ports]
file mkdir $output
set_param general.maxThreads 2
foreach name {bitnet_board_pkg.sv bitnet_model_pkg.sv bitnet_layer_pkg.sv axi_read_stream.sv axi_write_stream.sv lm_head_round.sv lm_head_dot.sv lm_head_engine.sv lm_head_dma.sv lm_head_partition_controller.sv lm_head_parallel_dma.sv} {
    read_verilog -sv [file join $root rtl $name]
}
synth_design -top lm_head_parallel_dma -part xck26-sfvc784-2LV-c -mode out_of_context -generic PORTS=$ports
create_clock -name clk -period 10 [get_ports clk]
report_utilization -hierarchical -file [file join $output utilization.rpt]
report_timing_summary -file [file join $output timing.rpt]
set wns [get_property SLACK [get_timing_paths -max_paths 1 -setup]]
set result [open [file join $output result.json] w]
puts $result [format {{"ports":%d,"estimated_setup_slack_ns":%.6f,"clock_period_ns":10,"scope":"Out-of-context synthesis only; no place/route or full-design acceptance"}} $ports $wns]
close $result
write_checkpoint -force [file join $output head.dcp]
puts "COMPLETE: $ports-port head synthesis, estimated setup slack $wns ns"
