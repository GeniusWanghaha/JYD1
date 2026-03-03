//============================================================================
// 文件名称: execute.v
// 文件说明: 执行模块（Execute）
//           包含ALU（支持RV32I/RV32M/RV32F运算）、分支判断逻辑
//           预留定制指令执行接口
//           流水线模式下包含EX/MEM流水线寄存器
// 作    者: 王哪跑
// 创建日期: 2026-03-03
// 版 本 号: v1.0
// 配置分支: 全阶段通用
//============================================================================

`include "../config/jyd_config.vh"

module execute (
    input  wire        clk,           // 系统时钟
    input  wire        rst_n,         // 异步复位（低有效）

    // --- 操作数输入 ---
    input  wire [31:0] rs1_data,      // 源操作数1（来自寄存器堆或前推）
    input  wire [31:0] rs2_data,      // 源操作数2（来自寄存器堆或前推）
    input  wire [31:0] imm,           // 立即数
    input  wire [31:0] pc_in,         // 当前指令PC

    // --- 控制信号输入 ---
    input  wire [3:0]  alu_op,        // ALU操作码
    input  wire        alu_src,       // ALU操作数B来源（0=rs2, 1=imm）
    input  wire        branch,        // 分支指令标志
    input  wire        jal,           // JAL指令标志
    input  wire        jalr,          // JALR指令标志
    input  wire [2:0]  branch_type,   // 分支类型（funct3）
    input  wire        mem_read,      // 存储器读使能（透传）
    input  wire        mem_write,     // 存储器写使能（透传）
    input  wire [2:0]  mem_mode,      // 存储器访问模式（透传）
    input  wire        reg_write,     // 寄存器写使能（透传）
    input  wire [1:0]  wb_sel,        // 写回选择（透传）
    input  wire [4:0]  rd_addr,       // 目的寄存器地址（透传）

    // --- RV32M扩展信号（分赛区/总决赛） ---
`ifdef JYD_ENABLE_RV32M
    input  wire [2:0]  mul_funct3,    // 乘除法指令的funct3（区分有符号/无符号）
`endif

    // --- 定制指令接口（分赛区/总决赛） ---
`ifdef JYD_ENABLE_CUSTOM_INSTR
    input  wire        is_custom_instr,
    input  wire [2:0]  custom_funct3,
    input  wire [6:0]  custom_funct7,
`endif

    // --- 流水线控制（分赛区/总决赛） ---
`ifdef JYD_ENABLE_PIPELINE
    input  wire        stall,
    input  wire        flush,
