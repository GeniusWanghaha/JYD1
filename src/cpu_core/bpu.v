//============================================================================
// 文件名称: bpu.v
// 文件说明: 分支预测器（Branch Prediction Unit）
//           采用两位饱和计数器动态分支预测方案
//           包含分支历史表（BHT）和分支目标缓冲器（BTB）
// 作    者: 王哪跑
// 创建日期: 2026-03-03
// 版 本 号: v1.0
// 配置分支: 分赛区/总决赛（JYD_ENABLE_BPU）
//============================================================================

`include "../config/jyd_config.vh"

`ifdef JYD_ENABLE_BPU

module bpu (
    input  wire        clk,               // 系统时钟
    input  wire        rst_n,             // 异步复位（低有效）

    // --- 取指阶段查询接口 ---
    input  wire [31:0] if_pc,             // IF阶段当前PC（用于查询预测）
    output wire        predict_taken,     // 预测结果：是否跳转
    output wire [31:0] predict_target,    // 预测目标地址

    // --- 执行阶段更新接口 ---
    input  wire        ex_branch_valid,   // EX阶段有分支指令需要更新
    input  wire [31:0] ex_branch_pc,      // EX阶段分支指令PC
    input  wire        ex_branch_taken,   // EX阶段分支实际是否跳转
    input  wire [31:0] ex_branch_target,  // EX阶段分支实际目标地址

    // --- 预测错误输出 ---
    output wire        mispredict,        // 预测错误标志
    output wire [31:0] correct_pc         // 修正后的正确PC
);

    //------------------------------------------------------------------------
    // 两位饱和计数器状态定义
    // 00: 强不跳转(Strongly Not Taken)
    // 01: 弱不跳转(Weakly Not Taken)
    // 10: 弱跳转(Weakly Taken)
    // 11: 强跳转(Strongly Taken)
    //------------------------------------------------------------------------
    localparam SNT = 2'b00;  // 强不跳转
    localparam WNT = 2'b01;  // 弱不跳转
    localparam WT  = 2'b10;  // 弱跳转
    localparam ST  = 2'b11;  // 强跳转

    //------------------------------------------------------------------------
    // 分支历史表（BHT）—— 两位饱和计数器数组
    //------------------------------------------------------------------------
    reg [1:0] bht [0:BPU_TABLE_SIZE-1];

    //------------------------------------------------------------------------
    // 分支目标缓冲器（BTB）—— 存储分支目标地址
    //------------------------------------------------------------------------
    reg [31:0] btb_target [0:BPU_TABLE_SIZE-1];
    reg        btb_valid  [0:BPU_TABLE_SIZE-1];
    reg [31:0] btb_tag    [0:BPU_TABLE_SIZE-1]; // 存储完整PC作为Tag

    //------------------------------------------------------------------------
    // 索引生成（使用PC的低位作为索引）
    //------------------------------------------------------------------------
    wire [BPU_INDEX_WIDTH-1:0] if_index = if_pc[BPU_INDEX_WIDTH+1:2]; // 跳过低2位（字对齐）
    wire [BPU_INDEX_WIDTH-1:0] ex_index = ex_branch_pc[BPU_INDEX_WIDTH+1:2];

    //------------------------------------------------------------------------
    // 预测逻辑（组合逻辑，IF阶段查询）
    //------------------------------------------------------------------------
    wire bht_predict = bht[if_index][1]; // 计数器最高位为1表示预测跳转
    wire btb_hit     = btb_valid[if_index] && (btb_tag[if_index] == if_pc);

    assign predict_taken  = bht_predict && btb_hit;
    assign predict_target = btb_hit ? btb_target[if_index] : (if_pc + 32'd4);

    //------------------------------------------------------------------------
    // 预测错误检测
    //------------------------------------------------------------------------
    // 记录IF阶段的预测结果，用于在EX阶段比较
    reg        predict_taken_delayed;
    reg [31:0] predict_target_delayed;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            predict_taken_delayed  <= 1'b0;
            predict_target_delayed <= 32'b0;
        end
        else begin
            predict_taken_delayed  <= predict_taken;
            predict_target_delayed <= predict_target;
        end
    end

    // 预测错误：实际结果与预测不同
    assign mispredict = ex_branch_valid && 
                        ((ex_branch_taken != predict_taken_delayed) ||
                         (ex_branch_taken && (ex_branch_target != predict_target_delayed)));

    // 修正PC：如果实际跳转则用目标地址，否则用PC+4
    assign correct_pc = ex_branch_taken ? ex_branch_target : (ex_branch_pc + 32'd4);

    //------------------------------------------------------------------------
    // BHT更新逻辑（EX阶段更新，两位饱和计数器状态转移）
    //------------------------------------------------------------------------
    integer i;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            // 复位：所有计数器初始化为弱不跳转(WNT)
            for (i = 0; i < BPU_TABLE_SIZE; i = i + 1) begin
                bht[i] <= WNT;
            end
        end
        else if (ex_branch_valid) begin
            // 根据实际分支结果更新饱和计数器
            if (ex_branch_taken) begin
                // 实际跳转：计数器+1（饱和）
                case (bht[ex_index])
                    SNT: bht[ex_index] <= WNT;
                    WNT: bht[ex_index] <= WT;
                    WT:  bht[ex_index] <= ST;
                    ST:  bht[ex_index] <= ST;  // 饱和，不再增加
                endcase
            end
            else begin
                // 实际不跳转：计数器-1（饱和）
                case (bht[ex_index])
                    SNT: bht[ex_index] <= SNT; // 饱和，不再减少
                    WNT: bht[ex_index] <= SNT;
                    WT:  bht[ex_index] <= WNT;
                    ST:  bht[ex_index] <= WT;
                endcase
            end
        end
    end

    //------------------------------------------------------------------------
    // BTB更新逻辑（仅在分支跳转时更新目标地址）
    //------------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (i = 0; i < BPU_TABLE_SIZE; i = i + 1) begin
                btb_valid[i]  <= 1'b0;
                btb_target[i] <= 32'b0;
                btb_tag[i]    <= 32'b0;
            end
        end
        else if (ex_branch_valid && ex_branch_taken) begin
            btb_valid[ex_index]  <= 1'b1;
            btb_target[ex_index] <= ex_branch_target;
            btb_tag[ex_index]    <= ex_branch_pc;
        end
    end

endmodule

`endif // JYD_ENABLE_BPU
