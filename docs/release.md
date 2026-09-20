# RC2 offline release

RC2 is a self-contained archive for the configured KV260 Ubuntu 22.04 /
Python 3.10 board. It includes source, verified 100 MHz firmware, ABI2 model,
tokenizer, pinned ARM64 wheels and per-file SHA256 checksums. RC1 is preserved.

On Kria, the accepted installation is `~/bitnet-v1-rc2`:

```bash
cd ~/bitnet-v1-rc2
./chat.sh
./chat.sh --prompt 'Hello!' --max-new-tokens 16 --results build/demo.json
```

The first command opens interactive chat. `/reset` clears history; `/quit`
exits. Responses print tokens, first-token latency, decode tok/s, total time
and context usage. Cold initialization takes several minutes and is excluded
from response timing. `--full-validation` forces full model reload/readback;
normal subsequent launches reuse the verified model on the same boot.

The archive is `build/releases/bitnet-kv260-v1-rc2.tar` in the host release
worktree and `~/bitnet-kv260-v1-rc2.tar` on Kria. Acceptance evidence, archive
hash and exact source commit are in `docs/results/rc2-pause-2026-09-20/`.
A fresh installation can be extracted into a new directory, then started with
`./chat.sh`; no other experiment directory or internet access is required.
The board's reserved-DDR/UIO configuration remains a platform prerequisite.

For future reproduction from the clean committed release worktree:

```bash
.venv/bin/python -m tools.release_bundle build \
  --firmware-build /home/kyle/fpga_transformer/.cache/performance-grouped-three-worktree \
  --output build/releases/bitnet-kv260-v1-rc2.tar
.venv/bin/python -m tools.release_bundle verify \
  --output build/releases/bitnet-kv260-v1-rc2.tar
```

The builder refuses to overwrite an existing archive and checks hardware
source equality, completed timing receipt, firmware/model/tokenizer/wheel
checksums and every archived file. Build assets use the ABI2 production image
from `build/model-radix3-production`, not the older ABI1 model directory.

This is a working release checkpoint, not completion of every performance or
4096-token qualification goal. See README.md and docs/rc2-pause.md for measured
performance, exact limits and future work. R&D is paused by user request.

## Final acceptance

Fresh offline installation and both cold and warm launch checks passed on Kria.
Full validation checked all 542 tensors and read back the entire model in DDR.
Interactive `/reset` and `/quit` passed; repeated replies matched exactly.
The `Hello!` example produced 10 tokens at 2.896 decode tok/s with a 1.603 s
first token. Full model initialization took 399.745 s; the warm identity probe
took 1.383 s, excluding other launcher steps.

Frozen archive source: `1fb86fd29e9011aa86de8a2134b6b963796d9ab5`.
Archive size: 1,171,169,280 bytes; SHA256:
`aa064d343c9117b9aab01525a3e83b80da12ed04d0ec4aafa4ffce0161976dc6`.
Final evidence and documentation are supplemental commits after archive creation;
the accepted runtime/hardware did not change. See
[acceptance records](results/rc2-pause-2026-09-20/README.md).
