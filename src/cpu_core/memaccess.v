//============================================================================
// 文件名称: memaccess.v
// 文件说明: 访存模块（Memory Access）
//           处理LOAD/STORE指令的存储器访问
//           支持字节(LB/SB)、半字(LH/SH)、字(LW/SW)访问
//           包含外设地址映射逻辑
//           流水线模式下包含MEM/WB流水线寄存器
// 作    者: 王哪跑
// 创建日期: 2026-03-03
// 版 本 号: v1.0
// 配置分支: 全阶段通用
//============================================================================

`include "../config/jyd_config.vh"

module memaccess (
    input  wire        clk,           // 系统时钟
    input  wire        rst_n,         // 异步复位（低有效）

    // --- 来自执行阶段的信号 ---
    input  wire [31:0] alu_result,    // ALU结果（作为访存地址）
    input  wire [31:0] rs2_data,      // 写入存储器的数据
    input  wire        mem_read,      // 存储器读使能
    input  wire        mem_write,     // 存储器写使能
    input  wire [2:0]  mem_mode,      // 访存模式（funct3）
    input  wire        reg_write_in,  // 寄存器写使能（透传）
    input  wire [1:0]  wb_sel_in,     // 写回选择（透传）
    input  wire [4:0]  rd_addr_in,    // 目的寄存器地址（透传）
    input  wire [31:0] pc_in,         // PC透传
    input  wire [31:0] pc_plus4_in,   // PC+4透传

    // --- 数据存储器接口 ---
    output wire [31:0] dmem_addr,     // 数据存储器地址
    output wire [31:0] dmem_wdata,    // 数据存储器写入数据
    output wire [3:0]  dmem_we,       // 数据存储器字节写使能
    output wire        dmem_en,       // 数据存储器使能
    input  wire [31:0] dmem_rdata,    // 数据存储器读出数据

    // --- 外设接口 ---
    output wire [31:0] periph_addr,   // 外设地址
    output wire [31:0] periph_wdata,  // 外设写入数据
    output wire        periph_we,     // 外设写使能
    output wire        periph_en,     // 外设使能
    input  wire [31:0] periph_rdata,  // 外设读出数据

    // --- 流水线控制（分赛区/总决赛） ---
`ifdef JYD_ENABLE_PIPELINE
    input  wire        stall,
