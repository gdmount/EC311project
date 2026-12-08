# EC311 Project: Image Processing and Recognition using FPGA

Team Members: Carson Huang, David Gao, Vivian Liu, Bing Ling Wu 

## Project Demo Link:


## Overview:
ChiikawaVision is an image classifier project which runs a convolutional neural network (CNN) in hardware using the Nexys A7-100T FPGA. This program has 10 classes, nine of which are characters from Chiikawa, and one for "others". 

The project also has an user-friendly PC web interface, which the users can input any image. Afterwards, the PC will send a shrunken version of the image (56 x 56 pixels) and sends it to the board over UART. The FPGA will then run the network, classify the image in about 4.3 ms, and then send back the results. The same web interface will display all the results for each classes in confidence percentage. Every answer from the board is checked bit for bit against a software model of the same network to confirm the hardware is correct.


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
