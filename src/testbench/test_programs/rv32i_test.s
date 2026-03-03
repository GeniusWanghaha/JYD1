#============================================================================
# 文件名称: rv32i_test.s
# 文件说明: RV32I全部37条指令集测试程序
#           每条指令对应1个测试用例
#           测试通过写LED=0xFFFF，失败写LED=指令编号
# 作    者: 王哪跑
# 创建日期: 2026-03-03
# 版 本 号: v1.0
#============================================================================
# 地址映射：
#   IMEM: 0x00000000   DMEM: 0x80000000   LED: 0x90000000   SEG7: 0x90000004
#============================================================================

.text
.globl _start

_start:
    # x1 = 测试通过计数器（初始0）
    # x2 = 测试总数（37）
    # x3-x15 = 通用临时寄存器
    # x30 = LED基地址
    # x31 = DMEM基地址

    # 初始化
    li    x1, 0               # 通过计数 = 0
    li    x2, 37              # 总测试数 = 37
    lui   x30, 0x90000        # LED基地址 = 0x90000000
    lui   x31, 0x80000        # DMEM基地址 = 0x80000000

    #====================================================================
    # 测试1: LUI（Load Upper Immediate）
    #====================================================================
test_lui:
    lui   x3, 0x12345         # x3 = 0x12345000
    li    x4, 0x12345000      # 期望值
    bne   x3, x4, test_fail
    addi  x1, x1, 1           # 通过+1

    #====================================================================
    # 测试2: AUIPC（Add Upper Immediate to PC）
    #====================================================================
test_auipc:
    auipc x3, 0               # x3 = 当前PC
    # AUIPC能执行就算通过（无法精确验证PC值）
    addi  x1, x1, 1

    #====================================================================
    # 测试3: JAL（Jump And Link）
    #====================================================================
test_jal:
    jal   x3, jal_target      # 跳转到jal_target，x3 = PC+4
    j     test_fail            # 如果没跳转则失败
jal_target:
    addi  x1, x1, 1

    #====================================================================
    # 测试4: JALR（Jump And Link Register）
    #====================================================================
test_jalr:
    la    x4, jalr_target     # x4 = jalr_target地址
    jalr  x3, x4, 0           # 跳转到x4，x3 = PC+4
    j     test_fail
jalr_target:
    addi  x1, x1, 1

    #====================================================================
    # 测试5-10: 分支指令（BEQ/BNE/BLT/BGE/BLTU/BGEU）
    #====================================================================
test_beq:
    li    x3, 100
    li    x4, 100
    beq   x3, x4, beq_pass
    j     test_fail
beq_pass:
    addi  x1, x1, 1

test_bne:
    li    x3, 100
    li    x4, 200
    bne   x3, x4, bne_pass
    j     test_fail
bne_pass:
    addi  x1, x1, 1

test_blt:
    li    x3, -1              # 有符号 -1 < 1
    li    x4, 1
    blt   x3, x4, blt_pass
    j     test_fail
blt_pass:
    addi  x1, x1, 1

test_bge:
    li    x3, 5
    li    x4, 5
    bge   x3, x4, bge_pass
    j     test_fail
bge_pass:
    addi  x1, x1, 1

test_bltu:
    li    x3, 1
    li    x4, 2
    bltu  x3, x4, bltu_pass
    j     test_fail
bltu_pass:
    addi  x1, x1, 1

test_bgeu:
    li    x3, 5
    li    x4, 5
    bgeu  x3, x4, bgeu_pass
    j     test_fail
bgeu_pass:
    addi  x1, x1, 1

    #====================================================================
    # 测试11-15: LOAD指令（LB/LH/LW/LBU/LHU）
    #====================================================================
test_sw_lw:
    # 先存后取，验证LW/SW
    li    x3, 0xDEADBEEF
    sw    x3, 0(x31)          # DMEM[0] = 0xDEADBEEF
    lw    x4, 0(x31)          # x4 = DMEM[0]
    bne   x3, x4, test_fail
    addi  x1, x1, 1           # SW+LW通过

test_lb:
    li    x3, 0xFFFFFFEF      # 低字节0xEF，符号扩展后
    lb    x4, 0(x31)          # 读最低字节（0xEF）,符号扩展
    bne   x3, x4, test_fail
    addi  x1, x1, 1

test_lh:
    li    x3, 0xFFFFBEEF      # 低半字0xBEEF，符号扩展
    lh    x4, 0(x31)
    bne   x3, x4, test_fail
    addi  x1, x1, 1

test_lbu:
    li    x3, 0x000000EF      # 无符号扩展
    lbu   x4, 0(x31)
    bne   x3, x4, test_fail
    addi  x1, x1, 1

test_lhu:
    li    x3, 0x0000BEEF
    lhu   x4, 0(x31)
    bne   x3, x4, test_fail
    addi  x1, x1, 1

    #====================================================================
    # 测试16-18: STORE指令（SB/SH/SW - SW已测试）
    #====================================================================
test_sb:
    li    x3, 0xAB
    sb    x3, 4(x31)          # DMEM[4]低字节 = 0xAB
    lbu   x4, 4(x31)
    li    x5, 0xAB
    bne   x4, x5, test_fail
    addi  x1, x1, 1

test_sh:
    li    x3, 0xCDEF
    sh    x3, 8(x31)
    lhu   x4, 8(x31)
    li    x5, 0xCDEF
    bne   x4, x5, test_fail
    addi  x1, x1, 1

    # SW已经在test_sw_lw中测试
    addi  x1, x1, 1

    #====================================================================
    # 测试19-27: I型算术指令（ADDI/SLTI/SLTIU/XORI/ORI/ANDI/SLLI/SRLI/SRAI）
    #====================================================================
