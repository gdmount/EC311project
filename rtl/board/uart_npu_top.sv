// UsagiVision 第 4 级：电脑通过 UART 发一张 56x56 RGB565 图，FPGA 推理后回传结果。
//
// 电脑 -> FPGA（6274 字节）:
//   A5 5A，然后 3136 个像素，行优先，每个像素 2 字节小端（低字节在前）。
// FPGA -> 电脑（12 字节）:
//   55 56 ('U' 'V')，class_id（0 = usagi，1 = other，0xFF = 超时），
//   score（int32 小端），cycles（uint32 小端），checksum（前 11 字节之和的低 8 位）。
//
// 字节之间间隔超过约 0.1 秒会丢弃半张图，重新等帧头。推理和回传期间收到的字节被忽略。
// LED：0 心跳，1 正在收图，2 上一张是某个角色（2 类时即 usagi），3 上一张是 other（最后一类）。
module uart_npu_top #(
    parameter int CLK_HZ = 50_000_000,
    parameter bit SIM_BYPASS_CLOCK = 1'b0,
    parameter int UART_BAUD = 115200,
    parameter int GAP_CYCLES = CLK_HZ / 10,
    parameter int TIMEOUT_CYCLES = 50_000_000,
    parameter int SIDE = 56,
    parameter int C0 = 12,
    parameter int C1 = 24,
    parameter int C2 = 40,
    parameter int C3 = 48,
    parameter int SHIFT0 = 6,
    parameter int SHIFT1 = 7,
    parameter int SHIFT2 = 9,
    parameter int SHIFT3 = 8,
    parameter int CLASSES = 2          // 最后一类约定为 other
)(
    input logic clk_100mhz,
    input logic cpu_reset_n,
    input logic uart_rx,
    output logic uart_tx,
    output logic [3:0] led
);
    localparam int PIXELS = SIDE * SIDE;
    localparam int ADDR_W = $clog2(PIXELS);
    localparam int REPLY = 12;

    // ---------------- 时钟和复位（和 camera_npu_top 相同：MMCM 100 MHz -> 50 MHz） ----------------
    logic clk, clock_locked;
    (* ASYNC_REG = "TRUE" *) logic [3:0] reset_pipe = 0;
    logic rst_n;

    generate
        if(SIM_BYPASS_CLOCK)begin : sim_clock
            assign clk = clk_100mhz;
            assign clock_locked = 1'b1;
        end else begin : board_clock
            logic feedback_raw, feedback, clock_raw;
            MMCME2_BASE #(
                .CLKIN1_PERIOD    (10.0),
                .CLKFBOUT_MULT_F  (10.0),
                .DIVCLK_DIVIDE    (1   ),
                .CLKOUT0_DIVIDE_F (20.0)
            ) u_mmcm(
                .CLKIN1   (clk_100mhz  ),
                .CLKFBIN  (feedback    ),
                .CLKFBOUT (feedback_raw),
                .CLKOUT0  (clock_raw   ),
                .LOCKED   (clock_locked),
                .PWRDWN   (1'b0        ),
                .RST      (!cpu_reset_n)
            );
            BUFG u_feedback(.I(feedback_raw), .O(feedback));
            BUFG u_clock(.I(clock_raw), .O(clk));
        end
    endgenerate

    logic clock_reset_n;
    assign clock_reset_n = cpu_reset_n && clock_locked;
    always_ff@(posedge clk or negedge clock_reset_n)begin
        if(!clock_reset_n) reset_pipe <= 4'b0000;
        else reset_pipe <= {reset_pipe[2:0], 1'b1};
    end
    assign rst_n = reset_pipe[3];

    // ---------------- UART ----------------
    logic rx_valid;
    logic [7:0] rx_data;
    uart_rx #(.CLK_HZ(CLK_HZ), .BAUD(UART_BAUD)) u_uart_rx(
        .clk(clk), .rst_n(rst_n), .rx(uart_rx), .valid(rx_valid), .data(rx_data)
    );

    logic tx_valid, tx_ready;
    logic [7:0] tx_data;
    probe_uart_tx #(.CLK_HZ(CLK_HZ), .BAUD(UART_BAUD)) u_uart_tx(
        .clk(clk), .rst_n(rst_n), .valid(tx_valid), .data(tx_data), .ready(tx_ready), .tx(uart_tx)
    );

    // ---------------- 图像缓存（3136 x 16 位，同步读，推成 BRAM） ----------------
    logic [15:0] image_mem [0:PIXELS-1];
    logic img_we;
    logic [ADDR_W-1:0] wr_addr, img_rd_addr;
    logic [15:0] wr_pixel, img_rd_data;

    always_ff@(posedge clk)begin
        if(img_we) image_mem[wr_addr] <= wr_pixel;
        img_rd_data <= image_mem[img_rd_addr];
    end

    // ---------------- NPU ----------------
    logic npu_start, npu_done;
    logic [3:0] npu_class;
    logic signed [31:0] npu_score;

    npu_top #(
        .C0(C0), .C1(C1), .C2(C2), .C3(C3),
        .SHIFT0(SHIFT0), .SHIFT1(SHIFT1), .SHIFT2(SHIFT2), .SHIFT3(SHIFT3),
        .CLASSES(CLASSES)
    ) u_npu_top(
        .clk         (clk        ),
        .rst_n       (rst_n      ),
        .start       (npu_start  ),
        .img_rd_en   (           ),
        .img_rd_addr (img_rd_addr),
        .img_rd_data (img_rd_data),
        .class_id    (npu_class  ),
        .max_score   (npu_score  ),
        .busy        (           ),
        .done        (npu_done   ),
        .score_we    (           ),
        .score_index (           ),
        .score_value (           )
    );

    // ---------------- 主状态机 ----------------
    typedef enum logic [2:0] {HEAD0, HEAD1, PIXEL_LO, PIXEL_HI, START, RUN, SEND} state_t;
    state_t state;

    logic [7:0] low_byte;
    logic [$clog2(GAP_CYCLES+1)-1:0] gap;
    logic [31:0] run_cycles;
    logic [7:0] result_class;
    logic signed [31:0] result_score;
    logic [31:0] result_cycles;
    logic [3:0] tx_index;
    logic [7:0] reply [0:REPLY-1];
    logic [7:0] checksum;
    logic [25:0] heartbeat;
    logic have_result;

    always_comb begin
        reply[0]  = 8'h55;
        reply[1]  = 8'h56;
        reply[2]  = result_class;
        reply[3]  = result_score[7:0];
        reply[4]  = result_score[15:8];
        reply[5]  = result_score[23:16];
        reply[6]  = result_score[31:24];
        reply[7]  = result_cycles[7:0];
        reply[8]  = result_cycles[15:8];
        reply[9]  = result_cycles[23:16];
        reply[10] = result_cycles[31:24];
        checksum = '0;
        for(int i = 0; i < REPLY - 1; i++) checksum = checksum + reply[i];
        reply[11] = checksum;
    end

    assign npu_start = state == START;
    assign img_we = state == PIXEL_HI && rx_valid;
    assign wr_pixel = {rx_data, low_byte};
    assign tx_valid = state == SEND && tx_ready;
    assign tx_data = reply[tx_index];

    // LED3 = 上一张是 other（最后一类），LED2 = 上一张是某个角色；2 类时和原来一致
    assign led = {have_result && result_class == 8'(CLASSES - 1),
                  have_result && result_class != 8'(CLASSES - 1) && result_class != 8'hFF,
                  state == PIXEL_LO || state == PIXEL_HI,
                  heartbeat[25]};

    always_ff@(posedge clk)begin
        if(!rst_n)begin
            state <= HEAD0;
            wr_addr <= '0;
            low_byte <= '0;
            gap <= '0;
            run_cycles <= '0;
            result_class <= 8'hff;
            result_score <= '0;
            result_cycles <= '0;
            tx_index <= '0;
            heartbeat <= '0;
            have_result <= 1'b0;
        end else begin
            heartbeat <= heartbeat + 1'b1;
            case(state)
                HEAD0: if(rx_valid && rx_data == 8'hA5) state <= HEAD1;
                HEAD1: if(rx_valid) begin
                    if(rx_data == 8'h5A)begin
                        state <= PIXEL_LO;
                        wr_addr <= '0;
                        gap <= '0;
                    end else if(rx_data != 8'hA5)begin
                        state <= HEAD0;
                    end
                end
                PIXEL_LO, PIXEL_HI: begin
                    if(rx_valid)begin
                        gap <= '0;
                        if(state == PIXEL_LO)begin
                            low_byte <= rx_data;
                            state <= PIXEL_HI;
                        end else if(wr_addr == ADDR_W'(PIXELS - 1))begin
                            state <= START;
                        end else begin
                            wr_addr <= wr_addr + 1'b1;
                            state <= PIXEL_LO;
                        end
                    end else if(gap == GAP_CYCLES)begin
                        state <= HEAD0;          // 中途断流，丢弃这张图
                    end else begin
                        gap <= gap + 1'b1;
                    end
                end
                START: begin
                    run_cycles <= '0;
                    state <= RUN;
                end
                RUN: begin
                    if(npu_done)begin
                        result_class <= {4'b0, npu_class};
                        result_score <= npu_score;
                        result_cycles <= run_cycles;
                        have_result <= 1'b1;
                        tx_index <= '0;
                        state <= SEND;
                    end else if(run_cycles == TIMEOUT_CYCLES - 1)begin
                        result_class <= 8'hff;
                        result_score <= '0;
                        result_cycles <= run_cycles;
                        have_result <= 1'b0;
                        tx_index <= '0;
                        state <= SEND;
                    end else begin
                        run_cycles <= run_cycles + 1'b1;
                    end
                end
                SEND: if(tx_ready)begin
                    if(tx_index == REPLY - 1) state <= HEAD0;
                    else tx_index <= tx_index + 1'b1;
                end
                default: state <= HEAD0;
            endcase
        end
    end
endmodule
