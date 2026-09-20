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
