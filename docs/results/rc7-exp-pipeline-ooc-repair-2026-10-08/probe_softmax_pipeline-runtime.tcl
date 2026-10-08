# Bounded OOC comparison of the RC7 interleaved softmax pipeline.
# Usage: vivado -mode batch -source scripts/probe_softmax_pipeline.tcl -tclargs baseline|candidate|repair
# Each variant is synthesized and routed once. OOC feasibility only; not full-design timing.
# Compare raw outputs externally: candidate <= baseline +2000 LUT, no BRAM growth,
# and nonnegative internal register setup/hold are exploratory thresholds only.
if {$argc != 1} {error "Expected one variant: baseline, candidate or repair"}
set variant [lindex $argv 0]
if {$variant ni {baseline candidate repair}} {error "Variant must be baseline, candidate or repair"}

set root [file normalize [file join [file dirname [info script]] ..]]
set output [file join $root build softmax-pipeline-probe $variant]
if {[file exists $output]} {error "Refusing to overwrite existing output: $output"}
file mkdir $output
set source_dir [file join $output sources]
file mkdir $source_dir
cd $output

set top softmax_row_engine
set baseline_ref ""
if {$variant eq "baseline"} {
    # Immutable RC7 exp2 baseline; copy source files before reading them.
    set baseline_ref 0140fbaa00706d0bf6862fab72eeb25304460890
    set source_names {bitnet_float_pkg.sv bitnet_fp32_pkg.sv fp32_fma.sv fp32_exp_negative.sv fp32_divide.sv softmax_row_engine.sv}
} else {
    set source_names {bitnet_float_pkg.sv bitnet_fp32_pkg.sv fp32_fma_pipeline.sv fp32_exp_negative_group.sv fp32_divide.sv softmax_row_engine.sv}
}
set script_path [file join $root scripts probe_softmax_pipeline.tcl]
set script_hash [lindex [exec sha256sum $script_path] 0]
set source_map [dict create]
set source_hashes {}
foreach name $source_names {
    set target [file join $source_dir $name]
    if {$variant eq "baseline"} {
        exec git -C $root show "${baseline_ref}:rtl/${name}" > $target
        set expected_blob [exec git -C $root rev-parse "${baseline_ref}:rtl/${name}"]
        set actual_blob [exec git -C $root hash-object $target]
        if {$actual_blob ne $expected_blob} {error "Baseline source copy differs from immutable git blob: $name"}
    } else {
        set input [file join $root rtl $name]
        if {![file isfile $input]} {error "Missing candidate source $input"}
        file copy -force $input $target
    }
    dict set source_map "sources/$name" $target
}

# Apply identical provisional OOC boundary assumptions before synthesis.
set xdc_path [file join $output softmax_pipeline_constraints.xdc]
set xdc_fd [open $xdc_path w]
puts $xdc_fd {create_clock -name softmax_clk -period 4.081632653 [get_ports clk]}
puts $xdc_fd {set softmax_inputs [get_ports -filter {DIRECTION == IN && NAME != clk}]}
puts $xdc_fd {set softmax_outputs [get_ports -filter {DIRECTION == OUT}]}
puts $xdc_fd {set_input_delay -clock softmax_clk -min 0.000 $softmax_inputs}
puts $xdc_fd {set_input_delay -clock softmax_clk -max 0.000 $softmax_inputs}
puts $xdc_fd {set_output_delay -clock softmax_clk -min 0.000 $softmax_outputs}
puts $xdc_fd {set_output_delay -clock softmax_clk -max 0.000 $softmax_outputs}
close $xdc_fd
set xdc_hash [lindex [exec sha256sum $xdc_path] 0]

set_param general.maxThreads 2
set_param synth.maxThreads 2
create_project -in_memory -part xck26-sfvc784-2LV-c
set sources {}
foreach name $source_names {
    set source [dict get $source_map "sources/$name"]
    lappend sources $source
    lappend source_hashes [list "sources/$name" [lindex [exec sha256sum $source] 0]]
    read_verilog -sv $source
}
read_xdc $xdc_path

set synth_start [clock seconds]
synth_design -top $top -part xck26-sfvc784-2LV-c -mode out_of_context -flatten_hierarchy rebuilt
set synth_elapsed [expr {[clock seconds] - $synth_start}]
report_utilization -file [file join $output utilization-synth.rpt]
report_utilization -hierarchical -file [file join $output utilization-synth-hierarchical.rpt]
report_timing_summary -delay_type min_max -report_unconstrained -max_paths 50 \
    -file [file join $output timing-summary-synth.rpt]

opt_design
place_design
phys_opt_design
route_design
# Preserve routed evidence before report generation can fail.
set routed_checkpoint [file join $output softmax_pipeline_routed.dcp]
write_checkpoint -force $routed_checkpoint
set routed_checkpoint_hash [lindex [exec sha256sum $routed_checkpoint] 0]
report_utilization -file [file join $output utilization-routed.rpt]
report_utilization -hierarchical -file [file join $output utilization-routed-hierarchical.rpt]
report_timing_summary -delay_type min_max -report_unconstrained -max_paths 50 \
    -file [file join $output timing-summary-routed.rpt]
