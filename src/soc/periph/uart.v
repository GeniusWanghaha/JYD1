//============================================================================
// 文件名称: uart.v
// 文件说明: UART串口模块
//           支持可配置波特率，默认115200
//           包含发送和接收功能，用于RT-Thread Shell
// 作    者: 王哪跑
// 创建日期: 2026-03-03
// 版 本 号: v1.0
// 配置分支: 总决赛（JYD_ENABLE_UART）
//============================================================================

`include "../../config/jyd_config.vh"

`ifdef JYD_ENABLE_UART

module uart (
    input  wire        clk,           // 系统时钟
    input  wire        rst_n,         // 异步复位

    // --- 总线接口 ---
    input  wire [31:0] addr,          // 地址
    input  wire [31:0] wdata,         // 写数据
    input  wire        we,            // 写使能
    input  wire        en,            // 使能
    output reg  [31:0] rdata,         // 读数据

    // --- 硬件接口 ---
    input  wire        uart_rxd,      // UART接收引脚
    output wire        uart_txd,      // UART发送引脚

    // --- 中断输出 ---
    output wire        uart_irq       // 接收中断
);

    //------------------------------------------------------------------------
    // 寄存器地址映射（偏移量）
    // 0x00: TXDATA - 发送数据寄存器（写：发送字节，读：发送状态）
    // 0x04: RXDATA - 接收数据寄存器（读：接收字节+有效位）
    // 0x08: CTRL   - 控制寄存器（中断使能等）
    // 0x0C: STATUS - 状态寄存器（只读）
    //------------------------------------------------------------------------
    wire [3:0] addr_offset = addr[3:0];

    // 控制寄存器
    reg        rx_irq_en;        // 接收中断使能
    
    //------------------------------------------------------------------------
    // 波特率分频计数器
    //------------------------------------------------------------------------
    localparam BAUD_DIV = UART_CLK_FREQ / UART_BAUD_RATE;
    
    //------------------------------------------------------------------------
    // 发送模块
    //------------------------------------------------------------------------
    reg [7:0]  tx_data_reg;      // 发送数据
    reg        tx_start;         // 发送启动
    reg        tx_busy;          // 发送忙标志
    reg [3:0]  tx_bit_cnt;       // 发送位计数器
    reg [15:0] tx_baud_cnt;      // 发送波特率计数器
    reg [9:0]  tx_shift_reg;     // 发送移位寄存器 {停止位, 数据[7:0], 起始位}
    reg        tx_out;           // 发送输出

    assign uart_txd = tx_out;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tx_busy      <= 1'b0;
            tx_bit_cnt   <= 4'd0;
            tx_baud_cnt  <= 16'd0;
            tx_shift_reg <= 10'h3FF;
            tx_out       <= 1'b1; // 空闲状态为高电平
        end
        else if (tx_start && !tx_busy) begin
            // 开始发送
            tx_busy      <= 1'b1;
            tx_shift_reg <= {1'b1, tx_data_reg, 1'b0}; // 停止位 + 数据 + 起始位
            tx_bit_cnt   <= 4'd0;
            tx_baud_cnt  <= 16'd0;
            tx_out       <= 1'b0; // 起始位
        end
        else if (tx_busy) begin
            if (tx_baud_cnt >= BAUD_DIV - 1) begin
                tx_baud_cnt <= 16'd0;
                if (tx_bit_cnt >= 4'd9) begin
                    // 发送完成
                    tx_busy <= 1'b0;
                    tx_out  <= 1'b1;
                end
                else begin
                    tx_bit_cnt <= tx_bit_cnt + 4'd1;
                    tx_out     <= tx_shift_reg[tx_bit_cnt + 1];
                end
            end
            else begin
                tx_baud_cnt <= tx_baud_cnt + 16'd1;
            end
        end
    end

    //------------------------------------------------------------------------
    // 接收模块
    //------------------------------------------------------------------------
    reg [7:0]  rx_data_reg;      // 接收数据
    reg        rx_valid;         // 接收数据有效
    reg        rx_busy;          // 接收忙标志
    reg [3:0]  rx_bit_cnt;       // 接收位计数器
    reg [15:0] rx_baud_cnt;      // 接收波特率计数器
    reg [7:0]  rx_shift_reg;     // 接收移位寄存器

    // 输入同步（防止亚稳态）
    reg uart_rxd_d1, uart_rxd_d2;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            uart_rxd_d1 <= 1'b1;
            uart_rxd_d2 <= 1'b1;
        end
        else begin
            uart_rxd_d1 <= uart_rxd;
            uart_rxd_d2 <= uart_rxd_d1;
        end
    end

    // 起始位检测（下降沿）
    wire rx_start_det = !uart_rxd_d1 && uart_rxd_d2;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rx_busy      <= 1'b0;
            rx_valid     <= 1'b0;
            rx_bit_cnt   <= 4'd0;
            rx_baud_cnt  <= 16'd0;
            rx_shift_reg <= 8'b0;
            rx_data_reg  <= 8'b0;
        end
        else begin
            // 当读取RXDATA时清除有效标志
            if (en && !we && addr_offset == 4'h4) begin
                rx_valid <= 1'b0;
            end

            if (!rx_busy && rx_start_det) begin
                // 检测到起始位
                rx_busy     <= 1'b1;
                rx_bit_cnt  <= 4'd0;
                rx_baud_cnt <= BAUD_DIV / 2; // 采样点在位中心
            end
            else if (rx_busy) begin
                if (rx_baud_cnt >= BAUD_DIV - 1) begin
                    rx_baud_cnt <= 16'd0;
                    if (rx_bit_cnt >= 4'd8) begin
                        // 接收完成（停止位）
                        rx_busy     <= 1'b0;
                        rx_valid    <= 1'b1;
                        rx_data_reg <= rx_shift_reg;
                    end
                    else begin
                        // 采样数据位
                        rx_shift_reg[rx_bit_cnt] <= uart_rxd_d2;
                        rx_bit_cnt <= rx_bit_cnt + 4'd1;
                    end
                end
                else begin
                    rx_baud_cnt <= rx_baud_cnt + 16'd1;
                end
            end
        end
    end

    //------------------------------------------------------------------------
    // 控制寄存器 / 发送触发
    //------------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tx_start   <= 1'b0;
            tx_data_reg <= 8'b0;
            rx_irq_en  <= 1'b0;
        end
        else begin
            tx_start <= 1'b0; // 脉冲信号，每次写入触发一次
            if (en && we) begin
                case (addr_offset)
                    4'h0: begin
                        tx_data_reg <= wdata[7:0];
                        tx_start    <= 1'b1;
                    end
                    4'h8: begin
                        rx_irq_en <= wdata[0];
                    end
                    default: ;
                endcase
            end
        end
    end

    //------------------------------------------------------------------------
    // 读出逻辑
    //------------------------------------------------------------------------
    always @(*) begin
        case (addr_offset)
            4'h0: rdata = {31'b0, tx_busy};              // TX状态
            4'h4: rdata = {23'b0, rx_valid, rx_data_reg}; // RX数据+有效位
            4'h8: rdata = {31'b0, rx_irq_en};            // 控制
            4'hC: rdata = {30'b0, rx_valid, tx_busy};     // 状态
            default: rdata = 32'b0;
        endcase
    end

    // 中断输出
    assign uart_irq = rx_valid && rx_irq_en;

endmodule

`endif // JYD_ENABLE_UART
