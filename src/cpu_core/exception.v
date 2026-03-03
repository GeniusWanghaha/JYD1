//============================================================================
// 文件名称: exception.v
// 文件说明: 异常/中断处理模块（Exception & Interrupt Handler）
//           处理非法指令异常、访存异常、ecall/ebreak异常
//           处理外部中断、定时器中断、软件中断
// 作    者: 王哪跑
// 创建日期: 2026-03-03
// 版 本 号: v1.0
// 配置分支: 总决赛（JYD_ENABLE_EXCEPTION）
//============================================================================

`include "../config/jyd_config.vh"

`ifdef JYD_ENABLE_EXCEPTION

module exception (
    input  wire        clk,               // 系统时钟
    input  wire        rst_n,             // 异步复位（低有效）

    // --- 指令信息 ---
    input  wire [31:0] current_pc,        // 当前指令PC
    input  wire [31:0] current_instr,     // 当前指令

    // --- 异常源 ---
    input  wire        is_ecall,          // ECALL指令
    input  wire        is_ebreak,         // EBREAK指令
    input  wire        illegal_instr,     // 非法指令
    input  wire        load_misalign,     // 加载地址未对齐
    input  wire        store_misalign,    // 存储地址未对齐
    input  wire [31:0] fault_addr,        // 异常地址

    // --- 中断源 ---
    input  wire        ext_irq,           // 外部中断请求
    input  wire        timer_irq,         // 定时器中断请求
    input  wire        sw_irq,            // 软件中断请求

    // --- CSR状态 ---
    input  wire        global_irq_en,     // mstatus.MIE 全局中断使能
    input  wire        ext_irq_en,        // mie.MEIE 外部中断使能
    input  wire        timer_irq_en,      // mie.MTIE 定时器中断使能
    input  wire        sw_irq_en,         // mie.MSIE 软件中断使能
    input  wire [31:0] mtvec_val,         // mtvec 异常入口地址

    // --- 输出 ---
    output reg         exception_en,      // 异常/中断发生（触发流水线冲刷+PC跳转）
    output reg  [31:0] exception_addr,    // 异常处理入口地址
    output reg  [31:0] exception_cause,   // 异常原因码（写入mcause）
    output reg  [31:0] exception_pc,      // 异常发生时的PC（写入mepc）
    output reg  [31:0] exception_val      // 异常附加值（写入mtval）
);

    //------------------------------------------------------------------------
    // RISC-V异常原因码定义（mcause值）
    //------------------------------------------------------------------------
    // 异常（同步，最高位为0）
    localparam CAUSE_INSTR_MISALIGN  = 32'h0000_0000;  // 指令地址未对齐
    localparam CAUSE_ILLEGAL_INSTR   = 32'h0000_0002;  // 非法指令
    localparam CAUSE_EBREAK          = 32'h0000_0003;  // 断点
    localparam CAUSE_LOAD_MISALIGN   = 32'h0000_0004;  // 加载地址未对齐
    localparam CAUSE_STORE_MISALIGN  = 32'h0000_0006;  // 存储地址未对齐
    localparam CAUSE_ECALL_M         = 32'h0000_000B;  // Machine模式环境调用

    // 中断（异步，最高位为1）
    localparam CAUSE_SW_IRQ          = 32'h8000_0003;  // 软件中断
    localparam CAUSE_TIMER_IRQ       = 32'h8000_0007;  // 定时器中断
    localparam CAUSE_EXT_IRQ         = 32'h8000_000B;  // 外部中断

    //------------------------------------------------------------------------
    // 中断使能判断
    //------------------------------------------------------------------------
    wire ext_irq_valid   = ext_irq   && global_irq_en && ext_irq_en;
    wire timer_irq_valid = timer_irq && global_irq_en && timer_irq_en;
    wire sw_irq_valid    = sw_irq    && global_irq_en && sw_irq_en;

    //------------------------------------------------------------------------
    // 异常/中断优先级仲裁
    // 优先级（从高到低）：
    //   外部中断 > 定时器中断 > 软件中断 > 
    //   非法指令 > 地址未对齐 > ecall > ebreak
    //------------------------------------------------------------------------
    always @(*) begin
        // 默认：无异常
        exception_en    = 1'b0;
        exception_addr  = mtvec_val;
        exception_cause = 32'b0;
        exception_pc    = current_pc;
        exception_val   = 32'b0;

        // --- 中断仲裁（优先级最高） ---
        if (ext_irq_valid) begin
            exception_en    = 1'b1;
            exception_cause = CAUSE_EXT_IRQ;
            exception_pc    = current_pc;
        end
        else if (timer_irq_valid) begin
            exception_en    = 1'b1;
            exception_cause = CAUSE_TIMER_IRQ;
            exception_pc    = current_pc;
        end
        else if (sw_irq_valid) begin
            exception_en    = 1'b1;
            exception_cause = CAUSE_SW_IRQ;
            exception_pc    = current_pc;
        end
        // --- 异常仲裁 ---
        else if (illegal_instr) begin
            exception_en    = 1'b1;
            exception_cause = CAUSE_ILLEGAL_INSTR;
            exception_val   = current_instr; // mtval存非法指令编码
        end
        else if (load_misalign) begin
            exception_en    = 1'b1;
            exception_cause = CAUSE_LOAD_MISALIGN;
            exception_val   = fault_addr;
        end
        else if (store_misalign) begin
            exception_en    = 1'b1;
            exception_cause = CAUSE_STORE_MISALIGN;
            exception_val   = fault_addr;
        end
        else if (is_ecall) begin
            exception_en    = 1'b1;
            exception_cause = CAUSE_ECALL_M;
        end
        else if (is_ebreak) begin
            exception_en    = 1'b1;
            exception_cause = CAUSE_EBREAK;
        end

        // 异常入口地址计算（支持向量模式和直接模式）
        if (exception_en) begin
            if (mtvec_val[1:0] == 2'b01 && exception_cause[31]) begin
                // 向量模式（Vectored）：中断用 base + 4*cause
                exception_addr = {mtvec_val[31:2], 2'b00} + {exception_cause[29:0], 2'b00};
            end
            else begin
                // 直接模式（Direct）：所有异常/中断跳转到同一入口
                exception_addr = {mtvec_val[31:2], 2'b00};
            end
        end
    end

endmodule

`endif // JYD_ENABLE_EXCEPTION
