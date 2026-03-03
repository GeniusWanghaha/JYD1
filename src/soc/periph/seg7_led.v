//============================================================================
// 文件名称: seg7_led.v
// 文件说明: 数码管+LED外设模块
//           提供内存映射接口，支持8位数码管显示和16位LED控制
//           用于CPU测评结果的直观显示
// 作    者: 王哪跑
// 创建日期: 2026-03-03
// 版 本 号: v1.0
// 配置分支: 全阶段通用
//============================================================================

`include "../../config/jyd_config.vh"

module seg7_led (
    input  wire        clk,           // 系统时钟
    input  wire        rst_n,         // 异步复位（低有效）

    // --- 总线接口 ---
    input  wire [31:0] addr,          // 地址（相对基地址偏移）
    input  wire [31:0] wdata,         // 写入数据
    input  wire        we,            // 写使能
    input  wire        en,            // 使能
    output reg  [31:0] rdata,         // 读出数据

    // --- 硬件接口（连接FPGA管脚） ---
    output reg  [7:0]  seg7_sel,      // 数码管位选（低有效）
    output reg  [7:0]  seg7_data,     // 数码管段选（a~g+dp）
    output reg  [15:0] led            // LED输出
);

    //------------------------------------------------------------------------
    // 寄存器地址映射（相对SEG7_BASE_ADDR的偏移）
    // 偏移0x00: LED控制寄存器（低16位有效）
    // 偏移0x04: 数码管显示数据寄存器（32位十六进制数）
    // 偏移0x08: 数码管控制寄存器（低8位：位选使能）
    // 偏移0x0C: 保留
    //------------------------------------------------------------------------
    reg [15:0] led_reg;         // LED控制寄存器
    reg [31:0] seg7_disp_reg;   // 数码管显示数据（8位十六进制）
    reg [7:0]  seg7_ctrl_reg;   // 数码管控制（位选使能）

    // 地址偏移计算
    wire [3:0] addr_offset = addr[3:0];

    //------------------------------------------------------------------------
    // 寄存器写入
    //------------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            led_reg       <= 16'b0;
            seg7_disp_reg <= 32'b0;
            seg7_ctrl_reg <= 8'hFF; // 默认所有位使能
        end
        else if (en && we) begin
            case (addr_offset)
                4'h0: led_reg       <= wdata[15:0];
                4'h4: seg7_disp_reg <= wdata;
                4'h8: seg7_ctrl_reg <= wdata[7:0];
                default: ;
            endcase
        end
    end

    //------------------------------------------------------------------------
    // 寄存器读出
    //------------------------------------------------------------------------
    always @(*) begin
        case (addr_offset)
            4'h0: rdata = {16'b0, led_reg};
            4'h4: rdata = seg7_disp_reg;
            4'h8: rdata = {24'b0, seg7_ctrl_reg};
            default: rdata = 32'b0;
        endcase
    end

    //------------------------------------------------------------------------
    // LED输出
    //------------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            led <= 16'b0;
        else
            led <= led_reg;
    end

    //------------------------------------------------------------------------
    // 数码管动态扫描显示逻辑
    //------------------------------------------------------------------------
    // 扫描计数器（分频产生扫描时钟，约1KHz刷新率）
    reg [15:0] scan_cnt;
    reg [2:0]  scan_digit; // 当前扫描的数码管位（0~7）

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            scan_cnt   <= 16'b0;
            scan_digit <= 3'b0;
        end
        else begin
            if (scan_cnt >= (SYS_CLK_FREQ / 8000)) begin // ~8KHz扫描
                scan_cnt   <= 16'b0;
                scan_digit <= scan_digit + 3'd1;
            end
            else begin
                scan_cnt <= scan_cnt + 16'd1;
            end
        end
    end

    // 位选信号生成（低有效，独热码）
    always @(*) begin
        seg7_sel = 8'hFF; // 默认全部不选
        if (seg7_ctrl_reg[scan_digit]) begin
            seg7_sel[scan_digit] = 1'b0; // 选中当前位
        end
    end

    // 从显示数据寄存器中提取当前位的4位十六进制数
    reg [3:0] current_hex;
    always @(*) begin
        case (scan_digit)
            3'd0: current_hex = seg7_disp_reg[3:0];
            3'd1: current_hex = seg7_disp_reg[7:4];
            3'd2: current_hex = seg7_disp_reg[11:8];
            3'd3: current_hex = seg7_disp_reg[15:12];
            3'd4: current_hex = seg7_disp_reg[19:16];
            3'd5: current_hex = seg7_disp_reg[23:20];
            3'd6: current_hex = seg7_disp_reg[27:24];
            3'd7: current_hex = seg7_disp_reg[31:28];
            default: current_hex = 4'h0;
        endcase
    end

    // 七段数码管译码（共阴极，a~g定义，不含dp）
    // 段选编码：seg7_data = {dp, g, f, e, d, c, b, a}
    always @(*) begin
        case (current_hex)
            4'h0: seg7_data = 8'b0011_1111; // 0
            4'h1: seg7_data = 8'b0000_0110; // 1
            4'h2: seg7_data = 8'b0101_1011; // 2
            4'h3: seg7_data = 8'b0100_1111; // 3
            4'h4: seg7_data = 8'b0110_0110; // 4
            4'h5: seg7_data = 8'b0110_1101; // 5
            4'h6: seg7_data = 8'b0111_1101; // 6
            4'h7: seg7_data = 8'b0000_0111; // 7
            4'h8: seg7_data = 8'b0111_1111; // 8
            4'h9: seg7_data = 8'b0110_1111; // 9
            4'hA: seg7_data = 8'b0111_0111; // A
            4'hB: seg7_data = 8'b0111_1100; // b
            4'hC: seg7_data = 8'b0011_1001; // C
            4'hD: seg7_data = 8'b0101_1110; // d
            4'hE: seg7_data = 8'b0111_1001; // E
            4'hF: seg7_data = 8'b0111_0001; // F
            default: seg7_data = 8'b0000_0000;
        endcase
    end

endmodule
