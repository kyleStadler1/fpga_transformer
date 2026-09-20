# Sustainable multiport DDR measurement

The performance goal needs a practical aggregate DDR ceiling, measured with
the intended access pattern. The legacy port_bandwidth_bench uses two-bit
weights and two ports; it cannot establish the new four-port radix-3 ceiling.

`rtl/multiport_read_probe.sv` launches up to four independent AXI readers
simultaneously. Each port has its own address and length. All sinks are always
ready, eliminating transformer arithmetic from the measurement. Burst length
and outstanding request count are parameters, initially matching the production
readers (16 beats, eight outstanding). It exposes per-port beats, cycles,
address stalls, sink stalls, memory wait, AXI errors and 128-bit XOR checksums.
The shared cycle window runs through the last reader completion, including
control overhead. Calculate delivered bandwidth as sum(beats)*16*clock/cycles;
do not sum per-port bandwidths measured over different time windows.

Descriptors are restricted to reserved DDR and validated atomically before
any read. No write interface exists. Invalid/disabled lanes produce no traffic.
Errors are retained while issued traffic drains. Reset is valid only when the
fabric is reset too or quiescent. Checksums are diagnostics, not cryptographic
integrity checks or a replacement for count/error validation.

Run `.venv/bin/python -m tools.sim_read_probe`. The source-bound simulation
passes 20 commands: all 15 nonempty masks, empty-mask rejection, an out-of-range
port, misaligned length, injected AXI response errors, and recovery. Independent
per-port responders stall addresses/data; transactions cross 4 KiB boundaries.
The tests check exact checksums, beats, burst legality and drain. This is not a
physical bandwidth result and does not prove hardware timing.

Next: add AXI-Lite control and build a separate probe firmware using the same
PS HP ports/interconnect/clock as the candidate. Add a host runner to sweep
port masks, simultaneous streams, representative projection/head/KV addresses,
lengths, burst/outstanding settings and repetitions. Validate data against PS
memory, archive source/firmware/clock receipts, then calculate sustainable
aggregate throughput and compare against measured chatbot traffic. Restore
accepted chatbot firmware after measurements. No board firmware changed yet.
