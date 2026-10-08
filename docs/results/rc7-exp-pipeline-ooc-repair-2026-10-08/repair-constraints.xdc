create_clock -name softmax_clk -period 4.081632653 [get_ports clk]
set softmax_inputs [get_ports -filter {DIRECTION == IN && NAME != clk}]
set softmax_outputs [get_ports -filter {DIRECTION == OUT}]
set_input_delay -clock softmax_clk -min 0.000 $softmax_inputs
set_input_delay -clock softmax_clk -max 0.000 $softmax_inputs
set_output_delay -clock softmax_clk -min 0.000 $softmax_outputs
set_output_delay -clock softmax_clk -max 0.000 $softmax_outputs
