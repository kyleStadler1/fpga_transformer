# 64-beat DDR burst experiment

The production projection probe with 16-beat bursts and eight outstanding
requests delivered 6.01228 GB/s over four 100 MHz ports (93.94% of the
6.4 GB/s interface ceiling). This experiment increases burst length to 64
while retaining clock, outstanding depth, port topology, addresses, checksums
and measurement methods. It tests whether larger bursts improve measured
bandwidth; no cause for the existing gap is assumed.

The wrapper forwards both burst length and outstanding parameters explicitly
through its SystemVerilog adapter. Vivado settings and reported register
configuration match. All 20 integrated wrapper commands pass with 64-beat
bursts, including 4 KiB boundaries, all masks, faults, busy rejection and drain.
Sixteen host analysis/planning/receipt tests pass. Summary CLI accepts explicit
--burst-beats 64 and rejects other reported reader configurations.

The package uses distinct application name bitnet-read-probe-b64 to preserve
the accepted 16-beat probe and chatbot packages. Physical synthesis/routing,
board measurement and comparison remain pending. No chatbot RTL was changed.

Host sources, the session runner and both identical comparison plans are staged
on Kria in `/home/ubuntu/bitnet-performance-ddr-burst64`. All eleven file
hashes match; native `make -C ps read_probe_bench` passes with warnings as
errors. Firmware remains unchanged. After physical acceptance, add the
source-verified firmware package and create the complete `sources.json`
manifest before invoking the session runner. Host staging alone does not
authorize a measurement result.

Full physical implementation passes at 100 MHz: setup +3.964 ns, hold
+0.011 ns. Source/artifact receipt verification and firmware packaging pass.
Board deployment and bandwidth measurements remain pending.

All 420 production cases / 18,900 trials pass on Kria, followed by verified
chatbot firmware restoration with unchanged boot ID. Weighted payload
bandwidth is 3.14901 GB/s on two ports and 6.29078 GB/s on four ports,
98.41% and 98.29% of their respective interface ceilings. Four-port
projection reads improve by about 4.63% versus 16-beat bursts, reducing
projection-read time from 69.449 ms to 66.374 ms per decoder pass.
These figures exclude head/KV/compute and are not chatbot tok/s measurements.
Raw session/case data, plans, summaries and comparison are archived.
