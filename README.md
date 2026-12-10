# EC311 Project: Image Processing and Recognition using FPGA

Team Members: Carson Huang, David Gao, Vivian Liu, Bing Ling Wu 

## Project Demo Link: https://youtu.be/ZN_irhZBVY4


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

```
EC311project/
├── M-CNN-NPU/              FPGA side (SystemVerilog, Vivado 2024.1, Nexys A7-100T)
│   ├── rtl/                All design source
│   │   ├── board/          Top-level modules
│   │   ├── npu/            CNN accelerator (NPU)
│   │   ├── uart/           Serial link to the PC
│   │   └── camera/         OV2640 camera path from the original M-CNN-NPU (not used in our build)
│   ├── tb/                 Testbenches
│   ├── constraints/        Pin constraint files (.xdc)
│   ├── model/              Trained int8 model exported for the hardware
│   ├── scripts/            Vivado build, verification and programming scripts
│   └── release/            Prebuilt bitstream and timing / utilization reports
├── UI/                     PC web interface
├── code/                   Python software twin and UART test tools
├── test_images/            Sample input images
├── expected_results.csv    Software-twin predictions for the sample images
└── open_UI.cmd             Opens the web interface in Chrome or Edge
```

### Data flow

1. **PC → FPGA (6274 bytes, 1 Mbaud):** header `A5 5A`, then 56 × 56 RGB565 pixels, row by row, 2 bytes each (little endian).
2. **FPGA:** `uart_rx` fills the image buffer, `npu_top` runs the network, `npu_argmax` picks the class.
3. **FPGA → PC (12 bytes):** `55 56`, class id, score (int32), cycle count (uint32), checksum.
4. **PC:** the web UI shows the confidence for each of the 10 classes and checks the board's answer against its own integer model.

### Hardware module hierarchy (`M-CNN-NPU/rtl/`)

```
uart_npu_top                      board/  top level that we build
├── uart_rx                       uart/   receives the image from the PC
├── probe_uart_tx                 uart/   sends the 12-byte result back
└── npu_top                       npu/    4 conv layers + fully connected layer + argmax
    ├── npu_conv_multi_maxpool2d  npu/    one conv layer (x4), with 2x2 max pooling on the first 3
    │   ├── npu_conv_multi        npu/    3x3 convolution over all input channels
    │   │   ├── npu_neuron        npu/    bias + dot product + ReLU for one output value
    │   │   │   └── npu_dot_product   npu/  pipelined multiply-accumulate, 1 MAC per cycle
    │   │   │       └── npu_mac   npu/    signed int8 x int8 accumulator
    │   │   └── npu_requantize    npu/    shift and saturate back to int8
    │   └── npu_maxpool2d         npu/    2x2 max pooling
    ├── npu_fc                    npu/    fully connected layer (10 outputs), built from npu_neuron
    └── npu_argmax                npu/    picks the class with the highest score
```

| Folder | Files | What they do |
|---|---|---|
| `M-CNN-NPU/tb/` | `npu_mac_tb`, `npu_dot_product_tb`, `npu_neuron_tb`, `npu_fc_tb`, `npu_maxpool2d_tb`, `npu_argmax_tb` | Module-level testbenches for the NPU building blocks |
| `M-CNN-NPU/constraints/` | `uart_npu_nexys_a7.xdc` | Clock, reset, UART and LED pins for our build (`camera_npu_nexys_a7.xdc` is from the original camera version) |
| `M-CNN-NPU/model/chiikawa10_56/` | `conv0..3_weights/bias.mem`, `fc_weights/bias.mem`, `config.tcl`, `classes.json` | Int8 weights and int32 biases loaded into on-chip ROM; `config.tcl` sets channel counts, requantize shifts, `CLASSES=10` and `UART_BAUD=1000000` |
| `M-CNN-NPU/scripts/` | `build_uart.tcl` | Synthesizes, implements and writes `uart_npu_top.bit` (`vivado -mode batch -source scripts/build_uart.tcl -tclargs chiikawa10_56`) |
| | `verify_vision10.tcl` | Pre-board check: behavioral simulation against the integer twin, board-level UART simulation, then full build with timing / DRC reports |
| | `make_lab_project_vision10.tcl` | Creates a normal Vivado project (sources + waveforms) for viewing the design |
| | `program_board.tcl` | Programs the bitstream over JTAG |
| `M-CNN-NPU/release/chiikawa10_56_uart/` | `uart_npu_top.bit`, `timing_summary.rpt`, `utilization.rpt` | Ready-to-program bitstream and its reports |
| `UI/` | `index.html` | The web app (Chrome / Edge, uses Web Serial). Resizes the image to 56 × 56, sends it to the board, shows the results |
| | `template.html`, `resize.js`, `twin.js` | Sources that `index.html` is assembled from: page layout, resize code that matches the Python preprocessing, and the JavaScript integer twin |
| `code/` | `character_model.py` | Integer model of the network, the same math as the hardware |
| | `preprocess.py` | Pads and resizes an image to 56 × 56 RGB565 exactly as the FPGA expects |
| | `fpga_uart.py` | Sends images to the board from the command line and compares each result with the twin |
| | `twin_predict.py` | Computes expected results without the board (produces `expected_results.csv`) |
| | `requirements.txt` | Python packages: numpy, pillow, pyserial |

## Others:
Credit: the NPU core is based on the open-source [M-CNN-NPU](https://github.com/xiaomi0530/M-CNN-NPU).
