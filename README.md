# EC311 Project: Image Processing and Recognition using FPGA

Team Members: Carson Huang, David Gao, Vivian Liu, Bing Ling Wu 

## Project Demo Link:


## Overview:
ChiikawaVision is an image classifier project which runs a convolutional neural network using the Nexys A7-100T FPGA. The project has 10 classes, 9 of which are characters from Chiikawa, and 1 for "others". 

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


## Others:
Credit: the NPU core is based on the open-source [M-CNN-NPU](https://github.com/xiaomi0530/M-CNN-NPU).
