// L01: 最小时序模块 —— 计数器（流水灯的本质就是计数器）
// 学习点：
//   1) module / 端口声明（input/output）
//   2) 时序逻辑 always @(posedge clk) 与非阻塞赋值 <=
//   3) 同步复位 / 异步复位写法
//   4) 一个时钟上升沿 = 一个"节拍"，每个节拍做一次 cnt <= cnt + 1

module counter (
    input  wire       clk,    // 时钟 50MHz
    input  wire       rst_n,  // 复位，低电平有效
    output reg  [7:0] cnt     // 8 位计数器
);

    // 时序逻辑：时钟上升沿或复位下降沿触发
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cnt <= 8'd0;          // 复位清零
        end else begin
            cnt <= cnt + 1'b1;    // 每拍 +1，加到 255 自动回 0
        end
    end

endmodule
