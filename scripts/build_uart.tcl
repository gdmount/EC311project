# UsagiVision 第 4 级：综合 uart_npu_top 并生成 bitstream（非工程模式）。
# 用法（Vivado Tcl shell 或命令行）: vivado -mode batch -source scripts/build_uart.tcl [-tclargs <模型目录名>]
# 模型目录名默认 usagi56（2 类）；10 类用 chiikawa10_56（config.tcl 里带 CLASSES=10）
# 结果: release/<模型目录名>_uart/uart_npu_top.bit
set root [file normalize [file join [file dirname [info script]] ..]]
set out [file join $root build uart_board]
set model_name [expr {$argc > 0 ? [lindex $argv 0] : "usagi56"}]
set model [file join $root model $model_name]
set release [file join $root release ${model_name}_uart]
file mkdir $out
file mkdir $release
cd $out
source [file join $model config.tcl]
set rtl_files [concat [glob [file join $root rtl npu *.sv]] \
    [list [file join $root rtl uart uart_rx.sv] [file join $root rtl uart probe_uart_tx.sv] \
          [file join $root rtl board uart_npu_top.sv]]]
foreach rom [glob [file join $model *.mem]] {file copy -force $rom .}
set_param general.maxThreads 4
set_part xc7a100tcsg324-1
read_verilog -sv $rtl_files
read_xdc [file join $root constraints uart_npu_nexys_a7.xdc]
set generics {}
foreach setting $settings {lappend generics -generic $setting}
synth_design -top uart_npu_top -part xc7a100tcsg324-1 {*}$generics
if {[get_msg_config -count -severity {CRITICAL WARNING}] > 0} {
    error "Resolve synthesis critical warnings before building the bitstream"
}
opt_design
place_design
phys_opt_design
route_design
report_timing_summary -file [file join $out timing_summary.rpt]
report_utilization -file [file join $out utilization.rpt]
set setup_path [get_timing_paths -delay_type max -max_paths 1]
set hold_path [get_timing_paths -delay_type min -max_paths 1]
if {[get_property SLACK $setup_path] < 0 || [get_property SLACK $hold_path] < 0} {
    error "Timing failed; bitstream not written"
}
write_bitstream -force [file join $out uart_npu_top.bit]
foreach name {uart_npu_top.bit timing_summary.rpt utilization.rpt} {
    file copy -force [file join $out $name] $release
}
puts "Ready: [file join $release uart_npu_top.bit]"
