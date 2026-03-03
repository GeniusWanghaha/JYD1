//============================================================================
// 文件名称: lcd_spi.v
// 文件说明: SPI LCD/OLED驱动模块
//           默认支持0.96寸SPI OLED（SSD1306）
//           提供内存映射接口，用于附加题工业环境监测显示
// 作    者: 王哪跑
// 创建日期: 2026-03-03
// 版 本 号: v1.0
// 配置分支: 总决赛附加题（JYD_ENABLE_SPI_LCD）
//============================================================================

`include "../../config/jyd_config.vh"

`ifdef JYD_ENABLE_SPI_LCD

module lcd_spi (
    input  wire        clk,
    input  wire        rst_n,

    // --- 总线接口 ---
    input  wire [31:0] addr,
    input  wire [31:0] wdata,
    input  wire        we,
    input  wire        en,
    output reg  [31:0] rdata,

    // --- SPI硬件接口 ---
    output wire        spi_sclk,      // SPI时钟
    output wire        spi_mosi,      // SPI主出从入
    output wire        spi_cs_n,      // SPI片选（低有效）
    output reg         spi_dc         // 数据/命令选择（0=命令, 1=数据）
);

    //------------------------------------------------------------------------
    // 寄存器地址映射
    // 0x00: 控制寄存器（bit0: SPI忙, bit1: D/C选择）
    // 0x04: 数据寄存器（低8位：发送的字节）
    // 0x08: 分频寄存器（SPI时钟分频系数）
    //------------------------------------------------------------------------
    wire [3:0] addr_offset = addr[3:0];

    reg [7:0]  spi_tx_data;      // 发送数据
    reg        spi_start;        // 启动发送
    reg        spi_busy;         // 忙标志
    reg [7:0]  spi_clk_div;      // 时钟分频系数
    reg        dc_sel;           // D/C选择

    //------------------------------------------------------------------------
    // SPI发送逻辑
    //------------------------------------------------------------------------
    reg [3:0]  spi_bit_cnt;      // 位计数器
    reg [15:0] spi_clk_cnt;      // 时钟分频计数器
    reg [7:0]  spi_shift_reg;    // 移位寄存器
    reg        spi_sclk_r;
    reg        spi_cs_n_r;

    assign spi_sclk = spi_sclk_r;
    assign spi_mosi = spi_shift_reg[7]; // MSB first
    assign spi_cs_n = spi_cs_n_r;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            spi_busy      <= 1'b0;
            spi_bit_cnt   <= 4'b0;
            spi_clk_cnt   <= 16'b0;
            spi_shift_reg <= 8'b0;
            spi_sclk_r    <= 1'b0;
            spi_cs_n_r    <= 1'b1;
            spi_dc        <= 1'b1;
        end
        else if (spi_start && !spi_busy) begin
            // 开始发送
            spi_busy      <= 1'b1;
            spi_shift_reg <= spi_tx_data;
            spi_bit_cnt   <= 4'd0;
            spi_clk_cnt   <= 16'd0;
            spi_sclk_r    <= 1'b0;
            spi_cs_n_r    <= 1'b0;     // 拉低片选
            spi_dc        <= dc_sel;    // 设置D/C
        end
        else if (spi_busy) begin
            if (spi_clk_cnt >= {8'b0, spi_clk_div}) begin
                spi_clk_cnt <= 16'd0;
                if (!spi_sclk_r) begin
                    // 上升沿：数据采样
                    spi_sclk_r <= 1'b1;
                end
                else begin
                    // 下降沿：数据切换
                    spi_sclk_r <= 1'b0;
                    if (spi_bit_cnt >= 4'd7) begin
                        // 发送完成
                        spi_busy   <= 1'b0;
                        spi_cs_n_r <= 1'b1;
                    end
                    else begin
                        spi_bit_cnt   <= spi_bit_cnt + 4'd1;
                        spi_shift_reg <= {spi_shift_reg[6:0], 1'b0};
                    end
                end
            end
            else begin
                spi_clk_cnt <= spi_clk_cnt + 16'd1;
            end
        end
    end

    //------------------------------------------------------------------------
    // 寄存器写入
    //------------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            spi_tx_data <= 8'b0;
            spi_start   <= 1'b0;
            spi_clk_div <= 8'd10; // 默认分频
            dc_sel      <= 1'b1;
        end
        else begin
            spi_start <= 1'b0;
            if (en && we) begin
                case (addr_offset)
                    4'h0: dc_sel      <= wdata[1];
                    4'h4: begin
                        spi_tx_data <= wdata[7:0];
                        spi_start   <= 1'b1;
                    end
                    4'h8: spi_clk_div <= wdata[7:0];
                    default: ;
                endcase
            end
        end
    end

    //------------------------------------------------------------------------
    // 寄存器读出
    //------------------------------------------------------------------------
    always @(*) begin
        case (addr_offset)
            4'h0: rdata = {30'b0, dc_sel, spi_busy};
            4'h4: rdata = {24'b0, spi_tx_data};
            4'h8: rdata = {24'b0, spi_clk_div};
            default: rdata = 32'b0;
        endcase
    end

endmodule

`endif // JYD_ENABLE_SPI_LCD
