# EC311 Project: Image Processing and Recognition using FPGA

Team Members

## Project Demo Link:


## Overview:


## How to run
1. Download the project as a ZIP file and extract all files.
2. Connect the Nexys A7-100T FPGA to your device through the PROG/UART port and turn it on.
3. To program the FPGA in Vivado:
   1. Open **Hardware Manager**.
   2. Click **Open Target → Auto Connect**.
   3. Click **Program Device**.
   4. Select the bitstream: M-CNN-NPU -> release -> chiikawa10_56_uart -> uart_npu_top.bit
4. Check make sure the board is running: LED0 should blink about every second.
5. Click 'open_ui.cmd` in the project folder. The web user interface opens in either Chrome or Edge.
6. Click **Connect board**, and choose the higher-numbered COM port. Try dropping an image!

## Code structure overview:


## Anything else relevant:
