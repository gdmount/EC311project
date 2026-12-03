// UsagiVision 第 4 级仿真：模拟电脑通过 UART 逐位发图，解码 FPGA 回传的 12 字节结果，
// 和整数孪生模型的 scores.mem 比对。复用 npu_top_tb 的 npu_input.mem / scores.mem。
// 另外测试三种异常输入：帧头前的垃圾字节、错误帧头、发到一半断流的半张图。
`timescale 1ns/1ps
module uart_npu_top_tb #(
    parameter int C0 = 12,
    parameter int C1 = 24,
    parameter int C2 = 40,
    parameter int C3 = 48,
    parameter int SHIFT0 = 6,
    parameter int SHIFT1 = 7,
    parameter int SHIFT2 = 9,
    parameter int SHIFT3 = 8,
    parameter int CASES = 20,
    parameter int CLASSES = 2,
    parameter int RUN_CASES = CASES,
    parameter int BAUD = 5_000_000          // 默认仿真用高波特率（每位 10 个时钟）；可传 115200 检查真实分频
);
    localparam int CLK_HZ = 50_000_000;
    localparam int BIT_NS = 1_000_000_000 / BAUD;
    localparam int GAP = 30 * CLK_HZ / BAUD;   // 约 3 个字节时间

    logic clk = 0, rst_n = 0, rx = 1;
    wire tx;
    wire [3:0] led;
    always #10 clk = ~clk;                    // 50 MHz

    logic [15:0] image[0:CASES*3136-1];
    logic signed [31:0] logits[0:CASES*CLASSES-1];

    uart_npu_top #(
        .CLK_HZ(CLK_HZ), .SIM_BYPASS_CLOCK(1'b1), .UART_BAUD(BAUD), .GAP_CYCLES(GAP),
        .C0(C0), .C1(C1), .C2(C2), .C3(C3),
        .SHIFT0(SHIFT0), .SHIFT1(SHIFT1), .SHIFT2(SHIFT2), .SHIFT3(SHIFT3),
        .CLASSES(CLASSES)
    ) dut(
        .clk_100mhz(clk), .cpu_reset_n(rst_n), .uart_rx(rx), .uart_tx(tx), .led(led)
    );

    task automatic send_byte(input logic [7:0] b);
        rx = 0; #(BIT_NS);
        for(int i = 0; i < 8; i++)begin rx = b[i]; #(BIT_NS); end
        rx = 1; #(BIT_NS);
    endtask

    // 回传字节解码器
    logic [7:0] got[$];
    initial begin
        logic [7:0] b;
        forever begin
            @(negedge tx);
            #(BIT_NS + BIT_NS / 2);
            for(int i = 0; i < 8; i++)begin b[i] = tx; #(BIT_NS); end
            if(tx !== 1'b1) $fatal(1, "UART TX stop bit error");
            got.push_back(b);
        end
    end

    task automatic send_image(input int s);
        send_byte(8'hA5);
        send_byte(8'h5A);
        for(int p = 0; p < 3136; p++)begin
            send_byte(image[s*3136+p][7:0]);
            send_byte(image[s*3136+p][15:8]);
        end
    endtask

    task automatic check_reply(input int s);
        int best;
        logic [7:0] sum;
        logic signed [31:0] score;
        logic [31:0] cycles;
        int waited = 0;
        while(got.size() < 12)begin
            #(1000);
            waited++;
            if(waited > 2_000_000) $fatal(1, "case %0d: no reply (got %0d bytes)", s, got.size());
        end
        best = 0;
        for(int c = 1; c < CLASSES; c++)
            if(logits[CLASSES*s+c] > logits[CLASSES*s+best]) best = c;
        sum = 0;
        for(int i = 0; i < 11; i++) sum += got[i];
        score = {got[6], got[5], got[4], got[3]};
        cycles = {got[10], got[9], got[8], got[7]};
        if(got[0] != 8'h55 || got[1] != 8'h56) $fatal(1, "case %0d: bad magic %h %h", s, got[0], got[1]);
        if(got[11] != sum) $fatal(1, "case %0d: checksum %h != %h", s, got[11], sum);
        if(got[2] != 8'(best) || score !== logits[CLASSES*s+best])
            $fatal(1, "case %0d: got class %0d score %0d, expected class %0d score %0d",
                   s, got[2], score, best, logits[CLASSES*s+best]);
        if(led[2] != (best != CLASSES - 1) || led[3] != (best == CLASSES - 1)) $fatal(1, "case %0d: LED %b", s, led);
        $display("PASS UART case=%0d class=%0d score=%0d cycles=%0d", s, got[2], score, cycles);
        got.delete();
    endtask

    initial begin
        $readmemh("npu_input.mem", image);
        $readmemh("scores.mem", logits);
        repeat(10) @(negedge clk);
        rst_n = 1;
        repeat(10) @(negedge clk);

        // 异常 1：帧头前的垃圾字节和错误帧头，应当被忽略
        send_byte(8'h00); send_byte(8'hA5); send_byte(8'h13); send_byte(8'h5A); send_byte(8'hFF);
        // 异常 2：半张图后断流，超过 GAP 后应当丢弃
        send_byte(8'hA5); send_byte(8'h5A);
        for(int i = 0; i < 100; i++) send_byte(8'hEE);
        #(GAP * 20 * 2);
        if(got.size() != 0) $fatal(1, "reply after garbage/partial frame");
        $display("PASS garbage bytes, bad header and partial frame ignored");

        for(int s = 0; s < RUN_CASES; s++)begin
            send_image(s);
            check_reply(s);
        end
        $display("PASS UART board: %0d images sent over UART, all replies match the integer twin", RUN_CASES);
        $finish;
    end

    initial begin
        #(64'd5_000_000_000);
        $fatal(1, "timeout");
    end
endmodule
