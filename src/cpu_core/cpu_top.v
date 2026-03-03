//============================================================================
// 文件名称: cpu_top.v
// 文件说明: CPU核顶层集成模块
//           集成PC、取指、译码、寄存器堆、执行、访存、写回等所有子模块
//           根据配置宏自动启用/禁用流水线、冒险处理、分支预测等功能
// 作    者: 王哪跑
// 创建日期: 2026-03-03
// 版 本 号: v1.0
// 配置分支: 全阶段通用
//============================================================================

`include "../config/jyd_config.vh"

module cpu_top (
    input  wire        clk,           // 系统时钟
    input  wire        rst_n,         // 异步复位（低有效）

    // --- 指令存储器接口 ---
    output wire [31:0] imem_addr,     // 指令存储器地址
    input  wire [31:0] imem_data,     // 指令存储器数据

    // --- 数据存储器接口 ---
    output wire [31:0] dmem_addr,     // 数据存储器地址
    output wire [31:0] dmem_wdata,    // 数据存储器写入数据
    output wire [3:0]  dmem_we,       // 数据存储器字节写使能
    output wire        dmem_en,       // 数据存储器使能
    input  wire [31:0] dmem_rdata,    // 数据存储器读出数据

    // --- 外设接口 ---
    output wire [31:0] periph_addr,   // 外设地址
    output wire [31:0] periph_wdata,  // 外设写数据
    output wire        periph_we,     // 外设写使能
    output wire        periph_en,     // 外设使能
    input  wire [31:0] periph_rdata   // 外设读数据

`ifdef JYD_ENABLE_EXCEPTION
    ,
    // --- 中断输入 ---
    input  wire        ext_irq,       // 外部中断
    input  wire        timer_irq,     // 定时器中断
    input  wire        sw_irq         // 软件中断
`endif
);

    //========================================================================
    // 内部连线声明
    //========================================================================
    
    // --- PC模块连线 ---
    wire [31:0] pc_current;
    wire [31:0] pc_next;

    // --- 取指模块连线 ---
    wire [31:0] if_instr;
    wire [31:0] if_pc;

    // --- 译码模块连线 ---
    wire [4:0]  id_rs1_addr, id_rs2_addr, id_rd_addr;
    wire [3:0]  id_alu_op;
    wire [31:0] id_imm;
    wire        id_alu_src, id_mem_read, id_mem_write, id_reg_write;
    wire [2:0]  id_mem_mode;
    wire [1:0]  id_wb_sel;
    wire        id_branch, id_jal, id_jalr;
    wire [2:0]  id_branch_type;
    wire [31:0] id_pc;
    wire        id_is_fence;

    // --- 寄存器堆连线 ---
    wire [31:0] rf_rs1_data, rf_rs2_data;

    // --- 执行模块连线 ---
    wire [31:0] ex_alu_result;
    wire        ex_branch_taken;
    wire [31:0] ex_branch_target;
    wire [31:0] ex_rs2_data;
    wire        ex_mem_read, ex_mem_write, ex_reg_write;
    wire [2:0]  ex_mem_mode;
    wire [1:0]  ex_wb_sel;
    wire [4:0]  ex_rd_addr;
    wire [31:0] ex_pc;
    wire [31:0] ex_pc_plus4;

    // --- 访存模块连线 ---
    wire [31:0] mem_data;
    wire [31:0] mem_alu_result;
    wire        mem_reg_write;
    wire [1:0]  mem_wb_sel;
    wire [4:0]  mem_rd_addr;
    wire [31:0] mem_pc_plus4;

    // --- 写回模块连线 ---
    wire        wb_reg_write;
    wire [4:0]  wb_rd_addr;
    wire [31:0] wb_rd_data;

    // --- 流水线控制信号 ---
`ifdef JYD_ENABLE_PIPELINE
    wire        stall_if, stall_id, stall_ex;
    wire        flush_if, flush_id, flush_ex;
`endif

    // --- 分支预测连线 ---
`ifdef JYD_ENABLE_BPU
    wire        bpu_predict_taken;
    wire [31:0] bpu_predict_target;
    wire        bpu_mispredict;
    wire [31:0] bpu_correct_pc;
`endif

    // --- CSR连线 ---
`ifdef JYD_ENABLE_CSR
    wire        id_is_csr;
    wire [1:0]  id_csr_op;
    wire [11:0] id_csr_addr;
    wire        id_is_mret, id_is_ecall, id_is_ebreak;
    wire [31:0] csr_rdata;
    wire [31:0] csr_mtvec, csr_mepc;
    wire        csr_global_irq_en;
    wire        csr_ext_irq_en, csr_timer_irq_en, csr_sw_irq_en;
