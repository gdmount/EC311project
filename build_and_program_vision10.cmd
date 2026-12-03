@echo off
rem Vision10: build uart_npu_top with the 10-class model, then program the board over JTAG.
cd /d "%~dp0"
if not exist build mkdir build
call vivado -mode batch -nojournal -log build\vision10_build.log -source scripts\build_uart.tcl -tclargs chiikawa10_56 || (pause & exit /b 1)
call vivado -mode batch -nojournal -log build\vision10_program.log -source scripts\program_board.tcl -tclargs release\chiikawa10_56_uart\uart_npu_top.bit
pause
