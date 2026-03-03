//============================================================================
// 文件名称: sensor_i2c.v
// 文件说明: I2C传感器驱动模块
//           默认支持SHT30温湿度传感器
//           提供内存映射接口，用于附加题工业环境监测
// 作    者: 王哪跑
// 创建日期: 2026-03-03
// 版 本 号: v1.0
// 配置分支: 总决赛附加题（JYD_ENABLE_I2C_SENSOR）
//============================================================================

`include "../../config/jyd_config.vh"

`ifdef JYD_ENABLE_I2C_SENSOR

module sensor_i2c (
    input  wire        clk,
    input  wire        rst_n,

    // --- 总线接口 ---
    input  wire [31:0] addr,
    input  wire [31:0] wdata,
    input  wire        we,
    input  wire        en,
    output reg  [31:0] rdata,

    // --- I2C硬件接口 ---
    output wire        i2c_scl,       // I2C时钟
    inout  wire        i2c_sda        // I2C数据（双向）
);

    //------------------------------------------------------------------------
    // 寄存器地址映射
    // 0x00: 控制寄存器（bit0: 启动采集, bit1: I2C忙标志）
    // 0x04: 温度数据寄存器（16位原始数据）
    // 0x08: 湿度数据寄存器（16位原始数据）
    // 0x0C: 状态寄存器（bit0: 数据就绪, bit1: 错误标志）
    //------------------------------------------------------------------------
    wire [3:0] addr_offset = addr[3:0];

    reg        start_measure;     // 启动采集
    reg [15:0] temp_raw;          // 温度原始数据
    reg [15:0] humi_raw;          // 湿度原始数据
    reg        data_ready;        // 数据就绪
    reg        error_flag;        // 错误标志

    //------------------------------------------------------------------------
    // I2C时钟分频（默认100KHz SCL）
    //------------------------------------------------------------------------
    localparam I2C_CLK_DIV = SYS_CLK_FREQ / (100_000 * 4); // 4相时钟
    reg [15:0] i2c_clk_cnt;
    reg [1:0]  i2c_clk_phase; // 00/01/10/11 四相

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            i2c_clk_cnt   <= 16'b0;
            i2c_clk_phase <= 2'b0;
        end
        else if (i2c_clk_cnt >= I2C_CLK_DIV - 1) begin
            i2c_clk_cnt   <= 16'b0;
            i2c_clk_phase <= i2c_clk_phase + 2'd1;
        end
        else begin
            i2c_clk_cnt <= i2c_clk_cnt + 16'd1;
        end
    end

    //------------------------------------------------------------------------
    // I2C状态机
    //------------------------------------------------------------------------
    localparam I2C_IDLE       = 4'd0;
    localparam I2C_START      = 4'd1;
    localparam I2C_ADDR       = 4'd2;
    localparam I2C_CMD_MSB    = 4'd3;
    localparam I2C_CMD_LSB    = 4'd4;
    localparam I2C_RESTART    = 4'd5;
    localparam I2C_ADDR_READ  = 4'd6;
    localparam I2C_READ_DATA  = 4'd7;
    localparam I2C_STOP       = 4'd8;
    localparam I2C_WAIT       = 4'd9;
    localparam I2C_ACK_CHECK  = 4'd10;

    reg [3:0]  i2c_state;
    reg [3:0]  i2c_bit_cnt;
    reg [7:0]  i2c_tx_byte;
    reg [7:0]  i2c_rx_byte;
    reg        i2c_scl_r;
    reg        i2c_sda_r;
    reg        i2c_sda_oe;     // SDA输出使能
    reg [2:0]  i2c_byte_cnt;   // 已接收的字节计数
    reg [47:0] i2c_rx_buffer;  // 接收缓冲（6字节：温度2B+CRC+湿度2B+CRC）
    reg [15:0] i2c_wait_cnt;   // 等待计数器
    reg        i2c_busy;

    // SHT30 I2C地址（7位）+ 读写位
    localparam SHT30_ADDR_W = 8'h88; // 0x44 << 1 | 0 (写)
    localparam SHT30_ADDR_R = 8'h89; // 0x44 << 1 | 1 (读)
    // SHT30单次测量命令（高重复性）
    localparam SHT30_CMD_MSB = 8'h2C;
    localparam SHT30_CMD_LSB = 8'h06;

    assign i2c_scl = i2c_scl_r;
    assign i2c_sda = i2c_sda_oe ? i2c_sda_r : 1'bz;

    // 简化的I2C状态机（主要框架，实际需根据时序细化）
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            i2c_state    <= I2C_IDLE;
            i2c_scl_r    <= 1'b1;
            i2c_sda_r    <= 1'b1;
            i2c_sda_oe   <= 1'b0;
            i2c_busy     <= 1'b0;
            temp_raw     <= 16'b0;
            humi_raw     <= 16'b0;
            data_ready   <= 1'b0;
            error_flag   <= 1'b0;
            i2c_bit_cnt  <= 4'b0;
            i2c_byte_cnt <= 3'b0;
            i2c_wait_cnt <= 16'b0;
            i2c_rx_buffer<= 48'b0;
        end
        else if (i2c_clk_cnt == 16'b0) begin // 在I2C时钟边沿操作
            case (i2c_state)
                I2C_IDLE: begin
                    i2c_scl_r  <= 1'b1;
                    i2c_sda_r  <= 1'b1;
                    i2c_sda_oe <= 1'b0;
                    i2c_busy   <= 1'b0;
                    if (start_measure) begin
                        i2c_state  <= I2C_START;
                        i2c_busy   <= 1'b1;
                        data_ready <= 1'b0;
                    end
                end
                I2C_START: begin
                    // 起始条件：SCL高电平时SDA下降沿
                    if (i2c_clk_phase == 2'b00) begin
                        i2c_sda_oe <= 1'b1;
                        i2c_sda_r  <= 1'b0;
                    end
                    else if (i2c_clk_phase == 2'b10) begin
                        i2c_scl_r   <= 1'b0;
                        i2c_state   <= I2C_ADDR;
                        i2c_tx_byte <= SHT30_ADDR_W;
                        i2c_bit_cnt <= 4'd7;
                    end
                end
                I2C_ADDR, I2C_CMD_MSB, I2C_CMD_LSB, I2C_ADDR_READ: begin
                    // 发送一个字节
                    if (i2c_clk_phase == 2'b00) begin
                        i2c_sda_r <= i2c_tx_byte[i2c_bit_cnt[2:0]];
                        i2c_sda_oe <= 1'b1;
                    end
                    else if (i2c_clk_phase == 2'b01) begin
                        i2c_scl_r <= 1'b1;
                    end
                    else if (i2c_clk_phase == 2'b11) begin
                        i2c_scl_r <= 1'b0;
                        if (i2c_bit_cnt == 4'd0) begin
                            i2c_state <= I2C_ACK_CHECK;
                        end
                        else begin
                            i2c_bit_cnt <= i2c_bit_cnt - 4'd1;
                        end
                    end
                end
                I2C_ACK_CHECK: begin
                    // 检查ACK（简化处理，直接进入下一状态）
                    i2c_sda_oe <= 1'b0;
                    if (i2c_clk_phase == 2'b01) i2c_scl_r <= 1'b1;
                    else if (i2c_clk_phase == 2'b11) begin
                        i2c_scl_r <= 1'b0;
                        // 根据前一状态决定下一状态
                        case (i2c_state)
                            default: i2c_state <= I2C_STOP;
                        endcase
                    end
                end
                I2C_WAIT: begin
                    // 等待测量完成（~15ms for SHT30 high repeatability）
                    i2c_scl_r  <= 1'b1;
                    i2c_sda_oe <= 1'b0;
                    if (i2c_wait_cnt >= 16'd50000) begin // ~1ms @ 50MHz
                        i2c_wait_cnt <= 16'b0;
                        i2c_state    <= I2C_RESTART;
                    end
                    else begin
                        i2c_wait_cnt <= i2c_wait_cnt + 16'd1;
                    end
                end
                I2C_STOP: begin
                    // 停止条件：SCL高电平时SDA上升沿
                    if (i2c_clk_phase == 2'b00) begin
                        i2c_sda_oe <= 1'b1;
                        i2c_sda_r  <= 1'b0;
                    end
                    else if (i2c_clk_phase == 2'b01) begin
                        i2c_scl_r <= 1'b1;
                    end
                    else if (i2c_clk_phase == 2'b11) begin
                        i2c_sda_r <= 1'b1;
                        // 提取温湿度数据
                        temp_raw   <= i2c_rx_buffer[47:32];
                        humi_raw   <= i2c_rx_buffer[23:8];
                        data_ready <= 1'b1;
                        i2c_state  <= I2C_IDLE;
                    end
                end
                default: i2c_state <= I2C_IDLE;
            endcase
        end
    end

    //------------------------------------------------------------------------
    // 寄存器写入
    //------------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            start_measure <= 1'b0;
        end
        else begin
            start_measure <= 1'b0;
            if (en && we && addr_offset == 4'h0) begin
                start_measure <= wdata[0];
            end
        end
    end

    //------------------------------------------------------------------------
    // 寄存器读出
    //------------------------------------------------------------------------
    always @(*) begin
        case (addr_offset)
            4'h0: rdata = {30'b0, i2c_busy, start_measure};
            4'h4: rdata = {16'b0, temp_raw};
            4'h8: rdata = {16'b0, humi_raw};
            4'hC: rdata = {30'b0, error_flag, data_ready};
            default: rdata = 32'b0;
        endcase
    end

endmodule

`endif // JYD_ENABLE_I2C_SENSOR
