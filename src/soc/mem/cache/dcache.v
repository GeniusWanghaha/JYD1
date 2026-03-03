//============================================================================
// 文件名称: dcache.v
// 文件说明: 数据缓存模块（D-Cache）
//           默认直接映射，写回策略
//           支持可配置大小（默认8KB）
// 作    者: 王哪跑
// 创建日期: 2026-03-03
// 版 本 号: v1.0
// 配置分支: 总决赛（JYD_ENABLE_CACHE）
//============================================================================

`include "../../../config/jyd_config.vh"

`ifdef JYD_ENABLE_CACHE

module dcache (
    input  wire        clk,
    input  wire        rst_n,

    // --- CPU侧接口 ---
    input  wire [31:0] cpu_addr,
    input  wire [31:0] cpu_wdata,
    input  wire [3:0]  cpu_we,         // 字节写使能
    input  wire        cpu_req,
    output wire [31:0] cpu_rdata,
    output wire        cpu_ready,

    // --- 主存侧接口 ---
    output wire [31:0] mem_addr,
    output wire [31:0] mem_wdata,
    output wire        mem_we,
    output wire        mem_req,
    input  wire [31:0] mem_rdata,
    input  wire        mem_ready
);

    //------------------------------------------------------------------------
    // Cache参数计算
    //------------------------------------------------------------------------
    localparam LINE_WORDS  = CACHE_LINE_SIZE / 4;
    localparam OFFSET_BITS = $clog2(CACHE_LINE_SIZE);
    localparam INDEX_BITS  = $clog2(DCACHE_SETS);
    localparam TAG_BITS    = 32 - OFFSET_BITS - INDEX_BITS;

    //------------------------------------------------------------------------
    // Cache存储体
    //------------------------------------------------------------------------
    reg [TAG_BITS-1:0] tag_mem   [0:DCACHE_SETS-1];
    reg                valid_mem [0:DCACHE_SETS-1];
    reg                dirty_mem [0:DCACHE_SETS-1]; // 脏位（写回策略）
    reg [31:0]         data_mem  [0:DCACHE_SETS*LINE_WORDS-1];

    //------------------------------------------------------------------------
    // 地址字段
    //------------------------------------------------------------------------
    wire [TAG_BITS-1:0]    addr_tag   = cpu_addr[31:OFFSET_BITS+INDEX_BITS];
    wire [INDEX_BITS-1:0]  addr_index = cpu_addr[OFFSET_BITS+INDEX_BITS-1:OFFSET_BITS];
    wire [OFFSET_BITS-3:0] addr_word  = cpu_addr[OFFSET_BITS-1:2];

    //------------------------------------------------------------------------
    // 命中判断
    //------------------------------------------------------------------------
    wire cache_hit = valid_mem[addr_index] && (tag_mem[addr_index] == addr_tag);
    wire need_writeback = valid_mem[addr_index] && dirty_mem[addr_index] && 
                          (tag_mem[addr_index] != addr_tag);

    //------------------------------------------------------------------------
    // 状态机
    //------------------------------------------------------------------------
    localparam IDLE      = 3'b000;
    localparam WRITEBACK = 3'b001;
    localparam REFILL    = 3'b010;
    localparam DONE      = 3'b011;
    localparam HIT_WRITE = 3'b100;

    reg [2:0]  state;
    reg [3:0]  cnt;
    reg [31:0] wb_addr;     // 写回地址

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE;
            cnt   <= 4'b0;
        end
        else begin
            case (state)
                IDLE: begin
                    if (cpu_req) begin
                        if (cache_hit) begin
                            if (|cpu_we) begin
                                // 写命中：更新Cache数据和脏位
                                state <= HIT_WRITE;
                            end
                            // 读命中：直接返回
                        end
                        else begin
                            // Cache未命中
                            if (need_writeback) begin
                                // 需要先写回脏行
                                state   <= WRITEBACK;
                                cnt     <= 4'b0;
                                wb_addr <= {tag_mem[addr_index], addr_index, {OFFSET_BITS{1'b0}}};
                            end
                            else begin
                                // 直接填充
                                state <= REFILL;
                                cnt   <= 4'b0;
                            end
                        end
                    end
                end
                HIT_WRITE: begin
                    // 写命中处理
                    if (cpu_we[0]) data_mem[{addr_index, addr_word}][7:0]   <= cpu_wdata[7:0];
                    if (cpu_we[1]) data_mem[{addr_index, addr_word}][15:8]  <= cpu_wdata[15:8];
                    if (cpu_we[2]) data_mem[{addr_index, addr_word}][23:16] <= cpu_wdata[23:16];
                    if (cpu_we[3]) data_mem[{addr_index, addr_word}][31:24] <= cpu_wdata[31:24];
                    dirty_mem[addr_index] <= 1'b1;
                    state <= IDLE;
                end
                WRITEBACK: begin
                    if (mem_ready) begin
                        if (cnt >= LINE_WORDS - 1) begin
                            state <= REFILL;
                            cnt   <= 4'b0;
                        end
                        else begin
                            cnt     <= cnt + 4'd1;
                            wb_addr <= wb_addr + 32'd4;
                        end
                    end
                end
                REFILL: begin
                    if (mem_ready) begin
                        data_mem[{addr_index, cnt[OFFSET_BITS-3:0]}] <= mem_rdata;
                        if (cnt >= LINE_WORDS - 1) begin
                            tag_mem[addr_index]   <= addr_tag;
                            valid_mem[addr_index] <= 1'b1;
                            dirty_mem[addr_index] <= 1'b0;
                            state <= DONE;
                        end
                        else begin
                            cnt <= cnt + 4'd1;
                        end
                    end
                end
                DONE: state <= IDLE;
                default: state <= IDLE;
            endcase
        end
    end

    //------------------------------------------------------------------------
    // 输出
    //------------------------------------------------------------------------
    assign cpu_rdata = data_mem[{addr_index, addr_word}];
    assign cpu_ready = (cache_hit && !(|cpu_we)) || (state == HIT_WRITE) || (state == DONE);

    assign mem_addr  = (state == WRITEBACK) ? wb_addr :
                       {cpu_addr[31:OFFSET_BITS], cnt[OFFSET_BITS-3:0], 2'b00};
    assign mem_wdata = (state == WRITEBACK) ? data_mem[{addr_index, cnt[OFFSET_BITS-3:0]}] : 32'b0;
    assign mem_we    = (state == WRITEBACK);
    assign mem_req   = (state == WRITEBACK) || (state == REFILL);

    //------------------------------------------------------------------------
    // 初始化
    //------------------------------------------------------------------------
    integer i;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (i = 0; i < DCACHE_SETS; i = i + 1) begin
                valid_mem[i] <= 1'b0;
                dirty_mem[i] <= 1'b0;
            end
        end
    end

endmodule

`endif // JYD_ENABLE_CACHE
