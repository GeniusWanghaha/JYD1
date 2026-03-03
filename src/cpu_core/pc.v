//============================================================================
// 文件名称: pc.v
// 文件说明: 程序计数器模块（Program Counter）
//           支持顺序执行、分支跳转、异常返回等PC更新方式
// 作    者: 王哪跑
// 创建日期: 2026-03-03
// 版 本 号: v1.0
// 配置分支: 全阶段通用
//============================================================================

`include "../config/jyd_config.vh"

module pc (
    input  wire        clk,           // 系统时钟
    input  wire        rst_n,         // 异步复位（低有效）
    
    // --- 流水线控制信号（分赛区/总决赛启用） ---
`ifdef JYD_ENABLE_PIPELINE
    input  wire        stall,         // 流水线暂停信号（来自hazard模块）
    input  wire        flush,         // 流水线冲刷信号
`endif

    // --- 分支/跳转控制 ---
    input  wire        branch_taken,  // 分支跳转有效
    input  wire [31:0] branch_target, // 分支跳转目标地址

    // --- 异常/中断控制（总决赛启用） ---
`ifdef JYD_ENABLE_EXCEPTION
    input  wire        exception_en,  // 异常跳转使能
    input  wire [31:0] exception_addr,// 异常处理入口地址（来自mtvec）
    input  wire        mret_en,       // mret指令使能
    input  wire [31:0] mepc_val,      // mepc寄存器值（异常返回地址）
`endif

    // --- 分支预测（分赛区/总决赛启用） ---
`ifdef JYD_ENABLE_BPU
    input  wire        bpu_predict_taken,  // BPU预测跳转
    input  wire [31:0] bpu_predict_target, // BPU预测目标地址
    input  wire        bpu_mispredict,     // BPU预测错误
    input  wire [31:0] bpu_correct_pc,     // BPU修正后的正确PC
`endif

    // --- 输出 ---
    output reg  [31:0] pc_out,        // 当前PC值
    output wire [31:0] pc_next        // 下一个PC值（组合逻辑输出）
);

    //------------------------------------------------------------------------
    // 下一个PC值的计算逻辑（优先级从高到低）
    //------------------------------------------------------------------------
    reg [31:0] pc_next_r;

    always @(*) begin
        // 默认：PC + 4（顺序执行）
        pc_next_r = pc_out + 32'd4;

`ifdef JYD_ENABLE_EXCEPTION
        // 最高优先级：异常/中断跳转
        if (exception_en) begin
            pc_next_r = exception_addr;
        end
        // 次高优先级：mret异常返回
        else if (mret_en) begin
            pc_next_r = mepc_val;
        end
        else
`endif

`ifdef JYD_ENABLE_BPU
        // 分支预测错误修正（优先级高于正常分支）
        if (bpu_mispredict) begin
            pc_next_r = bpu_correct_pc;
        end
        // 分支预测跳转
        else if (bpu_predict_taken) begin
            pc_next_r = bpu_predict_target;
        end
        else
`endif
        // 正常分支/跳转
        if (branch_taken) begin
            pc_next_r = branch_target;
        end
    end

    assign pc_next = pc_next_r;

    //------------------------------------------------------------------------
    // PC寄存器更新
    //------------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            // 复位时PC指向指令存储器基地址
            pc_out <= IMEM_BASE_ADDR;
        end
`ifdef JYD_ENABLE_PIPELINE
        else if (stall) begin
            // 流水线暂停时保持PC不变
            pc_out <= pc_out;
        end
`endif
        else begin
            pc_out <= pc_next;
        end
    end

endmodule
