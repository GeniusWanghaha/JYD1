//============================================================================
// 文件名称: ahb_lite_decoder.v
// 文件说明: AHB-Lite总线地址译码器
//           提供地址空间划分和从机选择信号
// 作    者: 王哪跑
// 创建日期: 2026-03-03
// 版 本 号: v1.0
// 配置分支: 分赛区/总决赛（JYD_ENABLE_AHB_BUS）
//============================================================================

`include "../../config/jyd_config.vh"

`ifdef JYD_ENABLE_AHB_BUS

module ahb_lite_decoder (
    input  wire [31:0] addr,          // 地址输入

    // --- 从机选择信号 ---
    output wire        sel_imem,      // 选择指令存储器
    output wire        sel_dmem,      // 选择数据存储器
    output wire        sel_seg7,      // 选择数码管+LED
    output wire        sel_uart,      // 选择UART
    output wire        sel_timer,     // 选择定时器
    output wire        sel_plic,      // 选择PLIC
    output wire        sel_i2c,       // 选择I2C
    output wire        sel_spi,       // 选择SPI
    output wire        sel_none       // 无效地址空间
);

    //------------------------------------------------------------------------
    // 地址空间划分（基于高4位快速译码）
    //------------------------------------------------------------------------
    assign sel_imem  = (addr[31:28] == 4'h0); // 0x0xxx_xxxx: IMEM
    assign sel_dmem  = (addr[31:28] == 4'h8); // 0x8xxx_xxxx: DMEM
    assign sel_seg7  = (addr[31:28] == 4'h9); // 0x9xxx_xxxx: SEG7+LED
    assign sel_uart  = (addr[31:28] == 4'hA); // 0xAxxx_xxxx: UART
    assign sel_timer = (addr[31:28] == 4'hB); // 0xBxxx_xxxx: Timer
    assign sel_plic  = (addr[31:28] == 4'hC); // 0xCxxx_xxxx: PLIC
    assign sel_i2c   = (addr[31:28] == 4'hD); // 0xDxxx_xxxx: I2C
    assign sel_spi   = (addr[31:28] == 4'hE); // 0xExxx_xxxx: SPI

    // 无效地址空间检测
    assign sel_none  = ~(sel_imem | sel_dmem | sel_seg7 | sel_uart |
                         sel_timer | sel_plic | sel_i2c | sel_spi);

endmodule

`endif // JYD_ENABLE_AHB_BUS
