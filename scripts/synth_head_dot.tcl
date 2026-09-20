# Compare arithmetic mapping without accepting a board image.
if {$argc!=2} {error "Usage: -tclargs DOT_SOURCE OUTPUT_DIRECTORY"}
set root [file normalize [file join [file dirname [info script]] ..]]
set dot_source [file normalize [lindex $argv 0]]
set output [file normalize [lindex $argv 1]]
file mkdir $output
set_param general.maxThreads 2
read_verilog -sv [file join $root rtl lm_head_round.sv]
read_verilog -sv $dot_source
synth_design -top lm_head_dot -part xck26-sfvc784-2LV-c -mode out_of_context
create_clock -name clk -period 10 [get_ports clk]
report_utilization -hierarchical -file [file join $output utilization.rpt]
report_timing_summary -file [file join $output timing.rpt]
set wns [get_property SLACK [get_timing_paths -max_paths 1 -setup]]
set result [open [file join $output result.json] w]
puts $result [format {{"estimated_setup_slack_ns":%.6f,"clock_period_ns":10,"scope":"Standalone synthesis estimate; not routed or full-design acceptance"}} $wns]
close $result
puts "COMPLETE: head dot synthesis, estimated setup slack $wns ns"
