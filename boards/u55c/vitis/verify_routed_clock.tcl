# Recheck the routed physical design at the clocks recorded by Vitis and XRT.
if {[llength $argv] != 3} {
    error "Usage: verify_routed_clock.tcl implemented.dcp kernel_MHz output_directory"
}
lassign $argv checkpoint mhz output_dir
if {![string is double -strict $mhz] || $mhz < 1 || $mhz > 200} {
    error "Expected a frequency between 1 and 200 MHz"
}
file mkdir $output_dir
open_checkpoint $checkpoint
set mmcm level0_i/ulp/ulp_ucs/inst/aclk_kernel_00_hierarchy/clkwiz_aclk_kernel_00/inst/CLK_CORE_DRP_I/clk_inst/mmcme4_adv_inst
set ref_pin [get_pins $mmcm/CLKIN1]
set out_pin [get_pins $mmcm/CLKOUT0]
set clocks [get_clocks -of_objects $ref_pin]
if {[llength $clocks] != 1 || abs([get_property PERIOD $clocks] - 10.0) > 0.0001} {
    error "Expected one 100 MHz reference clock at $ref_pin"
}
set name clk_kernel_00_unbuffered_net
if {[get_property NAME [get_clocks -of_objects $out_pin]] ne $name} {
    error "Unexpected kernel clock on $out_pin"
}
set khz [expr {round($mhz * 1000)}]
if {abs($khz / 1000.0 - $mhz) > 0.00001} { error "Expected kHz resolution" }
set gcd $khz
set n 100000
while {$n} {
    set remainder [expr {$gcd % $n}]
    set gcd $n
    set n $remainder
}
create_generated_clock -name $name -source $ref_pin -multiply_by [expr {$khz / $gcd}] -divide_by [expr {100000 / $gcd}] $out_pin
set period [get_property PERIOD [get_clocks -of_objects $out_pin]]
if {abs($period - 1000.0 / $mhz) > 0.001} {
    error "Unexpected period $period for $mhz MHz"
}
puts "Checking the routed design at $period ns ($mhz MHz)"
report_route_status -file [file join $output_dir route-status.rpt]
report_timing_summary -max_paths 10 -file [file join $output_dir timing-routed.rpt]
report_bus_skew -file [file join $output_dir final-bus-skew.rpt]
