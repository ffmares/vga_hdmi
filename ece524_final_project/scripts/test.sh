#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
build_dir="${BUILD_DIR:-/tmp/ece524-tests}"
mkdir -p "$build_dir"
export CCACHE_DIR="$build_dir/ccache"
export CCACHE_TEMPDIR="$build_dir/ccache-tmp"
mkdir -p "$CCACHE_DIR" "$CCACHE_TEMPDIR"
verilator --lint-only -Wall --top-module video_core rtl/video_core.v
verilator --lint-only -Wall --top-module adv7511_config rtl/adv7511_config.v
# Blackbox interfaces: check top-level connections, not primitive behavior.
verilator --lint-only -Wall -Wno-DECLFILENAME -Wno-UNDRIVEN -Wno-UNUSEDSIGNAL \
    -Wno-UNUSEDPARAM -Wno-PINCONNECTEMPTY -Wno-PROCASSINIT --top-module main \
    scripts/lint_cells.v rtl/*.v ece524_final_project.srcs/sources_1/new/main.v
for test in video i2c; do
    verilator --binary --timing --assert -j 2 -Wno-fatal --top-module "tb_$test" \
        --Mdir "$build_dir/$test" "sim/tb_$test.sv" rtl/video_core.v rtl/adv7511_config.v \
        > "$build_dir/${test}_build.log" 2>&1
    "$build_dir/$test/Vtb_$test" | tee "$build_dir/${test}.log"
done
