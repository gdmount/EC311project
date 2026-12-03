# 建一个和课上 Lab 一样的 Vivado 工程（能看到源代码和波形），只仿真 2 张图。
# 在 Vivado Tcl Console 运行（verify_vision10.tcl 跑完之后）:
#   source {X:/Desktop/311Lab/311_Project/M-CNN-NPU/scripts/make_lab_project_vision10.tcl}
set root [file normalize [file join [file dirname [info script]] ..]]
set vec  [file join $root build vision10_sim]
set proj [file join [file dirname $root] vivado_vision10]
catch {close_sim -force}
catch {close_project}
create_project -force vision10 $proj -part xc7a100tcsg324-1
set_property target_language Verilog [current_project]

# 设计源文件（Design Sources）
add_files -norecurse [glob [file join $root rtl npu *.sv]]
add_files -norecurse [list [file join $root rtl uart uart_rx.sv] [file join $root rtl uart probe_uart_tx.sv] \
                           [file join $root rtl board uart_npu_top.sv]]
add_files -fileset constrs_1 -norecurse [file join $root constraints uart_npu_nexys_a7.xdc]
set_property top uart_npu_top [current_fileset]
set_property generic {SHIFT0=10 SHIFT1=7 SHIFT2=8 SHIFT3=8 CLASSES=10 UART_BAUD=1000000} [current_fileset]

# 仿真源文件（Simulation Sources）：testbench + 参数包装 + 权重和参考值 .mem
add_files -fileset sim_1 -norecurse [list [file join $root tb npu_top_tb.sv] [file join $root tb uart_npu_top_tb.sv] \
                                          [file join $vec run_npu_top_tb.sv]]
add_files -fileset sim_1 -norecurse [glob [file join $vec *.mem]]
set_property top run_npu_top_tb [get_filesets sim_1]
set_property top_lib xil_defaultlib [get_filesets sim_1]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1

# 只跑第 4、5 张图（两张 usagi），波形不会太大
set run_dir [file join $proj vision10.sim sim_1 behav xsim]
file mkdir $run_dir
foreach f [glob [file join $vec *.mem]] {file copy -force $f $run_dir}
set fh [open [file join $run_dir case_range.txt] w]; puts $fh "4 5"; close $fh
set_property -name {xsim.simulate.runtime} -value {0ns} -objects [get_filesets sim_1]
set_property -name {xsim.simulate.log_all_signals} -value {true} -objects [get_filesets sim_1]

launch_simulation
set t /run_npu_top_tb/u_tb
set n $t/u_npu_top
add_wave_divider "testbench"
add_wave $t/clk $t/rst_n $t/start
add_wave -radix unsigned $t/sample_id $t/cycles
add_wave_divider "NPU 顶层"
add_wave $n/busy $n/done $n/img_rd_en
add_wave -radix unsigned $n/img_rd_addr
add_wave -radix hex $n/img_rd_data
add_wave -radix binary $n/stage_done
add_wave_divider "10 类分数（FC 输出）"
add_wave $n/score_we
add_wave -radix unsigned $n/score_index
add_wave -radix signed $n/score_value
add_wave_divider "结果"
add_wave -radix unsigned $n/class_id
add_wave -radix signed $n/max_score
run all
puts "==== 波形已生成：两张图各约 56.7 万个时钟周期；class_id 2 = usagi"
