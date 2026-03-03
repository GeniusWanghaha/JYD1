#============================================================================
# 文件名称: create_project_initial.tcl
# 文件说明: Xilinx Vivado 初赛阶段工程创建脚本
# 使用方法: vivado -mode batch -source create_project_initial.tcl
# 依赖环境: Xilinx Vivado 2020.2+
# 注    意: 芯片型号需根据组委会指定替换
#============================================================================

# === 配置参数 ===
# [需根据组委会指定芯片型号替换，如 xc7a35tcpg236-1]
set PART "xc7a35tcpg236-1"
set PROJECT_NAME "jyd_riscv_initial"
set PROJECT_DIR "[file normalize [file dirname [info script]]/../../../build/vivado_initial]"
set SRC_DIR "[file normalize [file dirname [info script]]/../../../src]"
set CONSTRAINT_DIR "[file normalize [file dirname [info script]]/../../../constraints]"

# === 创建工程 ===
create_project $PROJECT_NAME $PROJECT_DIR -part $PART -force

# === 设置Verilog宏定义 ===
set_property verilog_define {JYD_STAGE_INITIAL} [current_fileset]

# === 添加源文件 ===
# 配置文件
add_files -norecurse $SRC_DIR/config/jyd_config.vh
set_property is_global_include true [get_files jyd_config.vh]

# CPU核心模块
add_files -norecurse [glob $SRC_DIR/cpu_core/*.v]

# SoC存储器
add_files -norecurse $SRC_DIR/soc/mem/imem.v
add_files -norecurse $SRC_DIR/soc/mem/dmem.v

# 外设（初赛仅数码管+LED）
add_files -norecurse $SRC_DIR/soc/periph/seg7_led.v

# SoC顶层
add_files -norecurse $SRC_DIR/soc/soc_top.v

# === 设置顶层模块 ===
set_property top soc_top [current_fileset]

# === 添加约束文件 ===
# [需根据组委会提供的约束文件替换]
# add_files -fileset constrs_1 -norecurse $CONSTRAINT_DIR/initial.xdc

# === 编译设置 ===
set_property -name {STEPS.SYNTH_DESIGN.ARGS.MORE OPTIONS} -value {-verilog_define JYD_STAGE_INITIAL} -objects [get_runs synth_1]

# === 关闭工程 ===
puts "========================================="
puts " Initial Stage Vivado Project Created"
puts " Location: $PROJECT_DIR"
puts "========================================="
close_project