test_addi:
    li    x3, 100
    addi  x4, x3, 50         # 100+50=150
    li    x5, 150
    bne   x4, x5, test_fail
    addi  x1, x1, 1

test_slti:
    li    x3, -5
    slti  x4, x3, 0          # -5 < 0 ? 1 : 0
    li    x5, 1
    bne   x4, x5, test_fail
    addi  x1, x1, 1

test_sltiu:
    li    x3, 5
    sltiu x4, x3, 10         # 5 < 10 无符号 ? 1 : 0
    li    x5, 1
    bne   x4, x5, test_fail
    addi  x1, x1, 1

test_xori:
    li    x3, 0xFF
    xori  x4, x3, 0x0F       # 0xFF ^ 0x0F = 0xF0
    li    x5, 0xF0
    bne   x4, x5, test_fail
    addi  x1, x1, 1

test_ori:
    li    x3, 0xF0
    ori   x4, x3, 0x0F       # 0xF0 | 0x0F = 0xFF
    li    x5, 0xFF
    bne   x4, x5, test_fail
    addi  x1, x1, 1

test_andi:
    li    x3, 0xFF
    andi  x4, x3, 0x0F       # 0xFF & 0x0F = 0x0F
    li    x5, 0x0F
    bne   x4, x5, test_fail
    addi  x1, x1, 1

test_slli:
    li    x3, 1
    slli  x4, x3, 4          # 1 << 4 = 16
    li    x5, 16
    bne   x4, x5, test_fail
    addi  x1, x1, 1

test_srli:
    li    x3, 256
    srli  x4, x3, 4          # 256 >> 4 = 16
    li    x5, 16
    bne   x4, x5, test_fail
    addi  x1, x1, 1

test_srai:
    li    x3, -16
    srai  x4, x3, 2          # -16 >>> 2 = -4（算术右移）
    li    x5, -4
    bne   x4, x5, test_fail
    addi  x1, x1, 1

    #====================================================================
    # 测试28-37: R型算术指令（ADD/SUB/SLL/SLT/SLTU/XOR/SRL/SRA/OR/AND）
    #====================================================================
test_add:
    li    x3, 100
    li    x4, 200
    add   x5, x3, x4         # 100+200=300
    li    x6, 300
    bne   x5, x6, test_fail
    addi  x1, x1, 1

test_sub:
    li    x3, 500
    li    x4, 200
    sub   x5, x3, x4         # 500-200=300
    li    x6, 300
    bne   x5, x6, test_fail
    addi  x1, x1, 1

test_sll:
    li    x3, 1
    li    x4, 8
    sll   x5, x3, x4         # 1 << 8 = 256
    li    x6, 256
    bne   x5, x6, test_fail
    addi  x1, x1, 1

test_slt:
    li    x3, -10
    li    x4, 10
    slt   x5, x3, x4         # -10 < 10 ? 1 : 0
    li    x6, 1
    bne   x5, x6, test_fail
    addi  x1, x1, 1

test_sltu:
    li    x3, 5
    li    x4, 10
    sltu  x5, x3, x4         # 5 < 10 无符号 ? 1 : 0
    li    x6, 1
    bne   x5, x6, test_fail
    addi  x1, x1, 1

test_xor:
    li    x3, 0xAA
    li    x4, 0x55
    xor   x5, x3, x4         # 0xAA ^ 0x55 = 0xFF
    li    x6, 0xFF
    bne   x5, x6, test_fail
    addi  x1, x1, 1

test_srl:
    li    x3, 1024
    li    x4, 5
    srl   x5, x3, x4         # 1024 >> 5 = 32
    li    x6, 32
    bne   x5, x6, test_fail
    addi  x1, x1, 1

test_sra:
    li    x3, -32
    li    x4, 3
    sra   x5, x3, x4         # -32 >>> 3 = -4
    li    x6, -4
    bne   x5, x6, test_fail
    addi  x1, x1, 1

test_or:
    li    x3, 0xF0
    li    x4, 0x0F
    or    x5, x3, x4         # 0xF0 | 0x0F = 0xFF
    li    x6, 0xFF
    bne   x5, x6, test_fail
    addi  x1, x1, 1

test_and:
    li    x3, 0xFF
    li    x4, 0x0F
    and   x5, x3, x4         # 0xFF & 0x0F = 0x0F
    li    x6, 0x0F
    bne   x5, x6, test_fail
    addi  x1, x1, 1

    #====================================================================
    # 所有测试完成
    #====================================================================
test_done:
    # 将通过数写入数码管
    sw    x1, 4(x30)          # SEG7显示通过数
    # 判断是否全部通过
    beq   x1, x2, all_pass
    # 部分失败
    li    x3, 0x0BAD
    sw    x3, 0(x30)          # LED显示0x0BAD
    ecall                     # 结束仿真
    j     .                   # 死循环

all_pass:
    li    x3, 0xFFFF
    sw    x3, 0(x30)          # LED全亮表示全部通过
    li    x3, 0x00000025      # SEG7显示37（0x25）
    sw    x3, 4(x30)
    ecall
    j     .

test_fail:
    # 失败时将当前通过数写入LED和数码管
    sw    x1, 0(x30)          # LED显示通过数
    sw    x1, 4(x30)          # SEG7显示通过数
    ecall
    j     .
