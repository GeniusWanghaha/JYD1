//============================================================================
// 文件名称: soc_top.v
// 文件说明: SoC顶层集成模块
//           集成CPU核、存储器、总线、外设等所有模块
//           提供FPGA顶层端口接口
// 作    者: 王哪跑
// 创建日期: 2026-03-03
// 版 本 号: v1.0
// 配置分支: 全阶段通用
//============================================================================

`include "../config/jyd_config.vh"

module soc_top (
    input  wire        clk,           // 系统时钟
    input  wire        rst_n,         // 异步复位（低有效，连接按键）

    // --- 数码管+LED接口 ---
    output wire [7:0]  seg7_sel,      // 数码管位选
    output wire [7:0]  seg7_data,     // 数码管段选
    output wire [15:0] led            // LED输出

`ifdef JYD_ENABLE_UART
    ,
    // --- UART接口 ---
    input  wire        uart_rxd,
    output wire        uart_txd
`endif

`ifdef JYD_ENABLE_I2C_SENSOR
    ,
    // --- I2C接口 ---
    output wire        i2c_scl,
    inout  wire        i2c_sda
`endif

`ifdef JYD_ENABLE_SPI_LCD
    ,
    // --- SPI接口 ---
    output wire        spi_sclk,
    output wire        spi_mosi,
    output wire        spi_cs_n,
    output wire        spi_dc
`endif
);

    //========================================================================
    // 内部连线
    //========================================================================
    // CPU ↔ IMEM
    wire [31:0] cpu_imem_addr;
    wire [31:0] imem_rdata;

    // CPU ↔ 外设总线
    wire [31:0] cpu_dmem_addr;
    wire [31:0] cpu_dmem_wdata;
    wire [3:0]  cpu_dmem_we;
    wire        cpu_dmem_en;
    wire [31:0] dmem_rdata;

    wire [31:0] cpu_periph_addr;
    wire [31:0] cpu_periph_wdata;
    wire        cpu_periph_we;
    wire        cpu_periph_en;
    wire [31:0] periph_rdata;

    // 外设读数据汇总
    wire [31:0] seg7_rdata;
`ifdef JYD_ENABLE_UART
    wire [31:0] uart_rdata;
    wire        uart_irq_w;
`endif
`ifdef JYD_ENABLE_MTIMER
    wire [31:0] timer_rdata;
    wire        timer_irq_w;
`endif
`ifdef JYD_ENABLE_PLIC
    wire [31:0] plic_rdata;
    wire        ext_irq_w;
`endif
`ifdef JYD_ENABLE_I2C_SENSOR
    wire [31:0] i2c_rdata;
`endif
`ifdef JYD_ENABLE_SPI_LCD
    wire [31:0] spi_rdata;
