// 点积 sum(a[k] * b[k]), k = 0..N-1。
// Vision10 优化：流水线读取。原版每个乘加要 3 个周期（READ -> WAIT_DATA -> FEED），
// 现在每个周期发一个读地址，数据 1 个周期后到达并直接送进 MAC，稳态 1 个乘加 / 周期。
// 累加顺序和原版完全相同（k 从 0 到 N-1），结果逐位一致。
// 接口和时序约定不变：rd_en / rd_addr 是寄存器输出，读数据在 rd_en 有效后的下一个周期到达 a_data / b_data。
module npu_dot_product #(
    parameter integer N = 9,
    parameter integer ADDR_W = (N <= 1) ? 1 : $clog2(N)
)(
    input logic clk,
    input logic rst_n,
    input logic start,

    output logic rd_en,
    output logic [ADDR_W-1:0] rd_addr,

    input logic signed [7:0] a_data,
    input logic signed [7:0] b_data,

    output logic signed [31:0] result,
    output logic busy,
    output logic done
);

    typedef enum logic [1:0] {
        IDLE,
        STREAM,
        DRAIN
    } state_t;

    state_t state;

    logic mac_clear;
    logic mac_in_valid;
    logic mac_in_last;
    logic signed [7:0] mac_a;
    logic signed [7:0] mac_b;
    logic signed [31:0] mac_result;
    logic mac_result_valid;

    // 读数据对齐：本周期的 a_data / b_data 对应上一周期发出的读请求
    logic feed_valid;
    logic feed_last;

    npu_mac u_npu_mac(
        .clk          (clk              ),
        .rst_n        (rst_n            ),
        .clear        (mac_clear        ),
        .in_valid     (mac_in_valid     ),
        .in_last      (mac_in_last      ),
        .a            (mac_a            ),
        .b            (mac_b            ),
        .result       (mac_result       ),
        .result_valid (mac_result_valid )
    );

    always_ff @(posedge clk) begin
        if(!rst_n)begin
            state <= IDLE;
            rd_en <= 1'b0;
            rd_addr <= '0;
            result <= '0;
            busy <= 1'b0;
            done <= 1'b0;
            mac_clear <= 1'b0;
            mac_in_valid <= 1'b0;
            mac_in_last <= 1'b0;
            mac_a <= '0;
            mac_b <= '0;
            feed_valid <= 1'b0;
            feed_last <= 1'b0;
        end else begin
            done <= 1'b0;
            mac_clear <= 1'b0;

            // 第 1 级：记录本周期发出的读请求，下一周期数据到达
            feed_valid <= rd_en;
            feed_last <= rd_en && (rd_addr == ADDR_W'(N - 1));

            // 第 2 级：数据到达，打一拍送进 MAC
            mac_a <= a_data;
            mac_b <= b_data;
            mac_in_valid <= feed_valid;
            mac_in_last <= feed_last;

            case(state)
                IDLE:begin
                    if(start)begin
                        busy <= 1'b1;
                        mac_clear <= 1'b1;
                        rd_en <= 1'b1;
                        rd_addr <= '0;
                        state <= STREAM;
                    end
                end
                STREAM:begin
                    // 本周期 rd_en = 1，地址 rd_addr 正在被读取
                    if(rd_addr == ADDR_W'(N - 1))begin
                        rd_en <= 1'b0;
                        state <= DRAIN;
                    end else begin
                        rd_addr <= rd_addr + 1'b1;
                    end
                end
                DRAIN:begin
                    if(mac_result_valid)begin
                        result <= mac_result;
                        done <= 1'b1;
                        busy <= 1'b0;
                        state <= IDLE;
                    end
                end
                default: state <= IDLE;
            endcase
        end
    end

endmodule
