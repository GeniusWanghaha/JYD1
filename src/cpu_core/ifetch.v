//============================================================================
// 文件名称: ifetch.v
// 文件说明: 取指模块（Instruction Fetch）
//           从指令存储器中根据PC值取出指令
//           流水线模式下包含IF/ID流水线寄存器
// 作    者: 王哪跑
// 创建日期: 2026-03-03
// 版 本 号: v1.0
// 配置分支: 全阶段通用
//============================================================================

`include "../config/jyd_config.vh"

module ifetch (
    input  wire        clk,           // 系统时钟
    input  wire        rst_n,         // 异步复位（低有效）

    // --- PC接口 ---
    input  wire [31:0] pc,            // 当前PC值

    // --- 指令存储器接口 ---
    output wire [31:0] imem_addr,     // 指令存储器地址
    input  wire [31:0] imem_data,     // 指令存储器读出的指令

    // --- 流水线控制（分赛区/总决赛启用） ---
`ifdef JYD_ENABLE_PIPELINE
    input  wire        stall,         // 流水线暂停
    input  wire        flush,         // 流水线冲刷
`endif

    // --- 输出 ---
    output wire [31:0] instr_out,     // 输出的指令
    output wire [31:0] pc_out         // 输出的PC值（传递给后续流水段）
);

    //------------------------------------------------------------------------
    // 指令存储器地址生成
    // 将字节地址转换为字地址（去掉低2位）
    //------------------------------------------------------------------------
    assign imem_addr = pc;

    //------------------------------------------------------------------------
    // 单周期模式：直接输出指令和PC
    // 流水线模式：通过IF/ID寄存器缓存指令和PC
    //------------------------------------------------------------------------
`ifdef JYD_ENABLE_PIPELINE
    // === 流水线模式：IF/ID段间寄存器 ===
    reg [31:0] if_id_instr;
    reg [31:0] if_id_pc;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            if_id_instr <= 32'h0000_0013; // NOP: addi x0, x0, 0
            if_id_pc    <= IMEM_BASE_ADDR;
        end
        else if (flush) begin
            // 冲刷时插入NOP气泡
            if_id_instr <= 32'h0000_0013;
            if_id_pc    <= IMEM_BASE_ADDR;
        end
        else if (stall) begin
            // 暂停时保持不变
            if_id_instr <= if_id_instr;
            if_id_pc    <= if_id_pc;
        end
        else begin
            if_id_instr <= imem_data;
            if_id_pc    <= pc;
        end
    end

    assign instr_out = if_id_instr;
    assign pc_out    = if_id_pc;
`else
    // === 单周期模式：直接透传 ===
    assign instr_out = imem_data;
    assign pc_out    = pc;
`endif

endmodule
