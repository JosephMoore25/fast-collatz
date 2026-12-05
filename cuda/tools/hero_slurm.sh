#!/bin/bash
#SBATCH --job-name=collatz-hero
#SBATCH --nodes=4
#SBATCH --ntasks-per-node=1
#SBATCH --gpus-per-node=8
#SBATCH --exclusive
#SBATCH --time=24:00:00
#SBATCH --signal=INT@300
#
# `hero_run.py run` on every node. The first node plans the run if RUN_DIR has no plan
# yet, builds the binary and starts the coordinator (unless one is already up); the
# others wait for it and join. The run has no end: resubmit with any node count to
# continue. RUN_DIR's journals are the checkpoint, nodes from several jobs can work on
# one run, and RUN_DIR/verified.txt (or `hero_run.py status`) says how far it is verified.
#
#   CONFIG=configs/b200.ini sbatch --nodes=4 tools/hero_slurm.sh      # from the repository
#
# The config's run.dir must be on a filesystem every node can read and write, and the
# build must have passed `hero_run.py check --config CONFIG` (run that once, on one node).
# --signal=INT@300 makes every agent drain 5 minutes before the time limit, so held units
# (1 running + 2 queued per GPU, about a minute each) finish instead of being redone.
# RUN_ARGS adds options to `run`, e.g. RUN_ARGS="--set node.threads=10".
set -euo pipefail
: "${CONFIG:?set CONFIG to the system's config file, e.g. CONFIG=configs/b200.ini}"
HERO=${HERO:-$SLURM_SUBMIT_DIR/hero_run.py}
[ -f "$HERO" ] || { echo "hero_run.py not found at $HERO: submit from the repository or set HERO" >&2; exit 1; }
CONFIG=$(cd "$SLURM_SUBMIT_DIR" && readlink -f "$CONFIG")
PY=${PYTHON:-python3}

srun --ntasks-per-node=1 --kill-on-bad-exit=0 $PY "$HERO" run --config "$CONFIG" ${RUN_ARGS:-}
$PY "$HERO" status --config "$CONFIG" || true
