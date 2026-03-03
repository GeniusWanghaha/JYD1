#============================================================================
# 文件名称: run_sim_initial.do
# 文件说明: ModelSim 初赛阶段仿真脚本
# 使用方法: vsim -do run_sim_initial.do
# 依赖环境: ModelSim SE 10.7+ 或 QuestaSim
#============================================================================

# 退出之前的仿真
quit -sim

# 创建工作库
vlib work
vmap work work

# 编译配置文件和CPU核源码（初赛阶段）
vlog +define+JYD_STAGE_INITIAL \
    +incdir+../../../src/config \
    ../../../src/config/jyd_config.vh \
    ../../../src/cpu_core/pc.v \
    ../../../src/cpu_core/ifetch.v \
    ../../../src/cpu_core/idecode.v \
    ../../../src/cpu_core/regfile.v \
    ../../../src/cpu_core/execute.v \
    ../../../src/cpu_core/memaccess.v \
    ../../../src/cpu_core/writeback.v \
    ../../../src/cpu_core/cpu_top.v \
    ../../../src/soc/mem/imem.v \
    ../../../src/soc/mem/dmem.v \
    ../../../src/soc/periph/seg7_led.v \
    ../../../src/soc/soc_top.v \
    ../../../src/testbench/tb_cpu_top.v \
    ../../../src/testbench/tb_soc_top.v

# 加载仿真
vsim -t 1ns work.tb_cpu_top

# 添加波形
add wave -divider "Clock & Reset"
add wave /tb_cpu_top/clk
add wave /tb_cpu_top/rst_n

add wave -divider "PC"
add wave -hex /tb_cpu_top/u_cpu_top/u_pc/pc_out
add wave -hex /tb_cpu_top/u_cpu_top/u_pc/pc_next

add wave -divider "Instruction"
add wave -hex /tb_cpu_top/imem_addr
add wave -hex /tb_cpu_top/imem_data

add wave -divider "Decode"
add wave -hex /tb_cpu_top/u_cpu_top/u_idecode/alu_op
add wave -hex /tb_cpu_top/u_cpu_top/u_idecode/rs1_addr
add wave -hex /tb_cpu_top/u_cpu_top/u_idecode/rs2_addr
add wave -hex /tb_cpu_top/u_cpu_top/u_idecode/rd_addr
add wave -hex /tb_cpu_top/u_cpu_top/u_idecode/imm

add wave -divider "Execute"
add wave -hex /tb_cpu_top/u_cpu_top/u_execute/alu_result
add wave /tb_cpu_top/u_cpu_top/u_execute/branch_taken
add wave -hex /tb_cpu_top/u_cpu_top/u_execute/branch_target

add wave -divider "Memory"
add wave -hex /tb_cpu_top/dmem_addr
add wave -hex /tb_cpu_top/dmem_wdata
add wave /tb_cpu_top/dmem_we
add wave /tb_cpu_top/dmem_en

add wave -divider "Writeback"
add wave /tb_cpu_top/u_cpu_top/u_writeback/reg_write_out
add wave -hex /tb_cpu_top/u_cpu_top/u_writeback/rd_addr_out
add wave -hex /tb_cpu_top/u_cpu_top/u_writeback/rd_data_out

add wave -divider "Peripherals"
add wave -hex /tb_cpu_top/led_reg
add wave -hex /tb_cpu_top/seg7_reg

# 运行仿真
run 2ms

# 打印结果
echo "========================================="
echo " Initial Stage Simulation Complete"
echo "========================================="
