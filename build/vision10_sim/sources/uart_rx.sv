// UsagiVision: UART 接收（8N1），在每一位的中点采样。
module uart_rx #(
    parameter int CLK_HZ = 50_000_000,
    parameter int BAUD = 115200
)(
    input logic clk,
    input logic rst_n,
    input logic rx,

    output logic valid,        // 收到一个字节时拉高一拍
    output logic [7:0] data
);
    localparam int DIV = (CLK_HZ + BAUD / 2) / BAUD;
    localparam int COUNT_W = $clog2(DIV + DIV / 2 + 1);

    (* ASYNC_REG = "TRUE" *) logic [1:0] sync;
    logic rx_s;
    logic busy;
    logic [COUNT_W-1:0] count;
    logic [3:0] bit_index;     // 0..7 数据位，8 停止位
    logic [7:0] shift;

    assign rx_s = sync[1];

    always_ff@(posedge clk)begin
        if(!rst_n)begin
            sync <= 2'b11;
            busy <= 1'b0;
            count <= '0;
            bit_index <= '0;
            shift <= '0;
            valid <= 1'b0;
            data <= '0;
        end else begin
            sync <= {sync[0], rx};
            valid <= 1'b0;
            if(!busy)begin
                if(!rx_s)begin              // 起始位下降沿
                    busy <= 1'b1;
                    count <= COUNT_W'(DIV + DIV / 2 - 1);   // 跳过起始位，落到第 0 位中点
                    bit_index <= '0;
                end
            end else if(count != 0)begin
                count <= count - 1'b1;
            end else if(bit_index < 8)begin
                shift <= {rx_s, shift[7:1]};    // LSB 先到
                bit_index <= bit_index + 1'b1;
                count <= COUNT_W'(DIV - 1);
            end else begin                      // 停止位中点
                busy <= 1'b0;
                if(rx_s)begin                   // 停止位必须是 1，否则丢弃（帧错误）
                    valid <= 1'b1;
                    data <= shift;
                end
            end
        end
    end
endmodule
