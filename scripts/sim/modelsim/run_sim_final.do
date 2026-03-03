#============================================================================
# 文件名称: run_sim_final.do
# 文件说明: ModelSim 总决赛阶段仿真脚本
# 使用方法: vsim -do run_sim_final.do
#============================================================================

quit -sim
vlib work
vmap work work

vlog +define+JYD_STAGE_FINAL \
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
    ../../../src/cpu_core/csr.v \
    ../../../src/cpu_core/exception.v \
    ../../../src/cpu_core/cpu_top.v \
    ../../../src/soc/mem/imem.v \
    ../../../src/soc/mem/dmem.v \
    ../../../src/soc/mem/cache/icache.v \
    ../../../src/soc/mem/cache/dcache.v \
    ../../../src/soc/bus/ahb_lite_mux.v \
    ../../../src/soc/bus/ahb_lite_decoder.v \
    ../../../src/soc/periph/seg7_led.v \
    ../../../src/soc/periph/uart.v \
    ../../../src/soc/periph/mtimer.v \
    ../../../src/soc/periph/plic.v \
    ../../../src/soc/periph/sensor_i2c.v \
    ../../../src/soc/periph/lcd_spi.v \
    ../../../src/soc/soc_top.v \
    ../../../src/testbench/tb_cpu_top.v \
    ../../../src/testbench/tb_soc_top.v

vsim -t 1ns work.tb_soc_top

add wave -divider "System"
add wave /tb_soc_top/clk
add wave /tb_soc_top/rst_n

add wave -divider "CPU & CSR"
add wave -hex /tb_soc_top/u_soc_top/u_cpu/u_pc/pc_out

add wave -divider "Peripherals"
add wave -hex /tb_soc_top/led
add wave -hex /tb_soc_top/seg7_sel
add wave -hex /tb_soc_top/seg7_data

add wave -divider "UART"
add wave /tb_soc_top/uart_txd

run 20ms
echo "Final Stage Simulation Complete"