`endif

    // --- 异常连线 ---
`ifdef JYD_ENABLE_EXCEPTION
    wire        exc_en;
    wire [31:0] exc_addr, exc_cause, exc_pc, exc_val;
`endif

    // --- 定制指令连线 ---
`ifdef JYD_ENABLE_CUSTOM_INSTR
    wire        id_is_custom;
    wire [2:0]  id_custom_funct3;
    wire [6:0]  id_custom_funct7;
`endif

    // --- 前推选择信号 ---
`ifdef JYD_ENABLE_HAZARD
    wire [1:0]  fwd_a_sel, fwd_b_sel;
`endif

    // 前推后的操作数
    wire [31:0] rs1_data_fwd, rs2_data_fwd;

`ifdef JYD_ENABLE_HAZARD
    // 前推多路选择器
    assign rs1_data_fwd = (fwd_a_sel == 2'b01) ? ex_alu_result :
                          (fwd_a_sel == 2'b10) ? mem_alu_result :
                          (fwd_a_sel == 2'b11) ? wb_rd_data :
                          rf_rs1_data;
    assign rs2_data_fwd = (fwd_b_sel == 2'b01) ? ex_alu_result :
                          (fwd_b_sel == 2'b10) ? mem_alu_result :
                          (fwd_b_sel == 2'b11) ? wb_rd_data :
                          rf_rs2_data;
`else
    assign rs1_data_fwd = rf_rs1_data;
    assign rs2_data_fwd = rf_rs2_data;
`endif

    //========================================================================
    // 模块实例化
    //========================================================================

    // --- PC模块 ---
    pc u_pc (
        .clk           (clk),
        .rst_n         (rst_n),
`ifdef JYD_ENABLE_PIPELINE
        .stall         (stall_if),
        .flush         (1'b0),
`endif
        .branch_taken  (ex_branch_taken),
        .branch_target (ex_branch_target),
`ifdef JYD_ENABLE_EXCEPTION
        .exception_en  (exc_en),
        .exception_addr(exc_addr),
        .mret_en       (id_is_mret),
        .mepc_val      (csr_mepc),
`endif
`ifdef JYD_ENABLE_BPU
        .bpu_predict_taken (bpu_predict_taken),
        .bpu_predict_target(bpu_predict_target),
        .bpu_mispredict    (bpu_mispredict),
        .bpu_correct_pc    (bpu_correct_pc),
`endif
        .pc_out        (pc_current),
        .pc_next       (pc_next)
    );

    // --- 取指模块 ---
    ifetch u_ifetch (
        .clk       (clk),
        .rst_n     (rst_n),
        .pc        (pc_current),
        .imem_addr (imem_addr),
        .imem_data (imem_data),
`ifdef JYD_ENABLE_PIPELINE
        .stall     (stall_id),
        .flush     (flush_id),
`endif
        .instr_out (if_instr),
        .pc_out    (if_pc)
    );

    // --- 译码模块 ---
    idecode u_idecode (
        .clk        (clk),
        .rst_n      (rst_n),
        .instr      (if_instr),
        .pc_in      (if_pc),
`ifdef JYD_ENABLE_PIPELINE
        .stall      (stall_id),
        .flush      (flush_id),
`endif
        .rs1_addr   (id_rs1_addr),
        .rs2_addr   (id_rs2_addr),
        .rd_addr    (id_rd_addr),
        .alu_op     (id_alu_op),
        .imm        (id_imm),
        .alu_src    (id_alu_src),
        .mem_read   (id_mem_read),
        .mem_write  (id_mem_write),
        .mem_mode   (id_mem_mode),
        .reg_write  (id_reg_write),
        .wb_sel     (id_wb_sel),
        .branch     (id_branch),
        .jal        (id_jal),
        .jalr       (id_jalr),
        .branch_type(id_branch_type),
        .pc_out     (id_pc),
`ifdef JYD_ENABLE_CUSTOM_INSTR
        .is_custom_instr(id_is_custom),
        .custom_funct3  (id_custom_funct3),
        .custom_funct7  (id_custom_funct7),
`endif
`ifdef JYD_ENABLE_CSR
        .is_csr     (id_is_csr),
        .csr_op     (id_csr_op),
        .csr_addr   (id_csr_addr),
        .is_mret    (id_is_mret),
        .is_ecall   (id_is_ecall),
        .is_ebreak  (id_is_ebreak),
`endif
        .is_fence   (id_is_fence)
    );

    // --- 寄存器堆 ---
    regfile u_regfile (
        .clk      (clk),
        .rst_n    (rst_n),
        .rs1_addr (id_rs1_addr),
        .rs1_data (rf_rs1_data),
        .rs2_addr (id_rs2_addr),
        .rs2_data (rf_rs2_data),
        .wr_en    (wb_reg_write),
        .rd_addr  (wb_rd_addr),
        .rd_data  (wb_rd_data)
    );

    // --- 执行模块 ---
    execute u_execute (
        .clk        (clk),
        .rst_n      (rst_n),
        .rs1_data   (rs1_data_fwd),
        .rs2_data   (rs2_data_fwd),
        .imm        (id_imm),
        .pc_in      (id_pc),
        .alu_op     (id_alu_op),
        .alu_src    (id_alu_src),
        .branch     (id_branch),
        .jal        (id_jal),
        .jalr       (id_jalr),
        .branch_type(id_branch_type),
        .mem_read   (id_mem_read),
        .mem_write  (id_mem_write),
        .mem_mode   (id_mem_mode),
        .reg_write  (id_reg_write),
        .wb_sel     (id_wb_sel),
        .rd_addr    (id_rd_addr),
`ifdef JYD_ENABLE_RV32M
        .mul_funct3 (if_instr[14:12]),
`endif
`ifdef JYD_ENABLE_CUSTOM_INSTR
        .is_custom_instr(id_is_custom),
        .custom_funct3  (id_custom_funct3),
        .custom_funct7  (id_custom_funct7),
`endif
`ifdef JYD_ENABLE_PIPELINE
        .stall      (stall_ex),
        .flush      (flush_ex),
`endif
        .alu_result    (ex_alu_result),
        .branch_taken  (ex_branch_taken),
        .branch_target (ex_branch_target),
        .rs2_data_out  (ex_rs2_data),
        .mem_read_out  (ex_mem_read),
        .mem_write_out (ex_mem_write),
        .mem_mode_out  (ex_mem_mode),
        .reg_write_out (ex_reg_write),
        .wb_sel_out    (ex_wb_sel),
        .rd_addr_out   (ex_rd_addr),
        .pc_out        (ex_pc),
        .pc_plus4      (ex_pc_plus4)
    );

    // --- 访存模块 ---
    memaccess u_memaccess (
        .clk          (clk),
        .rst_n        (rst_n),
        .alu_result   (ex_alu_result),
        .rs2_data     (ex_rs2_data),
        .mem_read     (ex_mem_read),
        .mem_write    (ex_mem_write),
        .mem_mode     (ex_mem_mode),
        .reg_write_in (ex_reg_write),
        .wb_sel_in    (ex_wb_sel),
        .rd_addr_in   (ex_rd_addr),
        .pc_in        (ex_pc),
        .pc_plus4_in  (ex_pc_plus4),
        .dmem_addr    (dmem_addr),
        .dmem_wdata   (dmem_wdata),
        .dmem_we      (dmem_we),
        .dmem_en      (dmem_en),
        .dmem_rdata   (dmem_rdata),
        .periph_addr  (periph_addr),
        .periph_wdata (periph_wdata),
        .periph_we    (periph_we),
        .periph_en    (periph_en),
        .periph_rdata (periph_rdata),
`ifdef JYD_ENABLE_PIPELINE
        .stall        (1'b0),
`endif
        .mem_data_out  (mem_data),
        .alu_result_out(mem_alu_result),
        .reg_write_out (mem_reg_write),
        .wb_sel_out    (mem_wb_sel),
        .rd_addr_out   (mem_rd_addr),
        .pc_plus4_out  (mem_pc_plus4)
    );

    // --- 写回模块 ---
    writeback u_writeback (
        .alu_result   (mem_alu_result),
        .mem_data     (mem_data),
        .pc_plus4     (mem_pc_plus4),
        .imm          (id_imm),
        .wb_sel       (mem_wb_sel),
        .reg_write_in (mem_reg_write),
        .rd_addr_in   (mem_rd_addr),
`ifdef JYD_ENABLE_CSR
        .csr_data     (csr_rdata),
        .is_csr       (id_is_csr),
`endif
        .reg_write_out(wb_reg_write),
        .rd_addr_out  (wb_rd_addr),
        .rd_data_out  (wb_rd_data)
    );

    //========================================================================
    // 条件编译模块实例化
    //========================================================================

`ifdef JYD_ENABLE_HAZARD
    // --- 冒险处理模块 ---
    hazard u_hazard (
        .id_rs1_addr    (id_rs1_addr),
        .id_rs2_addr    (id_rs2_addr),
        .ex_rd_addr     (ex_rd_addr),
        .ex_reg_write   (ex_reg_write),
        .ex_mem_read    (ex_mem_read),
        .ex_alu_result  (ex_alu_result),
        .mem_rd_addr    (mem_rd_addr),
        .mem_reg_write  (mem_reg_write),
        .mem_alu_result (mem_alu_result),
        .mem_mem_data   (mem_data),
        .mem_wb_sel     (mem_wb_sel),
        .wb_rd_addr     (wb_rd_addr),
        .wb_reg_write   (wb_reg_write),
        .wb_rd_data     (wb_rd_data),
        .branch_taken   (ex_branch_taken),
`ifdef JYD_ENABLE_BPU
        .bpu_mispredict (bpu_mispredict),
`endif
        .fwd_a_sel      (fwd_a_sel),
        .fwd_b_sel      (fwd_b_sel),
        .stall_if       (stall_if),
        .stall_id       (stall_id),
        .stall_ex       (stall_ex),
        .flush_if       (flush_if),
        .flush_id       (flush_id),
        .flush_ex       (flush_ex)
    );
`endif

`ifdef JYD_ENABLE_BPU
    // --- 分支预测器 ---
    bpu u_bpu (
        .clk              (clk),
        .rst_n            (rst_n),
        .if_pc            (pc_current),
        .predict_taken    (bpu_predict_taken),
        .predict_target   (bpu_predict_target),
        .ex_branch_valid  (id_branch || id_jal),
        .ex_branch_pc     (id_pc),
        .ex_branch_taken  (ex_branch_taken),
        .ex_branch_target (ex_branch_target),
        .mispredict       (bpu_mispredict),
        .correct_pc       (bpu_correct_pc)
    );
`endif

`ifdef JYD_ENABLE_CSR
    // --- CSR寄存器模块 ---
    csr u_csr (
        .clk            (clk),
        .rst_n          (rst_n),
        .csr_addr       (id_csr_addr),
        .csr_op         (id_csr_op),
        .csr_wdata      (rs1_data_fwd),
        .csr_rdata      (csr_rdata),
`ifdef JYD_ENABLE_EXCEPTION
        .exception_en   (exc_en),
        .exception_cause(exc_cause),
        .exception_pc   (exc_pc),
        .exception_val  (exc_val),
`else
        .exception_en   (1'b0),
        .exception_cause(32'b0),
        .exception_pc   (32'b0),
        .exception_val  (32'b0),
`endif
        .mret_en        (id_is_mret),
        .ext_irq        (ext_irq),
        .timer_irq      (timer_irq),
        .sw_irq         (sw_irq),
        .mtvec_out      (csr_mtvec),
        .mepc_out       (csr_mepc),
        .global_irq_en  (csr_global_irq_en),
        .ext_irq_en     (csr_ext_irq_en),
        .timer_irq_en   (csr_timer_irq_en),
        .sw_irq_en      (csr_sw_irq_en)
    );
`endif

`ifdef JYD_ENABLE_EXCEPTION
    // --- 异常/中断处理模块 ---
    exception u_exception (
        .clk            (clk),
        .rst_n          (rst_n),
        .current_pc     (id_pc),
        .current_instr  (if_instr),
        .is_ecall       (id_is_ecall),
        .is_ebreak      (id_is_ebreak),
        .illegal_instr  (1'b0),  // TODO: 接入非法指令检测逻辑
        .load_misalign  (1'b0),  // TODO: 接入地址对齐检测
        .store_misalign (1'b0),
        .fault_addr     (ex_alu_result),
        .ext_irq        (ext_irq),
        .timer_irq      (timer_irq),
        .sw_irq         (sw_irq),
        .global_irq_en  (csr_global_irq_en),
        .ext_irq_en     (csr_ext_irq_en),
        .timer_irq_en   (csr_timer_irq_en),
        .sw_irq_en      (csr_sw_irq_en),
        .mtvec_val      (csr_mtvec),
        .exception_en   (exc_en),
        .exception_addr (exc_addr),
        .exception_cause(exc_cause),
        .exception_pc   (exc_pc),
        .exception_val  (exc_val)
    );
`endif

endmodule
