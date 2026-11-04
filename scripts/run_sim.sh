#!/usr/bin/env bash
set -euo pipefail

TEST="${1:-loop}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(dirname "$SCRIPT_DIR")"
HEX_PATH="$ROOT_DIR/tests/program_${TEST}.hex"

if [ ! -f "$HEX_PATH" ]; then
    echo "[ERROR] Test program not found: $HEX_PATH"
    echo "Available tests: basic, hazards, load_use, loop, corner_cases"
    exit 1
fi

SIM_OUT="$ROOT_DIR/sim.vvp"
VCD_OUT="$ROOT_DIR/waveform.vcd"

PKG="$ROOT_DIR/rtl/rv32i_pkg.sv"
RTL=$(find "$ROOT_DIR/rtl" -name "*.sv" ! -name "rv32i_pkg.sv")
TB=$(find "$ROOT_DIR/tb" -name "*.sv")

echo "================================================================"
echo "  TITAN-RV32I: Compiling & Simulating Test: [$TEST]"
echo "================================================================"

iverilog -g2012 -Wall -o "$SIM_OUT" "$PKG" $RTL $TB
vvp "$SIM_OUT" "+HEX_FILE=$HEX_PATH" "+VCD_FILE=$VCD_OUT" "+TEST=$TEST"

echo "[SUCCESS] Simulation finished. Waveform written to: $VCD_OUT"
