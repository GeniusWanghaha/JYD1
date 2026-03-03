//============================================================================
// 文件名称: jyd_config.vh
// 文件说明: 竞业达杯 RISC-V CPU 全局配置文件
//           通过宏定义一键切换初赛/分赛区/总决赛配置
// 作    者: 王哪跑
// 创建日期: 2026-03-03
// 版 本 号: v1.0
// 配置分支: 通用（控制所有阶段）
//============================================================================

`ifndef JYD_CONFIG_VH
`define JYD_CONFIG_VH

//============================================================================
// 【核心配置】阶段选择 —— 取消注释其中一个来切换阶段
// JYD_STAGE_INITIAL  : 初赛达标版（单周期CPU，RV32I 37条指令）
// JYD_STAGE_DIVISION : 分赛区进阶版（5级流水线，RV32I+RV32M，分支预测）
// JYD_STAGE_FINAL    : 总决赛完整版（特权模式，RV32F，Cache，RT-Thread）
//============================================================================
`define JYD_STAGE_INITIAL
// `define JYD_STAGE_DIVISION
// `define JYD_STAGE_FINAL

//============================================================================
// 【自动派生配置】根据阶段自动启用/禁用功能模块
//============================================================================

// --- 分赛区及以上功能 ---
`ifdef JYD_STAGE_DIVISION
    `define JYD_ENABLE_PIPELINE        // 启用5级流水线
    `define JYD_ENABLE_HAZARD          // 启用冒险处理（前推+暂停）
    `define JYD_ENABLE_BPU             // 启用分支预测器
    `define JYD_ENABLE_RV32M           // 启用RV32M乘除法指令
    `define JYD_ENABLE_AHB_BUS         // 启用AHB-Lite总线
    `define JYD_ENABLE_CUSTOM_INSTR    // 启用定制指令扩展接口
`endif

// --- 总决赛功能 ---
`ifdef JYD_STAGE_FINAL
    `define JYD_ENABLE_PIPELINE        // 启用5级流水线
    `define JYD_ENABLE_HAZARD          // 启用冒险处理
    `define JYD_ENABLE_BPU             // 启用分支预测器
    `define JYD_ENABLE_RV32M           // 启用RV32M乘除法指令
    `define JYD_ENABLE_AHB_BUS         // 启用AHB-Lite总线
    `define JYD_ENABLE_CUSTOM_INSTR    // 启用定制指令扩展接口
    `define JYD_ENABLE_PRIVILEGE       // 启用Machine特权模式
    `define JYD_ENABLE_CSR             // 启用CSR寄存器
    `define JYD_ENABLE_EXCEPTION       // 启用异常/中断处理
    `define JYD_ENABLE_RV32F           // 启用RV32F单精度浮点
    `define JYD_ENABLE_CACHE           // 启用I-Cache/D-Cache
    `define JYD_ENABLE_UART            // 启用UART串口
    `define JYD_ENABLE_MTIMER          // 启用机器定时器
    `define JYD_ENABLE_PLIC            // 启用PLIC中断控制器
    `define JYD_ENABLE_I2C_SENSOR      // 启用I2C传感器驱动
    `define JYD_ENABLE_SPI_LCD         // 启用SPI LCD/OLED驱动
`endif

//============================================================================
// 【存储器配置】
//============================================================================
`ifdef JYD_STAGE_FINAL
    // 总决赛：扩容至256KB（满足RT-Thread需求）
    parameter IMEM_ADDR_WIDTH = 18;   // 256KB = 2^18
    parameter DMEM_ADDR_WIDTH = 18;   // 256KB = 2^18
`else
    // 初赛/分赛区：默认64KB
    parameter IMEM_ADDR_WIDTH = 16;   // 64KB = 2^16
    parameter DMEM_ADDR_WIDTH = 16;   // 64KB = 2^16
