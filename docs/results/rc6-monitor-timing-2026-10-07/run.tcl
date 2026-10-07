set_param general.maxThreads 2
read_verilog -sv rtl/axi_bandwidth_monitor.sv
synth_design -top axi_bandwidth_monitor -part xck26-sfvc784-2LV-c -mode out_of_context
create_clock -name clk -period 5 [get_ports clk]
report_utilization -file build/monitor_probe/utilization.rpt
report_timing -max_paths 5 -file build/monitor_probe/timing.rpt
