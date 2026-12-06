#!/usr/bin/env bash
# Re-runs every model-checking query and differential test; raw logs go to logs/, one JSON line
# per property to results/, and make_report.py writes results/full_table.md.
# Needs: python with z3-solver (python -m pip install --user z3-solver), g++ (any; 32-bit is fine).
# Wall time on 8 cores: about 25-30 min (the scripts run 4 at a time; mc_checker merge_oee l<=11 and the K=15 affine lemma dominate).
set -u
cd "$(dirname "$0")"
export PYTHONIOENCODING=utf-8
export MC_TIMEOUT_MS=${MC_TIMEOUT_MS:-600000}
mkdir -p logs results build
python -c "import z3; print('z3', z3.get_version_string())" | tee logs/versions.txt
g++ --version | head -1 | tee -a logs/versions.txt
g++ -O2 -std=c++11 -Wall -o build/diff_solver.exe diff_solver.cpp || exit 1

python mc_bounds.py > logs/mc_bounds.log 2>&1
python mc_pair.py > logs/mc_pair.log 2>&1 &
python mc_jump.py > logs/mc_jump.log 2>&1 &
python mc_misc.py > logs/mc_misc.log 2>&1 &
python mc_checker.py > logs/mc_checker.log 2>&1 &
wait
python mc_lemmas.py > logs/mc_lemmas.log 2>&1 &
python diff_solver.py 1.0 > logs/diff_solver.log 2>&1 &
python diff_checker.py 1.0 > logs/diff_checker.log 2>&1 &
wait
python make_report.py
grep -h "differs from expectation" logs/mc_*.log || echo "every query matched its expected result"
tail -n 3 logs/diff_solver.log logs/diff_checker.log
