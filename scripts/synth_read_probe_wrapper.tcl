set root [file normalize [file join [file dirname [info script]] ..]]
set_param general.maxThreads 2
set_param synth.maxThreads 2
create_project -in_memory -part xck26-sfvc784-2LV-c
foreach name {bitnet_board_pkg.sv axi_read_stream.sv multiport_read_probe.sv read_probe_registers.sv read_probe_control.sv read_probe_flat.sv} {
    read_verilog -sv [file join $root rtl $name]
}
read_verilog [file join $root rtl read_probe_wrapper.v]
synth_design -top read_probe_wrapper -mode out_of_context -part xck26-sfvc784-2LV-c
report_utilization -file [file join $root build probe-wrapper-utilization.rpt]
puts "PASS: mixed-language probe wrapper synthesis; timing unverified"
