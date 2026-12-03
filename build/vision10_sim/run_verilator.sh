#!/bin/sh
# 不需要 FPGA 和 Vivado。路径含空格时 make 会失败，所以编译目录放到 /tmp。
set -e
cd "$(dirname "$0")"
O="${TMPDIR:-/tmp}/vision10_vobj"
verilator --binary --timing -j 0 -Wno-fatal -Wno-lint -Wno-style -Wno-TIMESCALEMOD -Wno-BLKANDNBLK --Mdir "$O" --top-module run_npu_top_tb sources/*.sv run_npu_top_tb.sv -o vsim > verilator_build.log 2>&1
"$O/vsim" | tee verilator_result.log
[ "$1" = "--no-uart" ] && exit 0
verilator --binary --timing -j 0 -Wno-fatal -Wno-lint -Wno-style -Wno-TIMESCALEMOD -Wno-BLKANDNBLK --Mdir "$O.uart" --top-module run_uart_tb sources/*.sv run_uart_tb.sv -o vsim > verilator_uart_build.log 2>&1
"$O.uart/vsim" | tee verilator_uart_result.log
