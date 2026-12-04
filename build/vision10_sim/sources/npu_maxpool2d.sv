module npu_maxpool2d #(
    parameter int IMG_W = 26,
    parameter int IMG_H = 26,

    parameter int IMG_ADDR_W =
        (IMG_W * IMG_H <= 1) ? 1 : $clog2(IMG_W * IMG_H),

    parameter int OUT_ADDR_W =
        ((IMG_W / 2) * (IMG_H / 2) <= 1) ?
        1 : $clog2((IMG_W / 2) * (IMG_H / 2))
)(
    input logic clk,
    input logic rst_n,

    input logic start,

    output logic rd_en,
    output logic [IMG_ADDR_W-1:0] img_rd_addr,
    input logic signed [7:0] img_rd_data,

    output logic out_we,
    output logic [OUT_ADDR_W-1:0] out_addr,
    output logic signed [7:0] out_data,

    output logic busy,
    output logic done
);

    // Vision10 优化：2x2 窗口的 4 次读取改为连续发出（每周期 1 次），数据到达时逐个比较。
    // 原版每次读要 3 个周期、每个输出 14 个周期；现在每个输出 7 个周期。比较顺序不变，结果逐位一致。
    typedef enum logic [2:0]{
        IDLE,
        STREAM,
        WAIT_LAST,
        WRITE,
        ADVANCE,
        FINISH
    }state_t;
    state_t state;

    logic [$clog2(IMG_W)-1:0] out_x;
    logic [$clog2(IMG_H)-1:0] out_y;
    logic [2:0] k;
    logic [2:0] kx;
    logic [2:0] ky;

    assign kx = k%2;
    assign ky = k/2;

    logic  signed [7:0] max_value;
    logic feed_valid, feed_first;

    assign out_addr = out_x/2 + (out_y/2)*(IMG_W/2);
    assign img_rd_addr = (out_x+kx) + (out_y+ky)*IMG_W;

    always_ff@(posedge clk)begin
        if(!rst_n)begin
            rd_en <= 1'b0;
            out_we <= 1'b0;
            done <= 1'b0;
            busy <= 1'b0;
            out_data <= 1'b0;
            state <= IDLE;
            max_value <= 1'b0;
            feed_valid <= 1'b0;
            feed_first <= 1'b0;
            k <= '0;
            out_x <= '0;
            out_y <= '0;
        end else begin
            rd_en <= 1'b0;
            out_we <= 1'b0;
            done <= 1'b0;
            // 本周期发出的读请求，数据下一周期到达
            feed_valid <= rd_en;
            feed_first <= rd_en && (k == 3'd0);
            if(feed_valid)begin
                max_value <= ((max_value<img_rd_data) || feed_first)? img_rd_data : max_value;
            end
            case(state)
                IDLE:begin
                    if(start)begin
                        state <= STREAM;
                        busy <= 1'b1;
                        rd_en <= 1'b1;
                        k <= 1'b0;
                        out_x <= 1'b0;
                        out_y <= 1'b0;
                    end
                end
                STREAM:begin
                    // 本周期正在读第 k 个点
                    if(k < 3)begin
                        k <= k + 1'b1;
                        rd_en <= 1'b1;
                    end else begin
                        state <= WAIT_LAST;
                    end
                end
                WAIT_LAST:begin
                    // 第 4 个点在本周期到达并参与比较
                    state <= WRITE;
                end
                WRITE:begin
                    out_we <= 1'b1;
                    out_data <= max_value;
                    state <= ADVANCE;
                end
                ADVANCE:begin
                    if(out_y < 2*(IMG_H/2)-2)begin
                        k <= 1'b0;
                        rd_en <= 1'b1;
                        state <= STREAM;
                        if(out_x < 2*(IMG_W/2)-2)begin
                            out_x <= out_x + 2'd2;
                        end else begin
                            out_x <= 1'b0;
                            out_y <= out_y + 2'd2;
                        end
                    end else begin
                        if(out_x < 2*(IMG_W/2)-2)begin
                            out_x <= out_x + 2'd2;
                            k <= 1'b0;
                            rd_en <= 1'b1;
                            state <= STREAM;
                        end else begin
                            state <= FINISH;
                        end
                    end
                end
                FINISH:begin
                    done <= 1'b1;
                    busy <= 1'b0;
                    state <= IDLE;
                end
                default: state <= IDLE;
            endcase
        end
    end


endmodule
