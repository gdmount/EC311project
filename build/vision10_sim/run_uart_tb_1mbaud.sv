module run_uart_tb;
    uart_npu_top_tb #(
        .C0(12),
        .C1(24),
        .C2(40),
        .C3(48),
        .SHIFT0(10),
        .SHIFT1(7),
        .SHIFT2(8),
        .SHIFT3(8),
        .CLASSES(10),
        .CASES(25),
        .BAUD(1000000)
    ) u_tb();
endmodule
