# Product handoff — R&D paused

The delivered product is the RC2 FPGA chatbot. Run on Kria:

```bash
ssh -o ConnectTimeout=8 ubuntu@kria.local
cd ~/bitnet-v1-rc2
./chat.sh
```

SSH and sudo password: **uiuc1234**, explicitly approved for storage by the
user for this development board. The correct SSH option is `ConnectTimeout`.
Use `/reset` and `/quit`; each reply prints performance statistics.
Fresh offline install, full model readback, cold chat, warm reuse and interactive
reset/quit passed. [Final acceptance evidence](docs/results/rc2-pause-2026-09-20/README.md)
records exact source/archive hashes, tokens and timings.
Use `./chat.sh --full-validation` after suspected DDR corruption, or to force
full reload/readback. First startup after reboot also validates the model.

[RC2 checkpoint and future work](docs/rc2-pause.md) records accepted hardware,
all active experiment branches, stopping points, limitations and next steps.
[Release instructions](docs/release.md) describe the archive and installation.
[Vivado handoff](docs/vivado-handoff.md) identifies the exact completed project.

## Repository and commits

Host repository: `/home/kyle/fpga_transformer`. Product source branch:
`release-rc2`, worktree `.cache/rc2-release-worktree`. The root `performance-rc2`
branch holds the R&D journal and this handoff. Preserve the user's unstaged
PERFORMANCE_GOAL.md edit. The RC1 branch/tag and board installation are intact.

```bash
git -C ~/fpga_transformer/.cache/rc2-release-worktree status --short
git -C ~/fpga_transformer/.cache/rc2-release-worktree diff
# Stage only reviewed files, then commit locally:
git -C ~/fpga_transformer/.cache/rc2-release-worktree add <files>
git -C ~/fpga_transformer/.cache/rc2-release-worktree commit -m 'Describe change'
```

No GitHub push is part of this checkpoint; web interaction remains read-only.
Do not edit frozen Vivado inputs or delete worktrees referenced by projects.
Use a separate worktree for new R&D, and resume only when the user requests it.

## Useful scripts and skills

- `chat.sh`: FPGA initialization, resident-model validation/reuse, interactive
  or `--prompt` chat, optional `--results` JSON.
- `tools.release_bundle`: build/verify the offline archive; see release guide.
- `scripts/open_control_project.sh`: verify and open the completed deployed
  Vivado project; `--verify-only` performs the provenance check without a GUI.
- `tools.generation_profile`: measured context profiles; these are lengthy
  development tests, not necessary to use the product.
- `tools.control_build` / `tools.package_control`: source/artifact checks and
  firmware packaging; do not bypass timing gates.
- `.agents/skills/ssh-kria/SKILL.md`: repository-local SSH/network troubleshooting
  skill, including board password, direct Ethernet and multiplexed SSH how-to.
  It is the only project-local skill. Host-provided imagegen, openai-docs,
  plugin-creator, skill-creator, skill-installer and plugin-management skills
  are general tooling, not product dependencies; consult the session catalog
  for their installation paths.

No R&D workers should remain active after this checkpoint. Completed and
interrupted experiment evidence is preserved; speculative gains are not sold
as delivered performance.