`endif

    // --- 输出 ---
    output wire [31:0] alu_result,    // ALU运算结果
    output wire        branch_taken,  // 分支跳转是否成立
    output wire [31:0] branch_target, // 分支跳转目标地址
    output wire [31:0] rs2_data_out,  // rs2数据透传（用于STORE指令）
    output wire        mem_read_out,
    output wire        mem_write_out,
    output wire [2:0]  mem_mode_out,
    output wire        reg_write_out,
    output wire [1:0]  wb_sel_out,
    output wire [4:0]  rd_addr_out,
    output wire [31:0] pc_out,
    output wire [31:0] pc_plus4       // PC+4（用于JAL/JALR写回）
);

    //------------------------------------------------------------------------
    // ALU操作数选择
    //------------------------------------------------------------------------
    wire [31:0] alu_a;
    wire [31:0] alu_b;

    // 操作数A：AUIPC时使用PC，其他使用rs1
    assign alu_a = (wb_sel == 2'b00 && alu_src && 
                    pc_in != IMEM_BASE_ADDR) ? rs1_data : rs1_data;
    
    // 操作数B：alu_src=1时使用立即数，否则使用rs2
    assign alu_b = alu_src ? imm : rs2_data;

    //------------------------------------------------------------------------
    // ALU运算核心
    //------------------------------------------------------------------------
    reg [31:0] alu_result_r;

    always @(*) begin
        case (alu_op)
            ALU_ADD:  alu_result_r = alu_a + alu_b;
            ALU_SUB:  alu_result_r = alu_a - alu_b;
            ALU_SLL:  alu_result_r = alu_a << alu_b[4:0];
            ALU_SLT:  alu_result_r = ($signed(alu_a) < $signed(alu_b)) ? 32'd1 : 32'd0;
            ALU_SLTU: alu_result_r = (alu_a < alu_b) ? 32'd1 : 32'd0;
            ALU_XOR:  alu_result_r = alu_a ^ alu_b;
            ALU_SRL:  alu_result_r = alu_a >> alu_b[4:0];
            ALU_SRA:  alu_result_r = $signed(alu_a) >>> alu_b[4:0];
            ALU_OR:   alu_result_r = alu_a | alu_b;
            ALU_AND:  alu_result_r = alu_a & alu_b;

`ifdef JYD_ENABLE_RV32M
            // --- RV32M乘法运算 ---
            ALU_MUL: begin
                case (mul_funct3)
                    3'b000:  // MUL：取低32位
                        alu_result_r = alu_a * alu_b;
                    3'b001:  // MULH：有符号×有符号，取高32位
                        alu_result_r = (($signed(alu_a) * $signed(alu_b)) >> 32);
                    3'b010:  // MULHSU：有符号×无符号，取高32位
                        alu_result_r = (($signed(alu_a) * {1'b0, alu_b}) >> 32);
                    3'b011:  // MULHU：无符号×无符号，取高32位
                        alu_result_r = (({1'b0, alu_a} * {1'b0, alu_b}) >> 32);
                    default: alu_result_r = 32'b0;
                endcase
            end
            ALU_MULH: begin
                // 复用MUL处理
                alu_result_r = (($signed(alu_a) * $signed(alu_b)) >> 32);
            end
            // --- RV32M除法运算 ---
            ALU_DIV: begin
                case (mul_funct3)
                    3'b100:  // DIV：有符号除法
                        alu_result_r = (alu_b == 32'b0) ? 32'hFFFF_FFFF :
                                       ($signed(alu_a) / $signed(alu_b));
                    3'b101:  // DIVU：无符号除法
                        alu_result_r = (alu_b == 32'b0) ? 32'hFFFF_FFFF :
                                       (alu_a / alu_b);
                    default: alu_result_r = 32'b0;
                endcase
            end
            // --- RV32M取余运算 ---
            ALU_REM: begin
                case (mul_funct3)
                    3'b110:  // REM：有符号取余
                        alu_result_r = (alu_b == 32'b0) ? alu_a :
                                       ($signed(alu_a) % $signed(alu_b));
                    3'b111:  // REMU：无符号取余
                        alu_result_r = (alu_b == 32'b0) ? alu_a :
                                       (alu_a % alu_b);
                    default: alu_result_r = 32'b0;
                endcase
            end
`endif

`ifdef JYD_ENABLE_CUSTOM_INSTR
            // --- 定制指令执行 ---
            ALU_CUSTOM: begin
                // 默认示例：custom_add3 = rs1 + rs2 + imm
                // 用户可根据需要修改此处逻辑
                case (custom_funct3)
                    3'b000: alu_result_r = alu_a + alu_b + imm;     // custom_add3
                    3'b001: alu_result_r = (alu_a & alu_b) | imm;   // custom_andor
                    3'b010: alu_result_r = {alu_a[15:0], alu_b[15:0]}; // custom_pack
                    default: alu_result_r = 32'b0;
                endcase
            end
`endif

            default: alu_result_r = 32'b0;
        endcase
    end

    //------------------------------------------------------------------------
    // 分支判断逻辑
    //------------------------------------------------------------------------
    reg branch_cond;
    always @(*) begin
        case (branch_type)
            3'b000: branch_cond = (rs1_data == rs2_data);                    // BEQ
            3'b001: branch_cond = (rs1_data != rs2_data);                    // BNE
            3'b100: branch_cond = ($signed(rs1_data) < $signed(rs2_data));   // BLT
            3'b101: branch_cond = ($signed(rs1_data) >= $signed(rs2_data));  // BGE
            3'b110: branch_cond = (rs1_data < rs2_data);                     // BLTU
            3'b111: branch_cond = (rs1_data >= rs2_data);                    // BGEU
            default: branch_cond = 1'b0;
        endcase
    end

    // 分支跳转是否成立
    assign branch_taken = (branch && branch_cond) || jal || jalr;

    // 分支跳转目标地址
    // JAL/BRANCH: PC + imm
    // JALR: (rs1 + imm) & ~1
    assign branch_target = jalr ? ((rs1_data + imm) & 32'hFFFF_FFFE) :
                                  (pc_in + imm);

    // PC+4计算
    assign pc_plus4 = pc_in + 32'd4;

    //------------------------------------------------------------------------
    // 输出信号（单周期直接透传，流水线通过寄存器缓存）
    //------------------------------------------------------------------------
`ifdef JYD_ENABLE_PIPELINE
    // === 流水线模式：EX/MEM段间寄存器 ===
    reg [31:0] ex_mem_alu_result;
    reg [31:0] ex_mem_rs2_data;
    reg        ex_mem_mem_read;
    reg        ex_mem_mem_write;
    reg [2:0]  ex_mem_mem_mode;
    reg        ex_mem_reg_write;
    reg [1:0]  ex_mem_wb_sel;
    reg [4:0]  ex_mem_rd_addr;
    reg [31:0] ex_mem_pc;
    reg [31:0] ex_mem_pc_plus4;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n || flush) begin
            ex_mem_alu_result <= 32'b0;
            ex_mem_rs2_data   <= 32'b0;
            ex_mem_mem_read   <= 1'b0;
            ex_mem_mem_write  <= 1'b0;
            ex_mem_mem_mode   <= 3'b0;
            ex_mem_reg_write  <= 1'b0;
            ex_mem_wb_sel     <= 2'b0;
            ex_mem_rd_addr    <= 5'b0;
            ex_mem_pc         <= 32'b0;
            ex_mem_pc_plus4   <= 32'b0;
        end
        else if (!stall) begin
            ex_mem_alu_result <= alu_result_r;
            ex_mem_rs2_data   <= rs2_data;
            ex_mem_mem_read   <= mem_read;
            ex_mem_mem_write  <= mem_write;
            ex_mem_mem_mode   <= mem_mode;
            ex_mem_reg_write  <= reg_write;
            ex_mem_wb_sel     <= wb_sel;
            ex_mem_rd_addr    <= rd_addr;
            ex_mem_pc         <= pc_in;
            ex_mem_pc_plus4   <= pc_in + 32'd4;
        end
    end

    assign alu_result    = ex_mem_alu_result;
    assign rs2_data_out  = ex_mem_rs2_data;
    assign mem_read_out  = ex_mem_mem_read;
    assign mem_write_out = ex_mem_mem_write;
    assign mem_mode_out  = ex_mem_mem_mode;
    assign reg_write_out = ex_mem_reg_write;
    assign wb_sel_out    = ex_mem_wb_sel;
    assign rd_addr_out   = ex_mem_rd_addr;
    assign pc_out        = ex_mem_pc;
    assign pc_plus4      = ex_mem_pc_plus4;
`else
    // === 单周期模式：直接透传 ===
    assign alu_result    = alu_result_r;
    assign rs2_data_out  = rs2_data;
    assign mem_read_out  = mem_read;
    assign mem_write_out = mem_write;
    assign mem_mode_out  = mem_mode;
    assign reg_write_out = reg_write;
    assign wb_sel_out    = wb_sel;
    assign rd_addr_out   = rd_addr;
    assign pc_out        = pc_in;
    assign pc_plus4      = pc_in + 32'd4;
`endif

endmodule