`endif

parameter IMEM_DEPTH = (1 << IMEM_ADDR_WIDTH) / 4; // 按字寻址深度
parameter DMEM_DEPTH = (1 << DMEM_ADDR_WIDTH) / 4; // 按字寻址深度

//============================================================================
// 【地址映射配置】
//============================================================================
parameter IMEM_BASE_ADDR  = 32'h0000_0000;  // 指令存储器基地址
parameter DMEM_BASE_ADDR  = 32'h8000_0000;  // 数据存储器基地址
parameter SEG7_BASE_ADDR  = 32'h9000_0000;  // 数码管+LED基地址
parameter UART_BASE_ADDR  = 32'hA000_0000;  // UART基地址（总决赛）
parameter TIMER_BASE_ADDR = 32'hB000_0000;  // 定时器基地址（总决赛）
parameter PLIC_BASE_ADDR  = 32'hC000_0000;  // PLIC基地址（总决赛）
parameter I2C_BASE_ADDR   = 32'hD000_0000;  // I2C基地址（总决赛附加题）
parameter SPI_BASE_ADDR   = 32'hE000_0000;  // SPI基地址（总决赛附加题）

//============================================================================
// 【缓存配置】（仅总决赛启用）
//============================================================================
`ifdef JYD_ENABLE_CACHE
    parameter CACHE_LINE_SIZE  = 32;   // Cache行大小（字节）
    parameter ICACHE_SIZE      = 8192; // I-Cache大小（字节），默认8KB
    parameter DCACHE_SIZE      = 8192; // D-Cache大小（字节），默认8KB
    parameter CACHE_WAYS       = 1;    // 默认直接映射（1路），可改为2（2路组相联）
    parameter ICACHE_SETS      = ICACHE_SIZE / (CACHE_LINE_SIZE * CACHE_WAYS);
    parameter DCACHE_SETS      = DCACHE_SIZE / (CACHE_LINE_SIZE * CACHE_WAYS);
`endif

//============================================================================
// 【UART配置】（仅总决赛启用）
//============================================================================
`ifdef JYD_ENABLE_UART
    parameter UART_BAUD_RATE   = 115200;
    parameter UART_CLK_FREQ    = 50_000_000; // 默认50MHz系统时钟
    parameter UART_DIV         = UART_CLK_FREQ / UART_BAUD_RATE;
`endif

//============================================================================
// 【分支预测器配置】（分赛区及以上启用）
//============================================================================
`ifdef JYD_ENABLE_BPU
    parameter BPU_TABLE_SIZE   = 256;  // BHT表项数
    parameter BPU_INDEX_WIDTH  = 8;    // log2(BPU_TABLE_SIZE)
`endif

//============================================================================
// 【定制指令配置】（分赛区及以上启用）
//============================================================================
`ifdef JYD_ENABLE_CUSTOM_INSTR
    // 定制指令操作码（使用RISC-V预留的custom-0空间）
    parameter CUSTOM_OPCODE_0  = 7'b00_010_11;  // custom-0 opcode
    parameter CUSTOM_OPCODE_1  = 7'b01_010_11;  // custom-1 opcode
`endif

//============================================================================
// 【系统时钟配置】
//============================================================================
parameter SYS_CLK_FREQ = 50_000_000; // 默认系统时钟频率50MHz

//============================================================================
// 【RV32I操作码定义】
//============================================================================
parameter OP_LUI     = 7'b0110111;
parameter OP_AUIPC   = 7'b0010111;
parameter OP_JAL     = 7'b1101111;
parameter OP_JALR    = 7'b1100111;
parameter OP_BRANCH  = 7'b1100011;
parameter OP_LOAD    = 7'b0000011;
parameter OP_STORE   = 7'b0100011;
parameter OP_IMM     = 7'b0010011;
parameter OP_REG     = 7'b0110011;
parameter OP_FENCE   = 7'b0001111;
parameter OP_SYSTEM  = 7'b1110011;

//============================================================================
// 【ALU操作码定义】
//============================================================================
parameter ALU_ADD  = 4'b0000;
parameter ALU_SUB  = 4'b0001;
parameter ALU_SLL  = 4'b0010;
parameter ALU_SLT  = 4'b0011;
parameter ALU_SLTU = 4'b0100;
parameter ALU_XOR  = 4'b0101;
parameter ALU_SRL  = 4'b0110;
parameter ALU_SRA  = 4'b0111;
parameter ALU_OR   = 4'b1000;
parameter ALU_AND  = 4'b1001;
// RV32M扩展
parameter ALU_MUL    = 4'b1010;
parameter ALU_MULH   = 4'b1011;
parameter ALU_DIV    = 4'b1100;
parameter ALU_REM    = 4'b1101;
// 定制指令
parameter ALU_CUSTOM = 4'b1110;

`endif // JYD_CONFIG_VH