`endif

    // --- 输出 ---
    output wire [31:0] mem_data_out,  // 存储器读出的数据（经过字节/半字对齐）
    output wire [31:0] alu_result_out,// ALU结果透传
    output wire        reg_write_out, // 寄存器写使能透传
    output wire [1:0]  wb_sel_out,    // 写回选择透传
    output wire [4:0]  rd_addr_out,   // 目的寄存器地址透传
    output wire [31:0] pc_plus4_out   // PC+4透传
);

    //------------------------------------------------------------------------
    // 地址空间判断
    //------------------------------------------------------------------------
    // 判断访问地址属于DMEM还是外设
    wire is_dmem_access  = (alu_result >= DMEM_BASE_ADDR) && 
                           (alu_result < (DMEM_BASE_ADDR + (1 << DMEM_ADDR_WIDTH)));
    wire is_periph_access = !is_dmem_access && (mem_read || mem_write);

    //------------------------------------------------------------------------
    // 数据存储器接口
    //------------------------------------------------------------------------
    assign dmem_addr  = alu_result;
    assign dmem_en    = (mem_read || mem_write) && is_dmem_access;

    // 字节写使能生成（根据访存模式和地址低2位）
    reg [3:0] dmem_we_r;
    always @(*) begin
        if (mem_write && is_dmem_access) begin
            case (mem_mode[1:0])
                2'b00: begin  // SB: 存字节
                    case (alu_result[1:0])
                        2'b00: dmem_we_r = 4'b0001;
                        2'b01: dmem_we_r = 4'b0010;
                        2'b10: dmem_we_r = 4'b0100;
                        2'b11: dmem_we_r = 4'b1000;
                        default: dmem_we_r = 4'b0000;
                    endcase
                end
                2'b01: begin  // SH: 存半字
                    case (alu_result[1])
                        1'b0: dmem_we_r = 4'b0011;
                        1'b1: dmem_we_r = 4'b1100;
                        default: dmem_we_r = 4'b0000;
                    endcase
                end
                2'b10:   dmem_we_r = 4'b1111;  // SW: 存字
                default: dmem_we_r = 4'b0000;
            endcase
        end
        else begin
            dmem_we_r = 4'b0000;
        end
    end
    assign dmem_we = dmem_we_r;

    // 写入数据对齐（将数据移位到正确的字节位置）
    reg [31:0] dmem_wdata_r;
    always @(*) begin
        case (mem_mode[1:0])
            2'b00: begin  // SB
                case (alu_result[1:0])
                    2'b00: dmem_wdata_r = {24'b0, rs2_data[7:0]};
                    2'b01: dmem_wdata_r = {16'b0, rs2_data[7:0], 8'b0};
                    2'b10: dmem_wdata_r = {8'b0, rs2_data[7:0], 16'b0};
                    2'b11: dmem_wdata_r = {rs2_data[7:0], 24'b0};
                    default: dmem_wdata_r = rs2_data;
                endcase
            end
            2'b01: begin  // SH
                case (alu_result[1])
                    1'b0: dmem_wdata_r = {16'b0, rs2_data[15:0]};
                    1'b1: dmem_wdata_r = {rs2_data[15:0], 16'b0};
                    default: dmem_wdata_r = rs2_data;
                endcase
            end
            default: dmem_wdata_r = rs2_data; // SW
        endcase
    end
    assign dmem_wdata = dmem_wdata_r;

    //------------------------------------------------------------------------
    // 外设接口
    //------------------------------------------------------------------------
    assign periph_addr  = alu_result;
    assign periph_wdata = rs2_data;
    assign periph_we    = mem_write && is_periph_access;
    assign periph_en    = (mem_read || mem_write) && is_periph_access;

    //------------------------------------------------------------------------
    // 读出数据选择与对齐
    //------------------------------------------------------------------------
    wire [31:0] raw_rdata = is_dmem_access ? dmem_rdata : periph_rdata;

    reg [31:0] mem_data_aligned;
    always @(*) begin
        case (mem_mode)
            3'b000: begin  // LB: 读字节（符号扩展）
                case (alu_result[1:0])
                    2'b00: mem_data_aligned = {{24{raw_rdata[7]}},  raw_rdata[7:0]};
                    2'b01: mem_data_aligned = {{24{raw_rdata[15]}}, raw_rdata[15:8]};
                    2'b10: mem_data_aligned = {{24{raw_rdata[23]}}, raw_rdata[23:16]};
                    2'b11: mem_data_aligned = {{24{raw_rdata[31]}}, raw_rdata[31:24]};
                    default: mem_data_aligned = 32'b0;
                endcase
            end
            3'b001: begin  // LH: 读半字（符号扩展）
                case (alu_result[1])
                    1'b0: mem_data_aligned = {{16{raw_rdata[15]}}, raw_rdata[15:0]};
                    1'b1: mem_data_aligned = {{16{raw_rdata[31]}}, raw_rdata[31:16]};
                    default: mem_data_aligned = 32'b0;
                endcase
            end
            3'b010:  mem_data_aligned = raw_rdata;  // LW: 读字
            3'b100: begin  // LBU: 读字节（零扩展）
                case (alu_result[1:0])
                    2'b00: mem_data_aligned = {24'b0, raw_rdata[7:0]};
                    2'b01: mem_data_aligned = {24'b0, raw_rdata[15:8]};
                    2'b10: mem_data_aligned = {24'b0, raw_rdata[23:16]};
                    2'b11: mem_data_aligned = {24'b0, raw_rdata[31:24]};
                    default: mem_data_aligned = 32'b0;
                endcase
            end
            3'b101: begin  // LHU: 读半字（零扩展）
                case (alu_result[1])
                    1'b0: mem_data_aligned = {16'b0, raw_rdata[15:0]};
                    1'b1: mem_data_aligned = {16'b0, raw_rdata[31:16]};
                    default: mem_data_aligned = 32'b0;
                endcase
            end
            default: mem_data_aligned = raw_rdata;
        endcase
    end

    //------------------------------------------------------------------------
    // 输出（单周期直接透传，流水线通过MEM/WB寄存器缓存）
    //------------------------------------------------------------------------
`ifdef JYD_ENABLE_PIPELINE
    reg [31:0] mem_wb_mem_data;
    reg [31:0] mem_wb_alu_result;
    reg        mem_wb_reg_write;
    reg [1:0]  mem_wb_wb_sel;
    reg [4:0]  mem_wb_rd_addr;
    reg [31:0] mem_wb_pc_plus4;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            mem_wb_mem_data   <= 32'b0;
            mem_wb_alu_result <= 32'b0;
            mem_wb_reg_write  <= 1'b0;
            mem_wb_wb_sel     <= 2'b0;
            mem_wb_rd_addr    <= 5'b0;
            mem_wb_pc_plus4   <= 32'b0;
        end
        else if (!stall) begin
            mem_wb_mem_data   <= mem_data_aligned;
            mem_wb_alu_result <= alu_result;
            mem_wb_reg_write  <= reg_write_in;
            mem_wb_wb_sel     <= wb_sel_in;
            mem_wb_rd_addr    <= rd_addr_in;
            mem_wb_pc_plus4   <= pc_plus4_in;
        end
    end

    assign mem_data_out   = mem_wb_mem_data;
    assign alu_result_out = mem_wb_alu_result;
    assign reg_write_out  = mem_wb_reg_write;
    assign wb_sel_out     = mem_wb_wb_sel;
    assign rd_addr_out    = mem_wb_rd_addr;
    assign pc_plus4_out   = mem_wb_pc_plus4;
`else
    assign mem_data_out   = mem_data_aligned;
    assign alu_result_out = alu_result;
    assign reg_write_out  = reg_write_in;
    assign wb_sel_out     = wb_sel_in;
    assign rd_addr_out    = rd_addr_in;
    assign pc_plus4_out   = pc_plus4_in;
`endif

endmodule