`endif

    //========================================================================
    // 外设地址译码与读数据多路选择（初赛简单版本）
    //========================================================================
    // 判断外设访问目标
    wire sel_seg7_periph  = (cpu_periph_addr[31:28] == 4'h9);
`ifdef JYD_ENABLE_UART
    wire sel_uart_periph  = (cpu_periph_addr[31:28] == 4'hA);
`endif
`ifdef JYD_ENABLE_MTIMER
    wire sel_timer_periph = (cpu_periph_addr[31:28] == 4'hB);
`endif
`ifdef JYD_ENABLE_PLIC
    wire sel_plic_periph  = (cpu_periph_addr[31:28] == 4'hC);
`endif
`ifdef JYD_ENABLE_I2C_SENSOR
    wire sel_i2c_periph   = (cpu_periph_addr[31:28] == 4'hD);
`endif
`ifdef JYD_ENABLE_SPI_LCD
    wire sel_spi_periph   = (cpu_periph_addr[31:28] == 4'hE);
`endif

    // 外设读数据多路选择
    reg [31:0] periph_rdata_mux;
    always @(*) begin
        periph_rdata_mux = 32'b0;
        if (sel_seg7_periph)
            periph_rdata_mux = seg7_rdata;
`ifdef JYD_ENABLE_UART
        else if (sel_uart_periph)
            periph_rdata_mux = uart_rdata;
`endif
`ifdef JYD_ENABLE_MTIMER
        else if (sel_timer_periph)
            periph_rdata_mux = timer_rdata;
`endif
`ifdef JYD_ENABLE_PLIC
        else if (sel_plic_periph)
            periph_rdata_mux = plic_rdata;
`endif
`ifdef JYD_ENABLE_I2C_SENSOR
        else if (sel_i2c_periph)
            periph_rdata_mux = i2c_rdata;
`endif
`ifdef JYD_ENABLE_SPI_LCD
        else if (sel_spi_periph)
            periph_rdata_mux = spi_rdata;
`endif
    end
    assign periph_rdata = periph_rdata_mux;

    //========================================================================
    // 中断信号汇总
    //========================================================================
`ifdef JYD_ENABLE_EXCEPTION
    wire ext_irq_cpu;
    wire timer_irq_cpu;
    wire sw_irq_cpu;

    `ifdef JYD_ENABLE_PLIC
        assign ext_irq_cpu = ext_irq_w;
    `else
        assign ext_irq_cpu = 1'b0;
    `endif

    `ifdef JYD_ENABLE_MTIMER
        assign timer_irq_cpu = timer_irq_w;
    `else
        assign timer_irq_cpu = 1'b0;
    `endif
    
    assign sw_irq_cpu = 1'b0; // 软件中断暂不使用
`endif

    //========================================================================
    // CPU核实例化
    //========================================================================
    cpu_top u_cpu (
        .clk          (clk),
        .rst_n        (rst_n),
        .imem_addr    (cpu_imem_addr),
        .imem_data    (imem_rdata),
        .dmem_addr    (cpu_dmem_addr),
        .dmem_wdata   (cpu_dmem_wdata),
        .dmem_we      (cpu_dmem_we),
        .dmem_en      (cpu_dmem_en),
        .dmem_rdata   (dmem_rdata),
        .periph_addr  (cpu_periph_addr),
        .periph_wdata (cpu_periph_wdata),
        .periph_we    (cpu_periph_we),
        .periph_en    (cpu_periph_en),
        .periph_rdata (periph_rdata)
`ifdef JYD_ENABLE_EXCEPTION
        ,
        .ext_irq      (ext_irq_cpu),
        .timer_irq    (timer_irq_cpu),
        .sw_irq       (sw_irq_cpu)
`endif
    );

    //========================================================================
    // 指令存储器实例化
    //========================================================================
    imem u_imem (
        .clk   (clk),
        .addr  (cpu_imem_addr),
        .rdata (imem_rdata)
    );

    //========================================================================
    // 数据存储器实例化
    //========================================================================
    dmem u_dmem (
        .clk   (clk),
        .en    (cpu_dmem_en),
        .we    (cpu_dmem_we),
        .addr  (cpu_dmem_addr),
        .wdata (cpu_dmem_wdata),
        .rdata (dmem_rdata)
    );

    //========================================================================
    // 数码管+LED外设实例化
    //========================================================================
    seg7_led u_seg7_led (
        .clk       (clk),
        .rst_n     (rst_n),
        .addr      (cpu_periph_addr),
        .wdata     (cpu_periph_wdata),
        .we        (cpu_periph_we & sel_seg7_periph),
        .en        (cpu_periph_en & sel_seg7_periph),
        .rdata     (seg7_rdata),
        .seg7_sel  (seg7_sel),
        .seg7_data (seg7_data),
        .led       (led)
    );

    //========================================================================
    // 条件编译外设实例化
    //========================================================================

`ifdef JYD_ENABLE_UART
    uart u_uart (
        .clk       (clk),
        .rst_n     (rst_n),
        .addr      (cpu_periph_addr),
        .wdata     (cpu_periph_wdata),
        .we        (cpu_periph_we & sel_uart_periph),
        .en        (cpu_periph_en & sel_uart_periph),
        .rdata     (uart_rdata),
        .uart_rxd  (uart_rxd),
        .uart_txd  (uart_txd),
        .uart_irq  (uart_irq_w)
    );
`endif

`ifdef JYD_ENABLE_MTIMER
    mtimer u_mtimer (
        .clk       (clk),
        .rst_n     (rst_n),
        .addr      (cpu_periph_addr),
        .wdata     (cpu_periph_wdata),
        .we        (cpu_periph_we & sel_timer_periph),
        .en        (cpu_periph_en & sel_timer_periph),
        .rdata     (timer_rdata),
        .timer_irq (timer_irq_w)
    );
`endif

`ifdef JYD_ENABLE_PLIC
    plic u_plic (
        .clk         (clk),
        .rst_n       (rst_n),
        .addr        (cpu_periph_addr),
        .wdata       (cpu_periph_wdata),
        .we          (cpu_periph_we & sel_plic_periph),
        .en          (cpu_periph_en & sel_plic_periph),
        .rdata       (plic_rdata),
        .irq_sources ({6'b0,
`ifdef JYD_ENABLE_UART
                        uart_irq_w,
`else
                        1'b0,
`endif
                        1'b0}),
        .ext_irq     (ext_irq_w)
    );
`endif

`ifdef JYD_ENABLE_I2C_SENSOR
    sensor_i2c u_sensor_i2c (
        .clk     (clk),
        .rst_n   (rst_n),
        .addr    (cpu_periph_addr),
        .wdata   (cpu_periph_wdata),
        .we      (cpu_periph_we & sel_i2c_periph),
        .en      (cpu_periph_en & sel_i2c_periph),
        .rdata   (i2c_rdata),
        .i2c_scl (i2c_scl),
        .i2c_sda (i2c_sda)
    );
`endif

`ifdef JYD_ENABLE_SPI_LCD
    lcd_spi u_lcd_spi (
        .clk      (clk),
        .rst_n    (rst_n),
        .addr     (cpu_periph_addr),
        .wdata    (cpu_periph_wdata),
        .we       (cpu_periph_we & sel_spi_periph),
        .en       (cpu_periph_en & sel_spi_periph),
        .rdata    (spi_rdata),
        .spi_sclk (spi_sclk),
        .spi_mosi (spi_mosi),
        .spi_cs_n (spi_cs_n),
        .spi_dc   (spi_dc)
    );
`endif

endmodule
