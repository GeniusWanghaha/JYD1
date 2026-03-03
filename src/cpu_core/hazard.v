//============================================================================
// 文件名称: hazard.v
// 文件说明: 冒险处理模块（Hazard Detection & Forwarding）
//           处理5级流水线中的数据冒险和控制冒险
//           数据冒险：前推技术 + 必要的流水线暂停
//           控制冒险：冲刷机制
// 作    者: 王哪跑
// 创建日期: 2026-03-03
// 版 本 号: v1.0
// 配置分支: 分赛区/总决赛（JYD_ENABLE_HAZARD）
//============================================================================

`include "../config/jyd_config.vh"

`ifdef JYD_ENABLE_HAZARD

module hazard (
    // --- ID阶段寄存器地址 ---
    input  wire [4:0]  id_rs1_addr,       // ID阶段源寄存器1地址
    input  wire [4:0]  id_rs2_addr,       // ID阶段源寄存器2地址

    // --- EX阶段信号 ---
    input  wire [4:0]  ex_rd_addr,        // EX阶段目的寄存器地址
    input  wire        ex_reg_write,      // EX阶段寄存器写使能
    input  wire        ex_mem_read,       // EX阶段存储器读使能（用于检测load-use冒险）
    input  wire [31:0] ex_alu_result,     // EX阶段ALU结果（用于前推）

    // --- MEM阶段信号 ---
    input  wire [4:0]  mem_rd_addr,       // MEM阶段目的寄存器地址
    input  wire        mem_reg_write,     // MEM阶段寄存器写使能
    input  wire [31:0] mem_alu_result,    // MEM阶段ALU结果（用于前推）
    input  wire [31:0] mem_mem_data,      // MEM阶段存储器读出数据（用于前推）
    input  wire [1:0]  mem_wb_sel,        // MEM阶段写回选择

    // --- WB阶段信号 ---
    input  wire [4:0]  wb_rd_addr,        // WB阶段目的寄存器地址
    input  wire        wb_reg_write,      // WB阶段寄存器写使能
    input  wire [31:0] wb_rd_data,        // WB阶段写回数据（用于前推）

    // --- 分支控制信号 ---
    input  wire        branch_taken,      // 分支跳转成立

`ifdef JYD_ENABLE_BPU
    input  wire        bpu_mispredict,    // 分支预测错误
`endif

    // --- 输出：前推选择 ---
    output reg  [1:0]  fwd_a_sel,         // rs1前推选择（00=原始, 01=EX前推, 10=MEM前推, 11=WB前推）
    output reg  [1:0]  fwd_b_sel,         // rs2前推选择

    // --- 输出：流水线控制 ---
    output wire        stall_if,          // IF阶段暂停
    output wire        stall_id,          // ID阶段暂停
    output wire        stall_ex,          // EX阶段暂停（一般不暂停）
    output wire        flush_if,          // IF阶段冲刷
    output wire        flush_id,          // ID阶段冲刷
    output wire        flush_ex           // EX阶段冲刷
);

    //------------------------------------------------------------------------
    // 数据前推逻辑（Forwarding）
    // 优先级：EX阶段 > MEM阶段 > WB阶段（最新的数据优先）
    //------------------------------------------------------------------------
    
    // rs1前推选择
    always @(*) begin
        if (ex_reg_write && (ex_rd_addr != 5'b0) && (ex_rd_addr == id_rs1_addr)) begin
            // EX阶段前推（EX→ID）：上一条指令的ALU结果
            fwd_a_sel = 2'b01;
        end
        else if (mem_reg_write && (mem_rd_addr != 5'b0) && (mem_rd_addr == id_rs1_addr)) begin
            // MEM阶段前推（MEM→ID）：上上条指令的结果
            fwd_a_sel = 2'b10;
        end
        else if (wb_reg_write && (wb_rd_addr != 5'b0) && (wb_rd_addr == id_rs1_addr)) begin
            // WB阶段前推（WB→ID）
            fwd_a_sel = 2'b11;
        end
        else begin
            // 无冒险，使用寄存器堆原始值
            fwd_a_sel = 2'b00;
        end
    end

    // rs2前推选择
    always @(*) begin
        if (ex_reg_write && (ex_rd_addr != 5'b0) && (ex_rd_addr == id_rs2_addr)) begin
            fwd_b_sel = 2'b01;
        end
        else if (mem_reg_write && (mem_rd_addr != 5'b0) && (mem_rd_addr == id_rs2_addr)) begin
            fwd_b_sel = 2'b10;
        end
        else if (wb_reg_write && (wb_rd_addr != 5'b0) && (wb_rd_addr == id_rs2_addr)) begin
            fwd_b_sel = 2'b11;
        end
        else begin
            fwd_b_sel = 2'b00;
        end
    end

    //------------------------------------------------------------------------
    // Load-Use冒险检测（需要暂停一个周期）
    // 当EX阶段是LOAD指令，且其目的寄存器是ID阶段的源寄存器时
    // 必须暂停流水线一个周期，因为LOAD数据在MEM阶段才可用
    //------------------------------------------------------------------------
    wire load_use_hazard = ex_mem_read && (ex_rd_addr != 5'b0) &&
                           ((ex_rd_addr == id_rs1_addr) || (ex_rd_addr == id_rs2_addr));

    //------------------------------------------------------------------------
    // 控制冒险处理
    //------------------------------------------------------------------------
    wire control_hazard = branch_taken
`ifdef JYD_ENABLE_BPU
                          || bpu_mispredict
`endif
                          ;

    //------------------------------------------------------------------------
    // 流水线控制信号生成
    //------------------------------------------------------------------------
    // Load-use冒险：暂停IF和ID，冲刷EX（插入气泡）
    assign stall_if = load_use_hazard;
    assign stall_id = load_use_hazard;
    assign stall_ex = 1'b0;

    // 控制冒险：冲刷IF和ID（清除错误路径的指令）
    assign flush_if = 1'b0;  // IF本身不需要冲刷，PC会更新
    assign flush_id = control_hazard;
    assign flush_ex = control_hazard || load_use_hazard;

endmodule

`endif // JYD_ENABLE_HAZARD
