//============================================================================
// 文件名称: idecode.v
// 文件说明: 指令译码模块（Instruction Decode）
//           解析RV32I/RV32M/RV32F指令格式，生成控制信号
//           包含立即数扩展、寄存器堆地址解析、ALU操作码生成
//           流水线模式下包含ID/EX流水线寄存器
// 作    者: 王哪跑
// 创建日期: 2026-03-03
// 版 本 号: v1.0
// 配置分支: 全阶段通用
//============================================================================

`include "../config/jyd_config.vh"

module idecode (
    input  wire        clk,           // 系统时钟
    input  wire        rst_n,         // 异步复位（低有效）

    // --- 指令输入 ---
    input  wire [31:0] instr,         // 32位RISC-V指令
    input  wire [31:0] pc_in,         // 当前指令的PC值

    // --- 流水线控制（分赛区/总决赛启用） ---
`ifdef JYD_ENABLE_PIPELINE
    input  wire        stall,         // 流水线暂停
    input  wire        flush,         // 流水线冲刷
`endif

    // --- 译码输出：寄存器地址 ---
    output wire [4:0]  rs1_addr,      // 源寄存器1地址
    output wire [4:0]  rs2_addr,      // 源寄存器2地址
    output wire [4:0]  rd_addr,       // 目的寄存器地址

    // --- 译码输出：控制信号 ---
    output wire [3:0]  alu_op,        // ALU操作码
    output wire [31:0] imm,           // 扩展后的立即数
    output wire        alu_src,       // ALU操作数B来源（0=rs2, 1=imm）
    output wire        mem_read,      // 存储器读使能
    output wire        mem_write,     // 存储器写使能
    output wire [2:0]  mem_mode,      // 存储器访问模式（funct3: byte/half/word）
    output wire        reg_write,     // 寄存器写使能
    output wire [1:0]  wb_sel,        // 写回数据来源（00=ALU, 01=MEM, 10=PC+4, 11=IMM）
    output wire        branch,        // 分支指令标志
    output wire        jal,           // JAL指令标志
    output wire        jalr,          // JALR指令标志
    output wire [2:0]  branch_type,   // 分支类型（funct3）
    output wire [31:0] pc_out,        // PC透传

    // --- 定制指令接口（分赛区/总决赛启用） ---
`ifdef JYD_ENABLE_CUSTOM_INSTR
    output wire        is_custom_instr, // 定制指令标志
    output wire [2:0]  custom_funct3,   // 定制指令funct3
    output wire [6:0]  custom_funct7,   // 定制指令funct7
`endif

    // --- CSR指令接口（总决赛启用） ---
`ifdef JYD_ENABLE_CSR
    output wire        is_csr,        // CSR指令标志
    output wire [1:0]  csr_op,        // CSR操作类型（01=RW, 10=RS, 11=RC）
    output wire [11:0] csr_addr,      // CSR地址
    output wire        is_mret,       // MRET指令标志
    output wire        is_ecall,      // ECALL指令标志
    output wire        is_ebreak,     // EBREAK指令标志
