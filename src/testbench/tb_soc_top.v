//============================================================================
// 文件名称: tb_soc_top.v
// 文件说明: SoC顶层仿真测试平台
//           验证完整SoC系统功能
// 作    者: 王哪跑
// 创建日期: 2026-03-03
// 版 本 号: v1.0
// 配置分支: 全阶段通用
//============================================================================

`include "../config/jyd_config.vh"

`timescale 1ns / 1ps

module tb_soc_top;

    //------------------------------------------------------------------------
    // 时钟与复位
    //------------------------------------------------------------------------
    reg  clk;
    reg  rst_n;

    localparam CLK_PERIOD = 20; // 50MHz
    initial clk = 0;
    always #(CLK_PERIOD/2) clk = ~clk;

    initial begin
        rst_n = 0;
        #(CLK_PERIOD * 10);
        rst_n = 1;
    end

    //------------------------------------------------------------------------
    // SoC端口连线
    //------------------------------------------------------------------------
    wire [7:0]  seg7_sel;
    wire [7:0]  seg7_data;
    wire [15:0] led;

`ifdef JYD_ENABLE_UART
    reg         uart_rxd;
    wire        uart_txd;
    initial uart_rxd = 1'b1; // UART空闲高电平
`endif

`ifdef JYD_ENABLE_I2C_SENSOR
    wire        i2c_scl;
    wire        i2c_sda;
    // I2C上拉
    pullup(i2c_sda);
`endif

`ifdef JYD_ENABLE_SPI_LCD
    wire        spi_sclk;
    wire        spi_mosi;
    wire        spi_cs_n;
    wire        spi_dc;
`endif

    //------------------------------------------------------------------------
    // SoC实例化
    //------------------------------------------------------------------------
    soc_top u_soc_top (
        .clk       (clk),
        .rst_n     (rst_n),
        .seg7_sel  (seg7_sel),
        .seg7_data (seg7_data),
        .led       (led)
`ifdef JYD_ENABLE_UART
        ,
        .uart_rxd  (uart_rxd),
        .uart_txd  (uart_txd)
`endif
`ifdef JYD_ENABLE_I2C_SENSOR
        ,
        .i2c_scl   (i2c_scl),
        .i2c_sda   (i2c_sda)
`endif
`ifdef JYD_ENABLE_SPI_LCD
        ,
        .spi_sclk  (spi_sclk),
        .spi_mosi  (spi_mosi),
        .spi_cs_n  (spi_cs_n),
        .spi_dc    (spi_dc)
`endif
    );

    //------------------------------------------------------------------------
    // 仿真控制
    //------------------------------------------------------------------------
    initial begin
        $display("========================================");
        $display(" JYD RISC-V SoC Testbench");
        $display("========================================");

        $dumpfile("soc_top_wave.vcd");
        $dumpvars(0, tb_soc_top);

        #(CLK_PERIOD * 200000);
        $display("\n[TIMEOUT] SoC simulation complete.");
        $display("LED: 0x%04X", led);
        $finish;
    end

    // 监视LED变化
    always @(led) begin
        $display("[%0t] LED changed: 0x%04X", $time, led);
    end

    // 监视数码管位选变化（仅在非扫描模式下有意义）
    // 注释掉以避免大量输出
    // always @(seg7_sel) begin
    //     $display("[%0t] SEG7 sel=%b data=%b", $time, seg7_sel, seg7_data);
    // end

`ifdef JYD_ENABLE_UART
    // UART发送监视（捕获UART输出的字符）
    reg [7:0] uart_rx_byte;
    reg [3:0] uart_rx_cnt;
    reg       uart_rx_busy;
    localparam UART_BIT_PERIOD = CLK_PERIOD * (SYS_CLK_FREQ / UART_BAUD_RATE);

    initial begin
        uart_rx_busy = 0;
        uart_rx_cnt  = 0;
    end

    always @(negedge uart_txd) begin
        if (!uart_rx_busy) begin
            uart_rx_busy = 1;
            #(UART_BIT_PERIOD / 2); // 采样点在位中间
            #(UART_BIT_PERIOD);     // 跳过起始位
            for (uart_rx_cnt = 0; uart_rx_cnt < 8; uart_rx_cnt = uart_rx_cnt + 1) begin
                uart_rx_byte[uart_rx_cnt] = uart_txd;
                #(UART_BIT_PERIOD);
            end
            $write("%c", uart_rx_byte); // 打印接收到的字符
            uart_rx_busy = 0;
        end
    end
`endif

endmodule
