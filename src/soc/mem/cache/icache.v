//============================================================================
// 文件名称: icache.v
// 文件说明: 指令缓存模块（I-Cache）
//           默认直接映射，可配置为2路组相联
//           支持可配置大小（默认8KB）
// 作    者: 王哪跑
// 创建日期: 2026-03-03
// 版 本 号: v1.0
// 配置分支: 总决赛（JYD_ENABLE_CACHE）
//============================================================================

`include "../../../config/jyd_config.vh"

`ifdef JYD_ENABLE_CACHE

module icache (
    input  wire        clk,
    input  wire        rst_n,

    // --- CPU侧接口 ---
    input  wire [31:0] cpu_addr,       // CPU请求地址
    input  wire        cpu_req,        // CPU请求有效
    output wire [31:0] cpu_rdata,      // 返回数据
    output wire        cpu_ready,      // 数据就绪

    // --- 主存侧接口 ---
    output wire [31:0] mem_addr,       // 主存地址
    output wire        mem_req,        // 主存请求
    input  wire [31:0] mem_rdata,      // 主存数据
    input  wire        mem_ready       // 主存就绪
);

    //------------------------------------------------------------------------
    // Cache参数计算
    //------------------------------------------------------------------------
    localparam LINE_WORDS   = CACHE_LINE_SIZE / 4;        // 每行字数
    localparam OFFSET_BITS  = $clog2(CACHE_LINE_SIZE);    // 行内偏移位数
    localparam INDEX_BITS   = $clog2(ICACHE_SETS);        // 索引位数
    localparam TAG_BITS     = 32 - OFFSET_BITS - INDEX_BITS; // 标签位数

    //------------------------------------------------------------------------
    // Cache存储体
    //------------------------------------------------------------------------
    reg [TAG_BITS-1:0]  tag_mem   [0:ICACHE_SETS-1];
    reg                 valid_mem [0:ICACHE_SETS-1];
    reg [31:0]          data_mem  [0:ICACHE_SETS*LINE_WORDS-1];

    //------------------------------------------------------------------------
    // 地址字段提取
    //------------------------------------------------------------------------
    wire [TAG_BITS-1:0]    addr_tag    = cpu_addr[31:OFFSET_BITS+INDEX_BITS];
    wire [INDEX_BITS-1:0]  addr_index  = cpu_addr[OFFSET_BITS+INDEX_BITS-1:OFFSET_BITS];
    wire [OFFSET_BITS-3:0] addr_word   = cpu_addr[OFFSET_BITS-1:2]; // 字偏移

    //------------------------------------------------------------------------
    // Cache命中判断
    //------------------------------------------------------------------------
    wire cache_hit = valid_mem[addr_index] && (tag_mem[addr_index] == addr_tag);

    //------------------------------------------------------------------------
    // 状态机
    //------------------------------------------------------------------------
    localparam IDLE     = 2'b00;
    localparam REFILL   = 2'b01;
    localparam DONE     = 2'b10;

    reg [1:0]  state;
    reg [3:0]  refill_cnt; // 填充计数器（按字计数）
    reg [31:0] refill_addr;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state      <= IDLE;
            refill_cnt <= 4'b0;
            refill_addr<= 32'b0;
        end
        else begin
            case (state)
                IDLE: begin
                    if (cpu_req && !cache_hit) begin
                        // Cache未命中，开始填充
                        state       <= REFILL;
                        refill_cnt  <= 4'b0;
                        // 对齐到缓存行边界
                        refill_addr <= {cpu_addr[31:OFFSET_BITS], {OFFSET_BITS{1'b0}}};
                    end
                end
                REFILL: begin
                    if (mem_ready) begin
                        // 写入Cache数据
                        data_mem[{addr_index, refill_cnt[OFFSET_BITS-3:0]}] <= mem_rdata;
                        if (refill_cnt >= LINE_WORDS - 1) begin
                            // 填充完成，更新tag和valid
                            tag_mem[addr_index]   <= addr_tag;
                            valid_mem[addr_index] <= 1'b1;
                            state <= DONE;
                        end
                        else begin
                            refill_cnt  <= refill_cnt + 4'd1;
                            refill_addr <= refill_addr + 32'd4;
                        end
                    end
                end
                DONE: begin
                    state <= IDLE;
                end
                default: state <= IDLE;
            endcase
        end
    end

    //------------------------------------------------------------------------
    // 输出
    //------------------------------------------------------------------------
    assign cpu_rdata = cache_hit ? data_mem[{addr_index, addr_word}] : 
                       (state == DONE) ? data_mem[{addr_index, addr_word}] : 32'b0;
    assign cpu_ready = cache_hit || (state == DONE);
    assign mem_addr  = refill_addr;
    assign mem_req   = (state == REFILL);

    //------------------------------------------------------------------------
    // Cache初始化（仅valid位需要清零）
    //------------------------------------------------------------------------
    integer i;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (i = 0; i < ICACHE_SETS; i = i + 1) begin
                valid_mem[i] <= 1'b0;
            end
        end
    end

endmodule

`endif // JYD_ENABLE_CACHE
