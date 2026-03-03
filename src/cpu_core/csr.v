//============================================================================
// 文件名称: csr.v
// 文件说明: CSR寄存器模块（Control and Status Registers）
//           实现RISC-V Machine模式核心CSR寄存器
//           支持CSRRW/CSRRS/CSRRC/CSRRWI/CSRRSI/CSRRCI指令
// 作    者: 王哪跑
// 创建日期: 2026-03-03
// 版 本 号: v1.0
// 配置分支: 总决赛（JYD_ENABLE_CSR）
//============================================================================

`include "../config/jyd_config.vh"

`ifdef JYD_ENABLE_CSR

module csr (
    input  wire        clk,           // 系统时钟
    input  wire        rst_n,         // 异步复位（低有效）

    // --- CSR读写接口 ---
    input  wire [11:0] csr_addr,      // CSR地址
    input  wire [1:0]  csr_op,        // CSR操作类型（01=RW, 10=RS, 11=RC）
    input  wire [31:0] csr_wdata,     // CSR写入数据（来自rs1或zimm）
    output reg  [31:0] csr_rdata,     // CSR读出数据

    // --- 异常/中断接口 ---
    input  wire        exception_en,  // 异常发生
    input  wire [31:0] exception_cause, // 异常原因码
    input  wire [31:0] exception_pc,  // 异常发生时的PC
    input  wire [31:0] exception_val, // 异常附加值（mtval）
    input  wire        mret_en,       // MRET指令执行

    // --- 中断输入 ---
    input  wire        ext_irq,       // 外部中断请求
    input  wire        timer_irq,     // 定时器中断请求
    input  wire        sw_irq,        // 软件中断请求

    // --- 输出 ---
    output wire [31:0] mtvec_out,     // 异常处理入口地址
    output wire [31:0] mepc_out,      // 异常返回地址
    output wire        global_irq_en, // 全局中断使能（mstatus.MIE）
    output wire        ext_irq_en,    // 外部中断使能
    output wire        timer_irq_en,  // 定时器中断使能
    output wire        sw_irq_en      // 软件中断使能
);

    //------------------------------------------------------------------------
    // CSR地址定义（RISC-V Machine模式）
    //------------------------------------------------------------------------
    localparam CSR_MSTATUS  = 12'h300;  // 机器状态寄存器
    localparam CSR_MISA     = 12'h301;  // 指令集架构寄存器
    localparam CSR_MIE      = 12'h304;  // 机器中断使能
    localparam CSR_MTVEC    = 12'h305;  // 机器异常入口地址
    localparam CSR_MSCRATCH = 12'h340;  // 机器暂存寄存器
    localparam CSR_MEPC     = 12'h341;  // 机器异常PC
    localparam CSR_MCAUSE   = 12'h342;  // 机器异常原因
    localparam CSR_MTVAL    = 12'h343;  // 机器异常值
    localparam CSR_MIP      = 12'h344;  // 机器中断挂起
    localparam CSR_MCYCLE   = 12'hB00;  // 机器周期计数器（低32位）
    localparam CSR_MCYCLEH  = 12'hB80;  // 机器周期计数器（高32位）
    localparam CSR_MINSTRET = 12'hB02;  // 机器指令退休计数器（低32位）
    localparam CSR_MINSTRETH= 12'hB82;  // 机器指令退休计数器（高32位）
    localparam CSR_MVENDORID= 12'hF11;  // 厂商ID
    localparam CSR_MARCHID  = 12'hF12;  // 架构ID
    localparam CSR_MIMPID   = 12'hF13;  // 实现ID
    localparam CSR_MHARTID  = 12'hF14;  // 硬件线程ID

    //------------------------------------------------------------------------
    // CSR寄存器定义
    //------------------------------------------------------------------------
    reg [31:0] mstatus;   // 机器状态
    reg [31:0] mie;       // 中断使能
    reg [31:0] mtvec;     // 异常入口
    reg [31:0] mscratch;  // 暂存
    reg [31:0] mepc;      // 异常PC
    reg [31:0] mcause;    // 异常原因
    reg [31:0] mtval;     // 异常值
    reg [31:0] mip;       // 中断挂起
    reg [63:0] mcycle;    // 周期计数器（64位）
    reg [63:0] minstret;  // 指令退休计数器（64位）

    //------------------------------------------------------------------------
    // CSR读出逻辑
    //------------------------------------------------------------------------
    always @(*) begin
        case (csr_addr)
            CSR_MSTATUS:   csr_rdata = mstatus;
            CSR_MISA:      csr_rdata = 32'h4000_0100;  // RV32I（bit 8 = I扩展）
            CSR_MIE:       csr_rdata = mie;
            CSR_MTVEC:     csr_rdata = mtvec;
            CSR_MSCRATCH:  csr_rdata = mscratch;
            CSR_MEPC:      csr_rdata = mepc;
            CSR_MCAUSE:    csr_rdata = mcause;
            CSR_MTVAL:     csr_rdata = mtval;
            CSR_MIP:       csr_rdata = mip;
            CSR_MCYCLE:    csr_rdata = mcycle[31:0];
            CSR_MCYCLEH:   csr_rdata = mcycle[63:32];
            CSR_MINSTRET:  csr_rdata = minstret[31:0];
            CSR_MINSTRETH: csr_rdata = minstret[63:32];
            CSR_MVENDORID: csr_rdata = 32'h0;           // 非商业实现
            CSR_MARCHID:   csr_rdata = 32'h0;
            CSR_MIMPID:    csr_rdata = 32'h0;
            CSR_MHARTID:   csr_rdata = 32'h0;           // 单核，hart ID = 0
            default:       csr_rdata = 32'h0;
        endcase
    end

    //------------------------------------------------------------------------
    // CSR写入数据计算
    //------------------------------------------------------------------------
    reg [31:0] csr_wdata_final;
    always @(*) begin
        case (csr_op)
            2'b01: csr_wdata_final = csr_wdata;                    // CSRRW: 直接写入
            2'b10: csr_wdata_final = csr_rdata | csr_wdata;        // CSRRS: 置位
            2'b11: csr_wdata_final = csr_rdata & (~csr_wdata);     // CSRRC: 清零
            default: csr_wdata_final = csr_rdata;                   // 不修改
        endcase
    end

    //------------------------------------------------------------------------
    // mstatus寄存器更新
    // 仅实现关键位：MIE(3), MPIE(7), MPP(12:11)
    //------------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            mstatus <= 32'h0000_1800; // MPP=11（Machine模式）
        end
        else if (exception_en) begin
            // 进入异常：保存当前MIE到MPIE，关闭MIE
            mstatus[7]  <= mstatus[3];  // MPIE = MIE
            mstatus[3]  <= 1'b0;         // MIE = 0（关中断）
            mstatus[12:11] <= 2'b11;     // MPP = Machine
        end
        else if (mret_en) begin
            // 异常返回：恢复MPIE到MIE
            mstatus[3]  <= mstatus[7];  // MIE = MPIE
            mstatus[7]  <= 1'b1;         // MPIE = 1
            mstatus[12:11] <= 2'b11;     // MPP保持Machine
        end
        else if (csr_op != 2'b00 && csr_addr == CSR_MSTATUS) begin
            mstatus <= csr_wdata_final;
        end
    end

    //------------------------------------------------------------------------
    // 其他CSR寄存器更新
    //------------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            mie      <= 32'b0;
            mtvec    <= 32'b0;
            mscratch <= 32'b0;
            mepc     <= 32'b0;
            mcause   <= 32'b0;
            mtval    <= 32'b0;
        end
        else begin
            // 异常发生时自动更新mepc、mcause、mtval
            if (exception_en) begin
                mepc   <= exception_pc;
                mcause <= exception_cause;
                mtval  <= exception_val;
            end
            // CSR指令写入
            else if (csr_op != 2'b00) begin
                case (csr_addr)
                    CSR_MIE:      mie      <= csr_wdata_final;
                    CSR_MTVEC:    mtvec    <= csr_wdata_final;
                    CSR_MSCRATCH: mscratch <= csr_wdata_final;
                    CSR_MEPC:     mepc     <= csr_wdata_final;
                    CSR_MCAUSE:   mcause   <= csr_wdata_final;
                    CSR_MTVAL:    mtval    <= csr_wdata_final;
                    default: ;
                endcase
            end
        end
    end

    //------------------------------------------------------------------------
    // 中断挂起寄存器（MIP）—— 由硬件信号驱动
    //------------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            mip <= 32'b0;
        end
        else begin
            mip[11] <= ext_irq;    // MEIP: 外部中断挂起
            mip[7]  <= timer_irq;  // MTIP: 定时器中断挂起
            mip[3]  <= sw_irq;     // MSIP: 软件中断挂起
        end
    end

    //------------------------------------------------------------------------
    // 性能计数器
    //------------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            mcycle   <= 64'b0;
            minstret <= 64'b0;
        end
        else begin
            // 周期计数器每个时钟周期+1
            mcycle <= mcycle + 64'd1;
            // 指令退休计数器（简化：每周期+1，实际应在指令提交时+1）
            minstret <= minstret + 64'd1;
            
            // CSR写入覆盖
            if (csr_op != 2'b00) begin
                case (csr_addr)
                    CSR_MCYCLE:    mcycle[31:0]   <= csr_wdata_final;
                    CSR_MCYCLEH:   mcycle[63:32]  <= csr_wdata_final;
                    CSR_MINSTRET:  minstret[31:0] <= csr_wdata_final;
                    CSR_MINSTRETH: minstret[63:32]<= csr_wdata_final;
                    default: ;
                endcase
            end
        end
    end

    //------------------------------------------------------------------------
    // 输出信号
    //------------------------------------------------------------------------
    assign mtvec_out    = mtvec;
    assign mepc_out     = mepc;
    assign global_irq_en = mstatus[3];  // MIE位
    assign ext_irq_en   = mie[11];      // MEIE位
    assign timer_irq_en = mie[7];       // MTIE位
    assign sw_irq_en    = mie[3];       // MSIE位

endmodule

`endif // JYD_ENABLE_CSR
