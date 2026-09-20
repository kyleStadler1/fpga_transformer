# RC2 final product acceptance — 2026-09-20

Passed on the physical Kria from a fresh, self-contained offline extraction
at `/home/ubuntu/bitnet-v1-rc2`. Both launcher invocations exited 0.

- All 1,216 archive files verified on host and board; archive SHA256 agrees.
- Offline installation of the 15 pinned dependency wheels succeeded.
- FPGA programming, reserved memory, 1,024 MMIO checks and IRQ check passed.
- Full model/header and 542 tensor checksums passed; all 1,076,318,208 model
  bytes loaded and independently compared in DDR.
- Cold launch generated a complete reply and performance statistics.
- Warm interactive launch reused resident weights; `/reset`, a repeated prompt,
  and `/quit` passed. All three replies and token sequences agree exactly.

Example: `Hello!` → `Hello! How can I assist you today?` (10 output tokens,
1.603 s first token, 2.896 decode tok/s, 4.711 s generation, context 18/4096).
Full model initialization took 399.745 s; the subsequent resident identity probe
took 1.383 s. These initialization figures exclude other launcher work and are
not end-to-end launch times. Warm reuse does not rescan model body integrity.

Raw logs, generated token IDs, model receipts and the machine-readable acceptance
summary are included here. This check used a fresh installation on the existing
boot, not a new reboot; full 4096-token/recovery qualification remains future work.
Earlier accuracy/performance evidence is in `../grouped-three-2026-09-20/`.

The frozen archive was built from `1fb86fd29e9011aa86de8a2134b6b963796d9ab5`;
these acceptance records and final documentation were committed afterward and
are supplemental. No runtime or hardware changes were required for acceptance.
R&D workers are stopped. The performance goal is not claimed complete.
