//============================================================================
// 文件名称: plic.v
// 文件说明: 平台级中断控制器（Platform-Level Interrupt Controller）
//           支持多外部中断源的优先级仲裁和分发
// 作    者: 王哪跑
// 创建日期: 2026-03-03
// 版 本 号: v1.0
// 配置分支: 总决赛（JYD_ENABLE_PLIC）
//============================================================================

`include "../../config/jyd_config.vh"

`ifdef JYD_ENABLE_PLIC

module plic (
    input  wire        clk,
    input  wire        rst_n,

    // --- 总线接口 ---
    input  wire [31:0] addr,
    input  wire [31:0] wdata,
    input  wire        we,
    input  wire        en,
    output reg  [31:0] rdata,

    // --- 中断源输入（最多支持8个外部中断源） ---
    input  wire [7:0]  irq_sources,

    // --- 中断输出 ---
    output wire        ext_irq        // 汇总后的外部中断信号
);

    //------------------------------------------------------------------------
    // 寄存器地址映射
    // 0x00: 中断源挂起寄存器（只读，每位对应一个中断源）
    // 0x04: 中断源使能寄存器
    // 0x08: 优先级阈值寄存器（低3位有效）
    // 0x0C-0x2C: 各中断源优先级寄存器（每个3位，0~7）
    // 0x30: 中断声明/完成寄存器（读=声明最高优先级中断，写=完成中断）
    //------------------------------------------------------------------------
    reg [7:0]  irq_enable;           // 中断使能
    reg [2:0]  priority_threshold;   // 优先级阈值
    reg [2:0]  irq_priority [0:7];   // 各中断源优先级
    reg [7:0]  irq_pending;          // 中断挂起
    reg [3:0]  claimed_id;           // 已声明的中断ID

    wire [7:0] addr_offset = addr[7:0];
    integer i;

    //------------------------------------------------------------------------
    // 中断挂起更新
    //------------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            irq_pending <= 8'b0;
        end
        else begin
            irq_pending <= irq_sources & irq_enable;
        end
    end

    //------------------------------------------------------------------------
    // 最高优先级中断选择（组合逻辑仲裁）
    //------------------------------------------------------------------------
    reg [3:0] highest_id;
    reg [2:0] highest_pri;
    reg       any_pending;

    always @(*) begin
        highest_id  = 4'd0;
        highest_pri = 3'd0;
        any_pending = 1'b0;
        for (i = 0; i < 8; i = i + 1) begin
            if (irq_pending[i] && (irq_priority[i] > highest_pri) &&
                (irq_priority[i] > priority_threshold)) begin
                highest_id  = i[3:0];
                highest_pri = irq_priority[i];
                any_pending = 1'b1;
            end
        end
    end

    assign ext_irq = any_pending;

    //------------------------------------------------------------------------
    // 寄存器写入
    //------------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            irq_enable         <= 8'b0;
            priority_threshold <= 3'd0;
            claimed_id         <= 4'd0;
            for (i = 0; i < 8; i = i + 1) begin
                irq_priority[i] <= 3'd1; // 默认优先级1
            end
        end
        else if (en && we) begin
            case (addr_offset)
                8'h04: irq_enable         <= wdata[7:0];
                8'h08: priority_threshold <= wdata[2:0];
                // 各中断源优先级
                8'h0C: irq_priority[0] <= wdata[2:0];
                8'h10: irq_priority[1] <= wdata[2:0];
                8'h14: irq_priority[2] <= wdata[2:0];
                8'h18: irq_priority[3] <= wdata[2:0];
                8'h1C: irq_priority[4] <= wdata[2:0];
                8'h20: irq_priority[5] <= wdata[2:0];
                8'h24: irq_priority[6] <= wdata[2:0];
                8'h28: irq_priority[7] <= wdata[2:0];
                // 中断完成：写入中断ID表示处理完毕
                8'h30: claimed_id <= 4'd0;
                default: ;
            endcase
        end
        else if (en && !we && addr_offset == 8'h30) begin
            // 中断声明：读取时锁存最高优先级中断ID
            claimed_id <= highest_id;
        end
    end

    //------------------------------------------------------------------------
    // 读出逻辑
    //------------------------------------------------------------------------
    always @(*) begin
        case (addr_offset)
            8'h00: rdata = {24'b0, irq_pending};
            8'h04: rdata = {24'b0, irq_enable};
            8'h08: rdata = {29'b0, priority_threshold};
            8'h0C: rdata = {29'b0, irq_priority[0]};
            8'h10: rdata = {29'b0, irq_priority[1]};
            8'h14: rdata = {29'b0, irq_priority[2]};
            8'h18: rdata = {29'b0, irq_priority[3]};
            8'h1C: rdata = {29'b0, irq_priority[4]};
            8'h20: rdata = {29'b0, irq_priority[5]};
            8'h24: rdata = {29'b0, irq_priority[6]};
            8'h28: rdata = {29'b0, irq_priority[7]};
            8'h30: rdata = {28'b0, highest_id};
            default: rdata = 32'b0;
        endcase
    end

endmodule

`endif // JYD_ENABLE_PLIC
