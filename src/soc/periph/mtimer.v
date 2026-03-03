//============================================================================
// 文件名称: mtimer.v
// 文件说明: 机器定时器模块（Machine Timer）
//           符合RISC-V标准的mtime/mtimecmp定时器
//           用于系统调度（RT-Thread时钟节拍）
// 作    者: 王哪跑
// 创建日期: 2026-03-03
// 版 本 号: v1.0
// 配置分支: 总决赛（JYD_ENABLE_MTIMER）
//============================================================================

`include "../../config/jyd_config.vh"

`ifdef JYD_ENABLE_MTIMER

module mtimer (
    input  wire        clk,
    input  wire        rst_n,

    // --- 总线接口 ---
    input  wire [31:0] addr,
    input  wire [31:0] wdata,
    input  wire        we,
    input  wire        en,
    output reg  [31:0] rdata,

    // --- 中断输出 ---
    output wire        timer_irq      // 定时器中断（mtime >= mtimecmp）
);

    //------------------------------------------------------------------------
    // 寄存器地址映射
    // 0x00: mtime_lo    - 计时器低32位
    // 0x04: mtime_hi    - 计时器高32位
    // 0x08: mtimecmp_lo - 比较值低32位
    // 0x0C: mtimecmp_hi - 比较值高32位
    //------------------------------------------------------------------------
    reg [63:0] mtime;        // 64位自由运行计时器
    reg [63:0] mtimecmp;     // 64位比较值

    wire [3:0] addr_offset = addr[3:0];

    //------------------------------------------------------------------------
    // mtime自增逻辑（每个时钟周期+1）
    //------------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            mtime <= 64'b0;
        end
        else begin
            mtime <= mtime + 64'd1;
            // CSR写入覆盖
            if (en && we) begin
                case (addr_offset)
                    4'h0: mtime[31:0]  <= wdata;
                    4'h4: mtime[63:32] <= wdata;
                    default: ;
                endcase
            end
        end
    end

    //------------------------------------------------------------------------
    // mtimecmp写入逻辑
    //------------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            mtimecmp <= 64'hFFFF_FFFF_FFFF_FFFF; // 默认最大值（不触发中断）
        end
        else if (en && we) begin
            case (addr_offset)
                4'h8: mtimecmp[31:0]  <= wdata;
                4'hC: mtimecmp[63:32] <= wdata;
                default: ;
            endcase
        end
    end

    //------------------------------------------------------------------------
    // 读出逻辑
    //------------------------------------------------------------------------
    always @(*) begin
        case (addr_offset)
            4'h0: rdata = mtime[31:0];
            4'h4: rdata = mtime[63:32];
            4'h8: rdata = mtimecmp[31:0];
            4'hC: rdata = mtimecmp[63:32];
            default: rdata = 32'b0;
        endcase
    end

    //------------------------------------------------------------------------
    // 定时器中断：mtime >= mtimecmp 时置位
    //------------------------------------------------------------------------
    assign timer_irq = (mtime >= mtimecmp);

endmodule

`endif // JYD_ENABLE_MTIMER
