//============================================================================
// 文件名称: tb_cpu_top.v
// 文件说明: CPU核顶层仿真测试平台
//           加载测试程序，验证CPU核功能正确性
//           支持自动化测试结果检查
// 作    者: 王哪跑
// 创建日期: 2026-03-03
// 版 本 号: v1.0
// 配置分支: 全阶段通用
//============================================================================

`include "../config/jyd_config.vh"

`timescale 1ns / 1ps

module tb_cpu_top;

    //------------------------------------------------------------------------
    // 时钟与复位
    //------------------------------------------------------------------------
    reg         clk;
    reg         rst_n;

    // 50MHz时钟（周期20ns）
    localparam CLK_PERIOD = 20;
    initial clk = 0;
    always #(CLK_PERIOD/2) clk = ~clk;

    // 复位信号
    initial begin
        rst_n = 0;
        #(CLK_PERIOD * 10);
        rst_n = 1;
    end

    //------------------------------------------------------------------------
    // 存储器模型
    //------------------------------------------------------------------------
    reg [31:0] imem [0:16383];  // 64KB指令存储器
    reg [31:0] dmem [0:16383];  // 64KB数据存储器

    // 加载测试程序
    initial begin
        $readmemh("test_program.hex", imem);
    end

    // 指令存储器读取（异步）
    wire [31:0] imem_addr;
    wire [31:0] imem_data;
    wire [13:0] imem_word_addr = (imem_addr - IMEM_BASE_ADDR) >> 2;
    assign imem_data = imem[imem_word_addr];

    // 数据存储器
    wire [31:0] dmem_addr;
    wire [31:0] dmem_wdata;
    wire [3:0]  dmem_we;
    wire        dmem_en;
    wire [31:0] dmem_rdata;
    wire [13:0] dmem_word_addr = (dmem_addr - DMEM_BASE_ADDR) >> 2;
    
    assign dmem_rdata = dmem_en ? dmem[dmem_word_addr] : 32'b0;
    
    always @(posedge clk) begin
        if (dmem_en) begin
            if (dmem_we[0]) dmem[dmem_word_addr][7:0]   <= dmem_wdata[7:0];
            if (dmem_we[1]) dmem[dmem_word_addr][15:8]  <= dmem_wdata[15:8];
            if (dmem_we[2]) dmem[dmem_word_addr][23:16] <= dmem_wdata[23:16];
            if (dmem_we[3]) dmem[dmem_word_addr][31:24] <= dmem_wdata[31:24];
        end
    end

    //------------------------------------------------------------------------
    // 外设模型（简单打印）
    //------------------------------------------------------------------------
    wire [31:0] periph_addr;
    wire [31:0] periph_wdata;
    wire        periph_we;
    wire        periph_en;
    reg  [31:0] periph_rdata;

    // LED/数码管显示寄存器
    reg [15:0] led_reg;
    reg [31:0] seg7_reg;

    always @(posedge clk) begin
        if (periph_en && periph_we) begin
            case (periph_addr[3:0])
                4'h0: begin
                    led_reg <= periph_wdata[15:0];
                    $display("[%0t] LED <- 0x%04X", $time, periph_wdata[15:0]);
                end
                4'h4: begin
                    seg7_reg <= periph_wdata;
                    $display("[%0t] SEG7 <- 0x%08X", $time, periph_wdata);
                end
                default: ;
            endcase
        end
    end

    always @(*) begin
        case (periph_addr[3:0])
            4'h0: periph_rdata = {16'b0, led_reg};
            4'h4: periph_rdata = seg7_reg;
            default: periph_rdata = 32'b0;
        endcase
    end

    //------------------------------------------------------------------------
    // CPU核实例化
    //------------------------------------------------------------------------
    cpu_top u_cpu_top (
        .clk          (clk),
        .rst_n        (rst_n),
        .imem_addr    (imem_addr),
        .imem_data    (imem_data),
        .dmem_addr    (dmem_addr),
        .dmem_wdata   (dmem_wdata),
        .dmem_we      (dmem_we),
        .dmem_en      (dmem_en),
        .dmem_rdata   (dmem_rdata),
        .periph_addr  (periph_addr),
        .periph_wdata (periph_wdata),
        .periph_we    (periph_we),
        .periph_en    (periph_en),
        .periph_rdata (periph_rdata)
`ifdef JYD_ENABLE_EXCEPTION
        ,
        .ext_irq      (1'b0),
        .timer_irq    (1'b0),
        .sw_irq       (1'b0)
`endif
    );

    //------------------------------------------------------------------------
    // 仿真控制
    //------------------------------------------------------------------------
    // 监视寄存器堆写入
    always @(posedge clk) begin
        if (u_cpu_top.u_regfile.wr_en && u_cpu_top.u_regfile.rd_addr != 5'b0) begin
            $display("[%0t] x%0d <- 0x%08X", $time,
                     u_cpu_top.u_regfile.rd_addr,
                     u_cpu_top.u_regfile.rd_data);
        end
    end

    // 仿真超时与结束
    initial begin
        $display("========================================");
        $display(" JYD RISC-V CPU Testbench");
`ifdef JYD_STAGE_INITIAL
        $display(" Stage: INITIAL (Single-cycle, RV32I)");
`elsif JYD_STAGE_DIVISION
        $display(" Stage: DIVISION (Pipeline, RV32I+M)");
`elsif JYD_STAGE_FINAL
        $display(" Stage: FINAL (Full, RV32I+M+F)");
`endif
        $display("========================================");

        // 设置波形导出
        $dumpfile("cpu_top_wave.vcd");
        $dumpvars(0, tb_cpu_top);

        // 超时保护（最多运行100000个周期）
        #(CLK_PERIOD * 100000);
        $display("\n[TIMEOUT] Simulation reached maximum cycles.");
        $display("Final LED state: 0x%04X", led_reg);
        $display("Final SEG7 state: 0x%08X", seg7_reg);
        $finish;
    end

    // 检测ECALL指令（用作仿真结束标志）
    always @(posedge clk) begin
        if (rst_n && imem_data == 32'h00000073) begin // ECALL
            #(CLK_PERIOD * 5);
            $display("\n========================================");
            $display(" ECALL detected - Test Complete");
            $display(" LED Result: 0x%04X", led_reg);
            $display(" SEG7 Result: 0x%08X", seg7_reg);
            $display("========================================");
            $finish;
        end
    end

endmodule