check_timing -verbose -file [file join $output timing-coverage-routed.rpt]
report_route_status -file [file join $output route-status.rpt]
report_drc -file [file join $output drc-routed.rpt]
set registers [all_registers]
if {![llength $registers]} {error "No registers found for internal timing paths"}
set internal_setup_paths [get_timing_paths -from $registers -to $registers -max_paths 1 -delay_type max]
set internal_hold_paths [get_timing_paths -from $registers -to $registers -max_paths 1 -delay_type min]
if {![llength $internal_setup_paths] || ![llength $internal_hold_paths]} {
    error "Could not query internal all-register setup and hold paths"
}
set internal_setup_slack [get_property SLACK [lindex $internal_setup_paths 0]]
set internal_hold_slack [get_property SLACK [lindex $internal_hold_paths 0]]
report_timing -from $registers -to $registers -delay_type max -max_paths 50 -nworst 1 \
    -file [file join $output internal-reg-to-reg-setup.rpt]
report_timing -from $registers -to $registers -delay_type min -max_paths 50 -nworst 1 \
    -file [file join $output internal-reg-to-reg-hold.rpt]

proc first_resource {report expression} {
    set fd [open $report r]
    set value ""
    while {[gets $fd line] >= 0} {
        if {[regexp $expression $line -> found]} {set value $found; break}
    }
    close $fd
    if {$value eq ""} {error "Missing utilization row in $report: $expression"}
    return $value
}
proc summary_metric {report pattern label} {
    set fd [open $report r]
    set found ""
    while {[gets $fd line] >= 0} {
        if {[regexp $pattern $line -> failing slack violation]} {set found [list $slack $violation $failing]; break}
    }
    close $fd
    if {$found eq ""} {error "Missing $label metrics in $report"}
    return $found
}
proc coverage_count {report pattern label} {
    set fd [open $report r]
    set found ""
    while {[gets $fd line] >= 0} {
        if {[regexp $pattern $line -> value]} {set found $value; break}
    }
    close $fd
    if {$found eq ""} {error "Missing $label coverage count in $report"}
    return $found
}
proc json_quote {value} {
    set value [string map [list \\ \\\\ \" \\\" \n \\n \r \\r \t \\t] $value]
    return "\"$value\""
}
proc relative_to_root {root path} {
    set root [file normalize $root]
    set path [file normalize $path]
    set prefix "$root/"
    if {[string first $prefix $path] != 0} {error "Path is outside output root: $path"}
    return [string range $path [string length $prefix] end]
}

set util [file join $output utilization-routed.rpt]
set lut [first_resource $util {^\|\s*CLB LUTs\*?\s*\|\s*([0-9]+)}]
set regs_used [first_resource $util {^\|\s*CLB Registers\s*\|\s*([0-9]+)}]
set bram36 [first_resource $util {^\|\s*RAMB36/FIFO\*?\s*\|\s*([0-9]+)}]
set bram18 [first_resource $util {^\|\s*RAMB18\s*\|\s*([0-9]+)}]
set dsp [first_resource $util {^\|\s*DSPs\s*\|\s*([0-9]+)}]
set bram36_equivalent [expr {double($bram36) + double($bram18) / 2.0}]
set timing_file [file join $output timing-summary-routed.rpt]
set setup [summary_metric $timing_file {^Setup\s*:\s*([0-9]+)\s+Failing Endpoints,\s+Worst Slack\s+(-?[0-9.]+)ns,\s+Total Violation\s+(-?[0-9.]+)ns} setup]
set hold [summary_metric $timing_file {^Hold\s*:\s*([0-9]+)\s+Failing Endpoints,\s+Worst Slack\s+(-?[0-9.]+)ns,\s+Total Violation\s+(-?[0-9.]+)ns} hold]
set pulse [summary_metric $timing_file {^PW\s*:\s*([0-9]+)\s+Failing Endpoints,\s+Worst Slack\s+(-?[0-9.]+)ns,\s+Total Violation\s+(-?[0-9.]+)ns} pulse_width]
set setup_slack [lindex $setup 0]
set setup_violation [lindex $setup 1]
set setup_failing [lindex $setup 2]
set hold_slack [lindex $hold 0]
set hold_violation [lindex $hold 1]
set hold_failing [lindex $hold 2]
set pulse_slack [lindex $pulse 0]
set pulse_violation [lindex $pulse 1]
set pulse_failing [lindex $pulse 2]
set coverage [file join $output timing-coverage-routed.rpt]
set no_input_delay [coverage_count $coverage {There are ([0-9]+) input ports with no input delay specified\.} no-input-delay]
set no_output_delay [coverage_count $coverage {There are ([0-9]+) ports with no output delay specified\.} no-output-delay]
set unconstrained_internal [coverage_count $coverage {checking unconstrained_internal_endpoints \(([0-9]+)\)} unconstrained-internal]
set route [file join $output route-status.rpt]
set routable_nets [coverage_count $route {# of routable nets[^0-9]*([0-9]+)} routable-nets]
set routed_nets [coverage_count $route {# of fully routed nets[^0-9]*([0-9]+)} fully-routed-nets]
set routing_errors [coverage_count $route {# of nets with routing errors[^0-9]*([0-9]+)} route-errors]

# Verify that no copied source, constraint, or script changed during implementation.
foreach name $source_names {
    set source [dict get $source_map "sources/$name"]
    set expected ""
    foreach pair $source_hashes {if {[lindex $pair 0] eq "sources/$name"} {set expected [lindex $pair 1]}}
    set actual [lindex [exec sha256sum $source] 0]
    if {$expected ne $actual} {error "Frozen RTL source changed during probe: $name"}
}
if {[lindex [exec sha256sum $xdc_path] 0] ne $xdc_hash} {error "Constraints changed during probe"}
if {[lindex [exec sha256sum $script_path] 0] ne $script_hash} {error "Probe script changed during run"}
if {[lindex [exec sha256sum $routed_checkpoint] 0] ne $routed_checkpoint_hash} {error "Routed checkpoint changed during report generation"}

set result [open [file join $output result.json] w]
puts $result "{"
puts $result "  \"variant\": [json_quote $variant],"
puts $result "  \"top\": [json_quote $top],"
if {$baseline_ref eq ""} {puts $result {  "baseline_ref": null,}} else {puts $result "  \"baseline_ref\": [json_quote $baseline_ref],"}
puts $result {  "part": "xck26-sfvc784-2LV-c",}
puts $result {  "clock_period_ns": 4.081632653,}
puts $result {  "clock_loaded_before_synthesis": true,}
puts $result {  "boundary_delay_assumption_ns": 0.0,}
puts $result {  "boundary_assumption": "All non-clock inputs and outputs use provisional 0 ns min/max delays",}
puts $result {  "threads": 2,}
puts $result {  "comparison_targets": "Compare candidate against baseline: no BRAM growth, at most +2000 LUT, nonnegative internal register setup and hold; raw results only, no automatic acceptance",}
puts $result "  \"synthesis_elapsed_seconds\": $synth_elapsed,"
puts $result "  \"utilization_routed\": {\"lut\": $lut, \"registers\": $regs_used, \"bram36\": $bram36, \"bram18\": $bram18, \"bram36_equivalent\": $bram36_equivalent, \"dsp\": $dsp},"
puts $result "  \"timing_summary\": {\"setup_wns_ns\": $setup_slack, \"setup_tns_ns\": $setup_violation, \"setup_failing_endpoints\": $setup_failing, \"hold_whs_ns\": $hold_slack, \"hold_ths_ns\": $hold_violation, \"hold_failing_endpoints\": $hold_failing, \"pulse_width_wps_ns\": $pulse_slack, \"pulse_width_tps_ns\": $pulse_violation, \"pulse_width_failing_endpoints\": $pulse_failing},"
puts $result "  \"internal_register_path_slack_ns\": {\"setup\": $internal_setup_slack, \"hold\": $internal_hold_slack},"
puts $result "  \"timing_coverage\": {\"input_ports_without_delay\": $no_input_delay, \"output_ports_without_delay\": $no_output_delay, \"unconstrained_internal_endpoints\": $unconstrained_internal},"
puts $result "  \"route_status\": {\"routable_nets\": $routable_nets, \"fully_routed_nets\": $routed_nets, \"routing_errors\": $routing_errors},"
puts $result {  "reports": ["utilization-synth.rpt", "utilization-synth-hierarchical.rpt", "timing-summary-synth.rpt", "utilization-routed.rpt", "utilization-routed-hierarchical.rpt", "timing-summary-routed.rpt", "timing-coverage-routed.rpt", "internal-reg-to-reg-setup.rpt", "internal-reg-to-reg-hold.rpt", "route-status.rpt", "drc-routed.rpt"],}
puts $result {  "routed_checkpoint": "softmax_pipeline_routed.dcp",}
puts $result "  \"routed_checkpoint_sha256\": [json_quote $routed_checkpoint_hash],"
puts $result "  \"script_sha256\": [json_quote $script_hash],"
puts $result "  \"constraints_sha256\": [json_quote $xdc_hash],"
puts $result "  \"source_sha256\": {"
set index 0
set count [llength $source_hashes]
foreach pair $source_hashes {
    incr index
    set comma [expr {$index < $count ? "," : ""}]
    puts $result "    [json_quote [lindex $pair 0]]: [json_quote [lindex $pair 1]]$comma"
}
puts $result "  },"
puts $result {  "claim_limit": "Out-of-context timing/resource comparison only; not full-design timing closure or board acceptance"}
puts $result "}"
close $result
puts "SOFTMAX_PIPELINE variant=$variant top=$top lut=$lut registers=$regs_used bram36eq=$bram36_equivalent setup=$setup_slack hold=$hold_slack pulse=$pulse_slack routed=$routed_nets/$routable_nets"
