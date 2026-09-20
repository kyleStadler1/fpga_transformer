# Isolated weighted-V timing comparison. Use identical arguments for the
# baseline and candidate source roots; this does not establish full-chip timing.
if {$argc!=3} {error "Usage: -tclargs SOURCE_ROOT OUTPUT_DIR CLOCK_MHZ"}
set design_root [file normalize [lindex $argv 0]]
set output [file normalize [lindex $argv 1]]
set mhz [lindex $argv 2]
if {![string is double -strict $mhz] || $mhz<=0} {error "Invalid clock frequency"}
file mkdir $output
cd $output
set_param general.maxThreads 2
set_param synth.maxThreads 2
create_project -in_memory -part xck26-sfvc784-2LV-c
foreach name {bitnet_float_pkg.sv bitnet_fp32_pkg.sv attention_weighted_v.sv} {
    read_verilog -sv [file join $design_root rtl $name]
}
synth_design -top attention_weighted_v -part xck26-sfvc784-2LV-c -mode out_of_context
create_clock -name clk -period [expr {1000.0/$mhz}] [get_ports clk]
set_property HD.CLK_SRC BUFGCE_X0Y0 [get_ports clk]
# Registered datapath timing only; no external board interface timing claim.
set_false_path -from [get_ports -filter {DIRECTION == IN && NAME != clk}]
set_false_path -to [all_outputs]
report_utilization -hierarchical -file utilization_synth.rpt
opt_design
place_design
phys_opt_design
route_design
report_utilization -hierarchical -file utilization_route.rpt
report_timing_summary -file timing_route.rpt
write_checkpoint -force weighted-v.dcp
set setup [get_timing_paths -max_paths 1 -setup]
set hold [get_timing_paths -max_paths 1 -hold]
if {[llength $setup]!=1 || [llength $hold]!=1} {error "Missing internal timing paths"}
set wns [get_property SLACK $setup]
set whs [get_property SLACK $hold]
set record [open result.json w]
puts $record [format {{"clock_mhz":%s,"setup_slack_ns":%s,"hold_slack_ns":%s,"passed":%s,"scope":"Isolated weighted-V internal registered paths; not full accelerator or board acceptance"}} $mhz $wns $whs [expr {$wns>=0 && $whs>=0 ? "true" : "false"}]]
close $record
if {$wns<0 || $whs<0} {error "Weighted-V timing failed: WNS=$wns WHS=$whs"}
puts "PASS: isolated weighted-V at $mhz MHz WNS=$wns WHS=$whs"
