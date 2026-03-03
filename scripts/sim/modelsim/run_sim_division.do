#============================================================================
# 文件名称: run_sim_division.do
# 文件说明: ModelSim 分赛区阶段仿真脚本
# 使用方法: vsim -do run_sim_division.do
#============================================================================

quit -sim
vlib work
vmap work work

vlog +define+JYD_STAGE_DIVISION \
    +incdir+../../../src/config \
    ../../../src/config/jyd_config.vh \
    ../../../src/cpu_core/pc.v \
    ../../../src/cpu_core/ifetch.v \
    ../../../src/cpu_core/idecode.v \
    ../../../src/cpu_core/regfile.v \
    ../../../src/cpu_core/execute.v \
    ../../../src/cpu_core/memaccess.v \
    ../../../src/cpu_core/writeback.v \
    ../../../src/cpu_core/hazard.v \
    ../../../src/cpu_core/bpu.v \
    ../../../src/cpu_core/cpu_top.v \
    ../../../src/soc/mem/imem.v \
    ../../../src/soc/mem/dmem.v \
    ../../../src/soc/bus/ahb_lite_mux.v \
    ../../../src/soc/bus/ahb_lite_decoder.v \
    ../../../src/soc/periph/seg7_led.v \
    ../../../src/soc/soc_top.v \
    ../../../src/testbench/tb_cpu_top.v \
    ../../../src/testbench/tb_soc_top.v

vsim -t 1ns work.tb_cpu_top

add wave -divider "Pipeline Stages"
add wave -hex /tb_cpu_top/u_cpu_top/u_pc/pc_out
add wave -hex /tb_cpu_top/u_cpu_top/u_ifetch/if_id_pc
add wave -hex /tb_cpu_top/u_cpu_top/u_execute/ex_mem_alu_result

add wave -divider "Hazard Control"
add wave /tb_cpu_top/u_cpu_top/u_hazard/fwd_a_sel
add wave /tb_cpu_top/u_cpu_top/u_hazard/fwd_b_sel
add wave /tb_cpu_top/u_cpu_top/u_hazard/stall_if
add wave /tb_cpu_top/u_cpu_top/u_hazard/flush_id

add wave -divider "BPU"
add wave /tb_cpu_top/u_cpu_top/u_bpu/predict_taken
add wave /tb_cpu_top/u_cpu_top/u_bpu/mispredict

add wave -divider "Results"
add wave -hex /tb_cpu_top/led_reg
add wave -hex /tb_cpu_top/seg7_reg

run 5ms
echo "Division Stage Simulation Complete"
