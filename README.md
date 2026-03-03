#  RISC-V CPU 竞赛工程

> 基于RISC-V RV32I/RV32M/RV32F指令集的原创可扩展CPU设计，覆盖初赛→分赛区→总决赛全阶段。

---

## 🚀 快速开始

### 1. 切换竞赛阶段

编辑 `src/config/jyd_config.vh`，取消注释对应阶段的宏定义：

```verilog
// 初赛达标版（单周期CPU，RV32I 37条指令）
`define JYD_STAGE_INITIAL

// 分赛区进阶版（5级流水线，RV32I+RV32M，分支预测）
// `define JYD_STAGE_DIVISION

// 总决赛完整版（特权模式，RV32F，Cache，RT-Thread）
// `define JYD_STAGE_FINAL
```

> ⚠️ 同时只能启用一个阶段！

### 2. 仿真验证（ModelSim）

```bash
# 初赛仿真
cd scripts/sim/modelsim
vsim -do run_sim_initial.do

# 分赛区仿真
vsim -do run_sim_division.do

# 总决赛仿真
vsim -do run_sim_final.do
```

### 3. FPGA工程创建（Vivado）

```bash
# 初赛工程
cd scripts/fpga/vivado
vivado -mode batch -source create_project_initial.tcl

# 分赛区工程
vivado -mode batch -source create_project_division.tcl

# 总决赛工程
vivado -mode batch -source create_project_final.tcl
```

### 4. 上板验证

1. 将 `constraints/` 目录下对应阶段的约束文件复制到 FPGA 工程中。
2. 根据组委会提供的管脚约束替换占位符。
3. 进行综合、实现、生成比特流并下载到FPGA。

---

## 📁 工程结构

```
JYD1/
├── README.md                          # 本文件
├── docs/                              # 配套文档
│   ├── 初赛/                          # 初赛文档
│   ├── 分赛区/                        # 分赛区文档
│   └── 总决赛/                        # 总决赛文档
├── src/                               # 核心代码
│   ├── config/jyd_config.vh           # 全局配置（阶段切换）
│   ├── cpu_core/                      # CPU核心模块
│   ├── soc/                           # SoC集成模块
│   └── testbench/                     # 仿真测试
├── scripts/                           # 自动化脚本
│   ├── sim/                           # 仿真脚本
│   ├── fpga/                          # FPGA工程脚本
│   └── toolchain/                     # 工具链脚本
└── constraints/                       # FPGA约束模板
```

---

## 🏗️ 各阶段功能概览

| 特性 | 初赛 | 分赛区 | 总决赛 |
|------|------|--------|--------|
| CPU架构 | 单周期 | 5级流水线 | 5级流水线 |
| 指令集 | RV32I (37条) | RV32I + RV32M | RV32I + RV32M + RV32F |
| 冒险处理 | ❌ | ✅ 前推+暂停 | ✅ 前推+暂停 |
| 分支预测 | ❌ | ✅ 2位饱和计数器 | ✅ 2位饱和计数器 |
| 特权模式 | ❌ | ❌ | ✅ Machine模式 |
| CSR寄存器 | ❌ | ❌ | ✅ |
| 异常/中断 | ❌ | ❌ | ✅ |
| Cache | ❌ | ❌ | ✅ I-Cache + D-Cache |
| 总线 | 直连 | AHB-Lite | AHB-Lite |
| UART | ❌ | ❌ | ✅ |
| 定时器 | ❌ | ❌ | ✅ |
| 定制指令 | ❌ | ✅ 预留接口 | ✅ |
| RT-Thread | ❌ | ❌ | ✅ |
| 传感器/显示 | ❌ | ❌ | ✅ 附加题 |

---

## 📝 地址映射

| 地址范围 | 设备 | 阶段 |
|----------|------|------|
| `0x00000000 - 0x0000FFFF` | 指令存储器 (IMEM) | 全部 |
| `0x80000000 - 0x8000FFFF` | 数据存储器 (DMEM) | 全部 |
| `0x90000000 - 0x9000000F` | 数码管 + LED | 全部 |
| `0xA0000000 - 0xA000000F` | UART | 总决赛 |
| `0xB0000000 - 0xB000000F` | 机器定时器 | 总决赛 |
| `0xC0000000 - 0xC00000FF` | PLIC | 总决赛 |
| `0xD0000000 - 0xD000000F` | I2C (传感器) | 总决赛附加 |
| `0xE0000000 - 0xE000000F` | SPI (LCD/OLED) | 总决赛附加 |

> 总决赛阶段 IMEM/DMEM 扩容至 256KB（`0x00000000-0x0003FFFF` / `0x80000000-0x8003FFFF`）。

---

## ⚠️ 重要说明

1. **管脚约束**：`constraints/` 目录下的约束文件使用占位符，需替换为组委会指定的实际管脚。
2. **原创声明**：本工程全部代码为原创实现，仅参考 RISC-V 官方指令集手册（非特权/特权）。
3. **工具要求**：Xilinx Vivado 2020.2+ / Intel Quartus Prime 20.1+ / ModelSim SE 10.7+。

---

## 📚 参考文献

- *The RISC-V Instruction Set Manual, Volume I: Unprivileged ISA* (v20191213)
- *The RISC-V Instruction Set Manual, Volume II: Privileged Architecture* (v20211203)
- *RT-Thread 官方 RISC-V BSP 移植指南*
