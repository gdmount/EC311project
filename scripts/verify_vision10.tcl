# Vision10 上板前验证（在 Vivado 2024.1 的 Tcl Console 里运行，不需要开发板）:
#   source {<本文件夹>/M-CNN-NPU/scripts/verify_vision10.tcl}
# 依次做:
#   1. XSim 行为仿真 npu_top_tb（25 张图，逐层比对整数孪生）
#   2. XSim 板级仿真 uart_npu_top_tb（模拟电脑串口发图 + 异常帧）
#   3. 综合 + 布局布线 + 时序/资源/DRC + bitstream（chiikawa10_56，CLASSES=10）
# 结果汇总写到 build/verify_vision10_summary.txt，并在控制台打印。
set root [file normalize [file join [file dirname [info script]] ..]]
set summary [file join $root build verify_vision10_summary.txt]
set results {}
proc note {msg} {
    global results summary
    lappend results $msg
    puts "==== $msg"
    set f [open $summary w]; puts $f [join $results \n]; close $f
}
proc grep_file {path pattern} {
    if {![file exists $path]} {return ""}
    set f [open $path r]; set t [read $f]; close $f
    set hits {}
    foreach line [split $t \n] {if {[regexp $pattern $line]} {lappend hits [string trim $line]}}
    return [join $hits \n]
}
proc xsim_run {dir wrapper snap logname} {
    set here [pwd]
    cd $dir
    set ok 1
    if {[catch {
        exec {*}[auto_execok xvlog] -sv {*}[lsort [glob sources/*.sv]] $wrapper >& ${snap}_xvlog.log
        exec {*}[auto_execok xelab] [file rootname $wrapper] -s $snap -timescale 1ns/1ps >& ${snap}_xelab.log
        exec {*}[auto_execok xsim] $snap -runall -log $logname >& ${snap}_xsim_console.log
    } err]} {set ok 0; puts "xsim 出错: $err"}
    cd $here
    return $ok
}
note "Vision10 verify start [clock format [clock seconds]]  root=$root"

# ---- 1/2 XSim ----
set sim [file join $root build vision10_sim]
set t0 [clock seconds]
xsim_run $sim run_npu_top_tb.sv npu_top_tb xsim_result.log
set pass [grep_file [file join $sim xsim_result.log] {PASS [0-9]+ RGB56|Fatal|Error}]
note "1 npu_top_tb ([expr {[clock seconds]-$t0}] s): [expr {$pass eq "" ? "没有结果，见 build/vision10_sim/*_x*.log" : $pass}]"
set t0 [clock seconds]
xsim_run $sim run_uart_tb.sv uart_tb xsim_uart_result.log
set pass [grep_file [file join $sim xsim_uart_result.log] {PASS UART board|PASS garbage|Fatal|Error}]
note "2 uart_npu_top_tb ([expr {[clock seconds]-$t0}] s): [expr {$pass eq "" ? "没有结果，见 build/vision10_sim/uart_tb_*.log" : $pass}]"

# ---- 3 综合 + 实现 ----
set t0 [clock seconds]
set argv [list chiikawa10_56]; set argc 1
if {[catch {source [file join $root scripts build_uart.tcl]} err]} {
    note "3 build 失败: $err"
} else {
    note "3 build 成功 ([expr {[clock seconds]-$t0}] s): release/chiikawa10_56_uart/uart_npu_top.bit"
}
set out [file join $root build uart_board]
catch {
    note "  setup WNS/hold WHS: [get_property SLACK [get_timing_paths -delay_type max]] / [get_property SLACK [get_timing_paths -delay_type min]] ns"
    report_utilization -file [file join $out utilization.rpt]
    report_drc -file [file join $out drc.rpt]
    report_methodology -file [file join $out methodology.rpt]
    report_power -file [file join $out power.rpt]
    note "  utilization:\n[grep_file [file join $out utilization.rpt] {^\| (Slice LUTs|Slice Registers|Block RAM Tile|DSPs) }]"
    note "  DRC/methodology: [grep_file [file join $out drc.rpt] {Violations found}]  |  [grep_file [file join $out methodology.rpt] {Violations found}]"
    note "  power: [grep_file [file join $out power.rpt] {Total On-Chip Power}]"
}
note "Vision10 verify end [clock format [clock seconds]]"
cd $root
