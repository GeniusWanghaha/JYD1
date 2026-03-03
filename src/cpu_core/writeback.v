//============================================================================
// 文件名称: writeback.v
// 文件说明: 写回模块（Write Back）
//           根据写回选择信号，选择写回寄存器堆的数据来源
//           支持ALU结果、存储器数据、PC+4、立即数（LUI）四种来源
// 作    者: 王哪跑
// 创建日期: 2026-03-03
// 版 本 号: v1.0
// 配置分支: 全阶段通用
//============================================================================

`include "../config/jyd_config.vh"

module writeback (
    // --- 输入数据 ---
    input  wire [31:0] alu_result,    // ALU运算结果
    input  wire [31:0] mem_data,      // 存储器读出数据
    input  wire [31:0] pc_plus4,      // PC+4（JAL/JALR写回）
    input  wire [31:0] imm,           // 立即数（LUI写回，可选）

    // --- 控制信号 ---
    input  wire [1:0]  wb_sel,        // 写回数据来源选择
    input  wire        reg_write_in,  // 寄存器写使能
    input  wire [4:0]  rd_addr_in,    // 目的寄存器地址

    // --- CSR数据（总决赛启用） ---
`ifdef JYD_ENABLE_CSR
    input  wire [31:0] csr_data,      // CSR读出数据
    input  wire        is_csr,        // CSR指令标志
`endif

    // --- 输出到寄存器堆 ---
    output wire        reg_write_out, // 寄存器写使能
    output wire [4:0]  rd_addr_out,   // 目的寄存器地址
    output wire [31:0] rd_data_out    // 写回数据
);

    //------------------------------------------------------------------------
    // 写回数据多路选择器
    // wb_sel: 00=ALU结果  01=存储器数据  10=PC+4  11=立即数
    //------------------------------------------------------------------------
    reg [31:0] wb_data;
    always @(*) begin
        case (wb_sel)
            2'b00:   wb_data = alu_result;   // ALU结果（R型/I型算术指令）
            2'b01:   wb_data = mem_data;     // 存储器读出数据（LOAD指令）
            2'b10:   wb_data = pc_plus4;     // PC+4（JAL/JALR指令）
            2'b11:   wb_data = imm;          // 立即数（LUI指令，未使用时可由ALU直通）
            default: wb_data = 32'b0;
        endcase
    end

    //------------------------------------------------------------------------
    // CSR数据写回覆盖（总决赛启用）
    //------------------------------------------------------------------------
`ifdef JYD_ENABLE_CSR
    assign rd_data_out = is_csr ? csr_data : wb_data;
`else
    assign rd_data_out = wb_data;
`endif

    // 写使能和目的寄存器地址直接透传
    assign reg_write_out = reg_write_in;
    assign rd_addr_out   = rd_addr_in;

endmodule
