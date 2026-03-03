#!/bin/bash
#============================================================================
# 文件名称: compile_test_programs.sh
# 文件说明: RISC-V测试程序交叉编译脚本
# 使用方法: bash compile_test_programs.sh
# 依赖环境: riscv32-unknown-elf-gcc 工具链
#           安装方法: 参见 https://github.com/riscv-collab/riscv-gnu-toolchain
#============================================================================

# 工具链前缀（根据实际安装路径修改）
CROSS_COMPILE=riscv32-unknown-elf-

# 编译器和链接器
AS=${CROSS_COMPILE}as
CC=${CROSS_COMPILE}gcc
LD=${CROSS_COMPILE}ld
OBJCOPY=${CROSS_COMPILE}objcopy
OBJDUMP=${CROSS_COMPILE}objdump

# 源文件目录
SRC_DIR="../../../src/testbench/test_programs"
OUT_DIR="../../../build/test_programs"

# 创建输出目录
mkdir -p ${OUT_DIR}

echo "========================================="
echo " JYD RISC-V Test Program Compiler"
echo "========================================="

#--------------------------------------------
# 编译汇编测试程序
#--------------------------------------------
compile_asm() {
    local src=$1
    local name=$(basename $src .s)
    echo "[ASM] Compiling ${name}..."
    
    # 汇编
    ${AS} -march=rv32im -mabi=ilp32 -o ${OUT_DIR}/${name}.o ${src}
    
    # 链接（起始地址0x00000000）
    ${LD} -Ttext=0x00000000 -o ${OUT_DIR}/${name}.elf ${OUT_DIR}/${name}.o
    
    # 生成二进制文件
    ${OBJCOPY} -O binary ${OUT_DIR}/${name}.elf ${OUT_DIR}/${name}.bin
    
    # 生成十六进制文件（用于$readmemh加载）
    ${OBJCOPY} -O verilog ${OUT_DIR}/${name}.elf ${OUT_DIR}/${name}.hex
    
    # 生成反汇编（用于调试）
    ${OBJDUMP} -d ${OUT_DIR}/${name}.elf > ${OUT_DIR}/${name}.dis
    
    echo "  -> ${OUT_DIR}/${name}.hex"
}

#--------------------------------------------
# 编译C语言测试程序
#--------------------------------------------
compile_c() {
    local src=$1
    local name=$(basename $src .c)
    echo "[C]   Compiling ${name}..."
    
    # 编译（无标准库，裸机环境）
    ${CC} -march=rv32im -mabi=ilp32 -O2 -nostdlib -nostartfiles \
          -Ttext=0x00000000 \
          -o ${OUT_DIR}/${name}.elf ${src}
    
    ${OBJCOPY} -O binary ${OUT_DIR}/${name}.elf ${OUT_DIR}/${name}.bin
    ${OBJCOPY} -O verilog ${OUT_DIR}/${name}.elf ${OUT_DIR}/${name}.hex
    ${OBJDUMP} -d ${OUT_DIR}/${name}.elf > ${OUT_DIR}/${name}.dis
    
    echo "  -> ${OUT_DIR}/${name}.hex"
}

#--------------------------------------------
# 编译所有测试程序
#--------------------------------------------
echo ""
echo "--- Assembly Programs ---"
compile_asm ${SRC_DIR}/rv32i_test.s
compile_asm ${SRC_DIR}/jyd_initial_test.s
compile_asm ${SRC_DIR}/jyd_division_test.s

echo ""
echo "--- C Programs ---"
compile_c ${SRC_DIR}/jyd_final_test.c

echo ""
echo "========================================="
echo " Compilation Complete!"
echo " Output: ${OUT_DIR}/"
echo "========================================="
