@echo off
cd /d %~dp0
call xvlog -sv sources\*.sv run_npu_top_tb.sv || exit /b 1
call xelab run_npu_top_tb -s npu_top_tb -timescale 1ns/1ps || exit /b 1
call xsim npu_top_tb -runall -log xsim_result.log || exit /b 1
call xvlog -sv sources\*.sv run_uart_tb.sv || exit /b 1
call xelab run_uart_tb -s uart_tb -timescale 1ns/1ps || exit /b 1
call xsim uart_tb -runall -log xsim_uart_result.log