`endif

    // --- 系统指令 ---
    output wire        is_fence       // FENCE指令标志
);

    //------------------------------------------------------------------------
    // 指令字段解析
    //------------------------------------------------------------------------
    wire [6:0]  opcode  = instr[6:0];
    wire [2:0]  funct3  = instr[14:12];
    wire [6:0]  funct7  = instr[31:25];
    wire [4:0]  rs1_raw = instr[19:15];
    wire [4:0]  rs2_raw = instr[24:20];
    wire [4:0]  rd_raw  = instr[11:7];

    //------------------------------------------------------------------------
    // 立即数扩展（根据指令类型生成不同格式的立即数）
    //------------------------------------------------------------------------
    reg [31:0] imm_r;
    always @(*) begin
        case (opcode)
            // I型指令：LOAD, JALR, IMM, SYSTEM
            OP_LOAD, OP_JALR, OP_IMM, OP_SYSTEM, OP_FENCE:
                imm_r = {{20{instr[31]}}, instr[31:20]};
            // S型指令：STORE
            OP_STORE:
                imm_r = {{20{instr[31]}}, instr[31:25], instr[11:7]};
            // B型指令：BRANCH
            OP_BRANCH:
                imm_r = {{19{instr[31]}}, instr[31], instr[7], instr[30:25], instr[11:8], 1'b0};
            // U型指令：LUI, AUIPC
            OP_LUI, OP_AUIPC:
                imm_r = {instr[31:12], 12'b0};
            // J型指令：JAL
            OP_JAL:
                imm_r = {{11{instr[31]}}, instr[31], instr[19:12], instr[20], instr[30:21], 1'b0};
            default:
                imm_r = 32'b0;
        endcase
    end

    //------------------------------------------------------------------------
    // ALU操作码生成
    //------------------------------------------------------------------------
    reg [3:0] alu_op_r;
    always @(*) begin
        case (opcode)
            OP_REG: begin
                // R型指令：由funct3和funct7共同决定
`ifdef JYD_ENABLE_RV32M
                if (funct7 == 7'b0000001) begin
                    // RV32M乘除法指令
                    case (funct3)
                        3'b000: alu_op_r = ALU_MUL;   // MUL
                        3'b001: alu_op_r = ALU_MULH;  // MULH
                        3'b010: alu_op_r = ALU_MULH;  // MULHSU（复用MULH，execute中区分）
                        3'b011: alu_op_r = ALU_MULH;  // MULHU（复用MULH，execute中区分）
                        3'b100: alu_op_r = ALU_DIV;   // DIV
                        3'b101: alu_op_r = ALU_DIV;   // DIVU（复用DIV，execute中区分）
                        3'b110: alu_op_r = ALU_REM;   // REM
                        3'b111: alu_op_r = ALU_REM;   // REMU（复用REM，execute中区分）
                        default: alu_op_r = ALU_ADD;
                    endcase
                end
                else
`endif
`ifdef JYD_ENABLE_CUSTOM_INSTR
                if (opcode == CUSTOM_OPCODE_0 || opcode == CUSTOM_OPCODE_1) begin
                    alu_op_r = ALU_CUSTOM;
                end
                else
`endif
                begin
                    case (funct3)
                        3'b000: alu_op_r = (funct7[5]) ? ALU_SUB : ALU_ADD; // ADD/SUB
                        3'b001: alu_op_r = ALU_SLL;  // SLL
                        3'b010: alu_op_r = ALU_SLT;  // SLT
                        3'b011: alu_op_r = ALU_SLTU; // SLTU
                        3'b100: alu_op_r = ALU_XOR;  // XOR
                        3'b101: alu_op_r = (funct7[5]) ? ALU_SRA : ALU_SRL; // SRL/SRA
                        3'b110: alu_op_r = ALU_OR;   // OR
                        3'b111: alu_op_r = ALU_AND;  // AND
                        default: alu_op_r = ALU_ADD;
                    endcase
                end
            end
            OP_IMM: begin
                // I型算术指令
                case (funct3)
                    3'b000: alu_op_r = ALU_ADD;  // ADDI
                    3'b001: alu_op_r = ALU_SLL;  // SLLI
                    3'b010: alu_op_r = ALU_SLT;  // SLTI
                    3'b011: alu_op_r = ALU_SLTU; // SLTIU
                    3'b100: alu_op_r = ALU_XOR;  // XORI
                    3'b101: alu_op_r = (funct7[5]) ? ALU_SRA : ALU_SRL; // SRLI/SRAI
                    3'b110: alu_op_r = ALU_OR;   // ORI
                    3'b111: alu_op_r = ALU_AND;  // ANDI
                    default: alu_op_r = ALU_ADD;
                endcase
            end
            // LOAD/STORE/BRANCH/JALR/AUIPC均使用ALU做地址计算（ADD）
            OP_LOAD, OP_STORE, OP_BRANCH, OP_JALR, OP_AUIPC:
                alu_op_r = ALU_ADD;
            OP_LUI:
                alu_op_r = ALU_ADD; // LUI: 立即数直接通过
            OP_JAL:
                alu_op_r = ALU_ADD;
            default:
                alu_op_r = ALU_ADD;
        endcase
    end

    //------------------------------------------------------------------------
    // 控制信号生成
    //------------------------------------------------------------------------
    // 寄存器地址
    assign rs1_addr = rs1_raw;
    assign rs2_addr = rs2_raw;
    assign rd_addr  = rd_raw;

    // ALU操作码与立即数
    assign alu_op = alu_op_r;
    assign imm    = imm_r;

    // ALU操作数B来源：I型指令、LOAD、STORE、LUI、AUIPC、JAL、JALR使用立即数
    assign alu_src = (opcode == OP_IMM)   || (opcode == OP_LOAD) ||
                     (opcode == OP_STORE) || (opcode == OP_LUI)  ||
                     (opcode == OP_AUIPC) || (opcode == OP_JAL)  ||
                     (opcode == OP_JALR);

    // 存储器读/写使能
    assign mem_read  = (opcode == OP_LOAD);
    assign mem_write = (opcode == OP_STORE);
    assign mem_mode  = funct3;

    // 寄存器写使能：除STORE、BRANCH、FENCE外均需写回
    assign reg_write = (opcode == OP_REG)  || (opcode == OP_IMM)  ||
                       (opcode == OP_LOAD) || (opcode == OP_LUI)  ||
                       (opcode == OP_AUIPC)|| (opcode == OP_JAL)  ||
                       (opcode == OP_JALR)
`ifdef JYD_ENABLE_CSR
                       || (is_csr && (csr_op != 2'b00))
`endif
`ifdef JYD_ENABLE_CUSTOM_INSTR
                       || is_custom_instr
`endif
                       ;

    // 写回数据来源选择
    // 00: ALU结果  01: 存储器数据  10: PC+4  11: 立即数（LUI）
    assign wb_sel = (opcode == OP_LOAD)                    ? 2'b01 :
                    (opcode == OP_JAL || opcode == OP_JALR) ? 2'b10 :
                    (opcode == OP_LUI)                     ? 2'b11 :
                                                             2'b00;

    // 分支/跳转信号
    assign branch      = (opcode == OP_BRANCH);
    assign jal         = (opcode == OP_JAL);
    assign jalr        = (opcode == OP_JALR);
    assign branch_type = funct3;

    // PC透传
    assign pc_out = pc_in;

    // FENCE指令
    assign is_fence = (opcode == OP_FENCE);

    //------------------------------------------------------------------------
    // 定制指令接口（分赛区/总决赛启用）
    //------------------------------------------------------------------------
`ifdef JYD_ENABLE_CUSTOM_INSTR
    assign is_custom_instr = (opcode == CUSTOM_OPCODE_0) || (opcode == CUSTOM_OPCODE_1);
    assign custom_funct3   = funct3;
    assign custom_funct7   = funct7;
`endif

    //------------------------------------------------------------------------
    // CSR指令接口（总决赛启用）
    //------------------------------------------------------------------------
`ifdef JYD_ENABLE_CSR
    // CSR指令识别（SYSTEM操作码，funct3非0）
    assign is_csr  = (opcode == OP_SYSTEM) && (funct3 != 3'b000);
    // CSR操作类型：01=CSRRW/CSRRWI, 10=CSRRS/CSRRSI, 11=CSRRC/CSRRCI
    assign csr_op  = funct3[1:0];
    assign csr_addr = instr[31:20];
    // 特殊SYSTEM指令
    assign is_mret   = (opcode == OP_SYSTEM) && (funct3 == 3'b000) && (funct7 == 7'b0011000);
    assign is_ecall  = (opcode == OP_SYSTEM) && (funct3 == 3'b000) && (instr[31:20] == 12'b0);
    assign is_ebreak = (opcode == OP_SYSTEM) && (funct3 == 3'b000) && (instr[31:20] == 12'h001);
`endif

endmodule
