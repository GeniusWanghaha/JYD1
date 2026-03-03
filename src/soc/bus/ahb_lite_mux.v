//============================================================================
// 文件名称: ahb_lite_mux.v
// 文件说明: AHB-Lite总线多路复用器
//           支持多外设挂载，根据地址译码选择目标外设
// 作    者: 王哪跑
// 创建日期: 2026-03-03
// 版 本 号: v1.0
// 配置分支: 分赛区/总决赛（JYD_ENABLE_AHB_BUS）
//============================================================================

`include "../../config/jyd_config.vh"

`ifdef JYD_ENABLE_AHB_BUS

module ahb_lite_mux (
    input  wire        clk,
    input  wire        rst_n,

    // --- CPU主机接口 ---
    input  wire [31:0] cpu_addr,      // CPU地址
    input  wire [31:0] cpu_wdata,     // CPU写数据
    input  wire        cpu_we,        // CPU写使能
    input  wire        cpu_en,        // CPU请求使能
    output reg  [31:0] cpu_rdata,     // CPU读数据

    // --- 从机0: DMEM ---
    output wire [31:0] s0_addr,
    output wire [31:0] s0_wdata,
    output wire        s0_we,
    output wire        s0_en,
    input  wire [31:0] s0_rdata,

    // --- 从机1: SEG7+LED ---
    output wire [31:0] s1_addr,
    output wire [31:0] s1_wdata,
    output wire        s1_we,
    output wire        s1_en,
    input  wire [31:0] s1_rdata

`ifdef JYD_ENABLE_UART
    ,
    // --- 从机2: UART ---
    output wire [31:0] s2_addr,
    output wire [31:0] s2_wdata,
    output wire        s2_we,
    output wire        s2_en,
    input  wire [31:0] s2_rdata
`endif

`ifdef JYD_ENABLE_MTIMER
    ,
    // --- 从机3: MTIMER ---
    output wire [31:0] s3_addr,
    output wire [31:0] s3_wdata,
    output wire        s3_we,
    output wire        s3_en,
    input  wire [31:0] s3_rdata
`endif

`ifdef JYD_ENABLE_PLIC
    ,
    // --- 从机4: PLIC ---
    output wire [31:0] s4_addr,
    output wire [31:0] s4_wdata,
    output wire        s4_we,
    output wire        s4_en,
    input  wire [31:0] s4_rdata
`endif

`ifdef JYD_ENABLE_I2C_SENSOR
    ,
    // --- 从机5: I2C传感器 ---
    output wire [31:0] s5_addr,
    output wire [31:0] s5_wdata,
    output wire        s5_we,
    output wire        s5_en,
    input  wire [31:0] s5_rdata
`endif

`ifdef JYD_ENABLE_SPI_LCD
    ,
    // --- 从机6: SPI LCD ---
    output wire [31:0] s6_addr,
    output wire [31:0] s6_wdata,
    output wire        s6_we,
    output wire        s6_en,
    input  wire [31:0] s6_rdata
`endif
);

    //------------------------------------------------------------------------
    // 地址译码：根据地址高位选择从机
    //------------------------------------------------------------------------
    wire sel_dmem   = (cpu_addr[31:28] == 4'h8); // 0x8xxx_xxxx
    wire sel_seg7   = (cpu_addr[31:28] == 4'h9); // 0x9xxx_xxxx
`ifdef JYD_ENABLE_UART
    wire sel_uart   = (cpu_addr[31:28] == 4'hA); // 0xAxxx_xxxx
`endif
`ifdef JYD_ENABLE_MTIMER
    wire sel_timer  = (cpu_addr[31:28] == 4'hB); // 0xBxxx_xxxx
`endif
`ifdef JYD_ENABLE_PLIC
    wire sel_plic   = (cpu_addr[31:28] == 4'hC); // 0xCxxx_xxxx
`endif
`ifdef JYD_ENABLE_I2C_SENSOR
    wire sel_i2c    = (cpu_addr[31:28] == 4'hD); // 0xDxxx_xxxx
`endif
`ifdef JYD_ENABLE_SPI_LCD
    wire sel_spi    = (cpu_addr[31:28] == 4'hE); // 0xExxx_xxxx
`endif

    //------------------------------------------------------------------------
    // 地址/数据/控制信号分发（所有从机共享地址和数据总线）
    //------------------------------------------------------------------------
    assign s0_addr  = cpu_addr;
    assign s0_wdata = cpu_wdata;
    assign s0_we    = cpu_we & sel_dmem;
    assign s0_en    = cpu_en & sel_dmem;

    assign s1_addr  = cpu_addr;
    assign s1_wdata = cpu_wdata;
    assign s1_we    = cpu_we & sel_seg7;
    assign s1_en    = cpu_en & sel_seg7;

`ifdef JYD_ENABLE_UART
    assign s2_addr  = cpu_addr;
    assign s2_wdata = cpu_wdata;
    assign s2_we    = cpu_we & sel_uart;
    assign s2_en    = cpu_en & sel_uart;
`endif

`ifdef JYD_ENABLE_MTIMER
    assign s3_addr  = cpu_addr;
    assign s3_wdata = cpu_wdata;
    assign s3_we    = cpu_we & sel_timer;
    assign s3_en    = cpu_en & sel_timer;
`endif

`ifdef JYD_ENABLE_PLIC
    assign s4_addr  = cpu_addr;
    assign s4_wdata = cpu_wdata;
    assign s4_we    = cpu_we & sel_plic;
    assign s4_en    = cpu_en & sel_plic;
`endif

`ifdef JYD_ENABLE_I2C_SENSOR
    assign s5_addr  = cpu_addr;
    assign s5_wdata = cpu_wdata;
    assign s5_we    = cpu_we & sel_i2c;
    assign s5_en    = cpu_en & sel_i2c;
`endif

`ifdef JYD_ENABLE_SPI_LCD
    assign s6_addr  = cpu_addr;
    assign s6_wdata = cpu_wdata;
    assign s6_we    = cpu_we & sel_spi;
    assign s6_en    = cpu_en & sel_spi;
`endif

    //------------------------------------------------------------------------
    // 读数据多路选择器
    //------------------------------------------------------------------------
    always @(*) begin
        if (sel_dmem)
            cpu_rdata = s0_rdata;
        else if (sel_seg7)
            cpu_rdata = s1_rdata;
`ifdef JYD_ENABLE_UART
        else if (sel_uart)
            cpu_rdata = s2_rdata;
`endif
`ifdef JYD_ENABLE_MTIMER
        else if (sel_timer)
            cpu_rdata = s3_rdata;
`endif
`ifdef JYD_ENABLE_PLIC
        else if (sel_plic)
            cpu_rdata = s4_rdata;
`endif
`ifdef JYD_ENABLE_I2C_SENSOR
        else if (sel_i2c)
            cpu_rdata = s5_rdata;
`endif
`ifdef JYD_ENABLE_SPI_LCD
        else if (sel_spi)
            cpu_rdata = s6_rdata;
`endif
        else
            cpu_rdata = 32'b0;
    end

endmodule

`endif // JYD_ENABLE_AHB_BUS
