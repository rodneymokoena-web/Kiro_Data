#!/bin/bash
# Rebuild the Python environment and the US100 / XAUUSD candle files from the M1 exports in the repo
# (the sandbox sometimes loses .venv and data/). Usage:  bash setup_env.sh [folder with the M1 zip files, default /projects/sandbox/m1zips - downloaded from raw.githubusercontent.com/rodneymokoena-web/Kiro_Data/mt5-ea/]
set -e
cd "$(dirname "$0")"
Z="${1:-/projects/sandbox/m1zips}"
[ -x .venv/bin/python ] || { python3 -m venv .venv && .venv/bin/pip install -q pynescript pandas numpy matplotlib; }
unz() { [ -f "data/$2/$(basename "$3" .zip).csv" ] || unzip -o -q "$Z/$3" -d "data/$2"; }
mkdir -p data/goat data/pepperstone data/goat_oos data/pepperstone_oos
unz x goat US100_M1_1.zip;                         unz x goat XAUUSD_M1_1.zip
unz x pepperstone NAS100_M1_202401020100_202610302354.zip; unz x pepperstone XAUUSD_M1_202401020101_202610302354.zip
unz x goat_oos NAS100_M1_2021_2023_GFT.zip;        unz x goat_oos XAUUSD_M1_2021_2023_GFT.zip
unz x pepperstone_oos NAS100_M1_2021_2023.zip;     unz x pepperstone_oos XAUUSD_M1_2021_2023.zip
export MPLCONFIGDIR=/tmp/mpl
for s in goat pepperstone goat_oos pepperstone_oos; do
  [ -f "data/$s/US100_5m.csv" ] || .venv/bin/python fetch_goat.py --source $s > /tmp/fetch_$s.log 2>&1 &
done
wait
for s in goat pepperstone goat_oos pepperstone_oos; do echo "$s: $(ls data/$s/*_5m.csv 2>/dev/null | tr '\n' ' ') $(cat data/$s/costs.json | tr -d ' \n')"; done
