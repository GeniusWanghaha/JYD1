#============================================================================
# 文件名称: create_project_division.tcl
# 文件说明: Xilinx Vivado 分赛区阶段工程创建脚本
# 使用方法: vivado -mode batch -source create_project_division.tcl
#============================================================================

set PART "xc7a35tcpg236-1"
set PROJECT_NAME "jyd_riscv_division"
set PROJECT_DIR "[file normalize [file dirname [info script]]/../../../build/vivado_division]"
set SRC_DIR "[file normalize [file dirname [info script]]/../../../src]"

create_project $PROJECT_NAME $PROJECT_DIR -part $PART -force
set_property verilog_define {JYD_STAGE_DIVISION} [current_fileset]

add_files -norecurse $SRC_DIR/config/jyd_config.vh
set_property is_global_include true [get_files jyd_config.vh]

add_files -norecurse [glob $SRC_DIR/cpu_core/*.v]
add_files -norecurse $SRC_DIR/soc/mem/imem.v
add_files -norecurse $SRC_DIR/soc/mem/dmem.v
add_files -norecurse [glob $SRC_DIR/soc/bus/*.v]
add_files -norecurse $SRC_DIR/soc/periph/seg7_led.v
add_files -norecurse $SRC_DIR/soc/soc_top.v

set_property top soc_top [current_fileset]
set_property -name {STEPS.SYNTH_DESIGN.ARGS.MORE OPTIONS} -value {-verilog_define JYD_STAGE_DIVISION} -objects [get_runs synth_1]

puts "Division Stage Vivado Project Created: $PROJECT_DIR"
close_project
