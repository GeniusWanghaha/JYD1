# 竞业达杯 RISC-V CPU 设计文档（初赛达标版）

> **配置阶段**: `JYD_STAGE_INITIAL`
> **CPU架构**: 单周期 RV32I
> **指令集**: RV32I 全部37条指令

---

## 目录

1. [核心亮点预览](#核心亮点预览)
2. [项目背景](#项目背景)
3. [CPU整体架构](#cpu整体架构)
4. [分模块详细设计](#分模块详细设计)
5. [RV32I指令实现说明](#rv32i指令实现说明)
6. [FPGA上板实现方案](#fpga上板实现方案)
7. [参考文献](#参考文献)

---

## 核心亮点预览

| 指标 | 达成情况 |
|------|----------|
| RV32I 37条指令覆盖率 | **100%** |
| CPU架构 | 单周期，CPI=1 |
| 指令存储器 | 64KB（可配置） |
| 数据存储器 | 64KB（可配置） |
| 外设支持 | 8位数码管 + 16位LED |
| 可扩展性 | 模块化设计，一键切换至流水线版本 |

---

## 项目背景

本项目为竞业达杯A组「基于RISC-V指令集的CPU设计」竞赛参赛作品。初赛阶段的核心目标是实现一个**100%覆盖RV32I 37条基础指令的单周期CPU**，能够跑通企业示例测评程序，并在数码管+LED上显示测评结果。

---

## CPU整体架构

### 架构框图

```mermaid
graph LR
    subgraph CPU核["CPU Core (cpu_top.v)"]
        PC["PC模块<br/>pc.v"]
        IF["取指模块<br/>ifetch.v"]
        ID["译码模块<br/>idecode.v"]
        RF["寄存器堆<br/>regfile.v"]
        EX["执行模块<br/>execute.v"]
        MA["访存模块<br/>memaccess.v"]
        WB["写回模块<br/>writeback.v"]
    end

    subgraph SoC["SoC (soc_top.v)"]
        IMEM["指令存储器<br/>imem.v (64KB)"]
        DMEM["数据存储器<br/>dmem.v (64KB)"]
        SEG7["数码管+LED<br/>seg7_led.v"]
    end

    PC -->|PC值| IF
    IF -->|地址| IMEM
    IMEM -->|指令| IF
    IF -->|指令| ID
    ID -->|寄存器地址| RF
    RF -->|寄存器数据| EX
    ID -->|控制信号| EX
    EX -->|结果/地址| MA
    MA -->|地址| DMEM
    DMEM -->|数据| MA
    MA -->|地址| SEG7
    MA -->|数据| WB
    WB -->|写回| RF
    EX -->|分支| PC
```

### 数据通路

单周期CPU在**一个时钟周期**内完成指令的取指→译码→执行→访存→写回全过程。

```mermaid
sequenceDiagram
    participant PC
    participant IMEM
    participant Decode
    participant RegFile
    participant ALU
    participant DMEM
    participant WB

    Note over PC,WB: 单个时钟周期
    PC->>IMEM: 发送PC地址
    IMEM->>Decode: 返回32位指令
    Decode->>RegFile: 发送rs1/rs2地址
    RegFile->>ALU: 返回操作数
    Decode->>ALU: 发送控制信号+立即数
    ALU->>DMEM: 发送地址/数据（LOAD/STORE）
    DMEM->>WB: 返回读数据
    ALU->>WB: 发送ALU结果
    WB->>RegFile: 写回结果到rd
    ALU->>PC: 分支跳转信号
```

---

## 分模块详细设计

### PC模块 (pc.v)

| 端口 | 方向 | 宽度 | 说明 |
|------|------|------|------|
| `clk` | 入 | 1 | 系统时钟 |
| `rst_n` | 入 | 1 | 异步复位 |
| `branch_taken` | 入 | 1 | 分支跳转成立 |
| `branch_target` | 入 | 32 | 跳转目标地址 |
| `pc_out` | 出 | 32 | 当前PC值 |
| `pc_next` | 出 | 32 | 下一个PC值 |

**功能**: 复位后PC=`0x00000000`。每个时钟上升沿更新为`pc_next`。`pc_next`的选择：分支成立时为`branch_target`，否则为`pc_out + 4`。

### 取指模块 (ifetch.v)

单周期模式下直接透传指令和PC，零延迟。

### 译码模块 (idecode.v)

完整实现RV32I六种指令格式的立即数扩展（R/I/S/B/U/J型），生成ALU操作码、访存控制、写回选择等全部控制信号。

### 寄存器堆 (regfile.v)

- 32个32位通用寄存器，x0恒为0
- 双端口异步读出，单端口同步写入
- 内建写后读前推（避免同周期数据冲突）

### 执行模块 (execute.v)

ALU支持全部RV32I算术/逻辑运算：ADD/SUB/SLL/SLT/SLTU/XOR/SRL/SRA/OR/AND。分支判断支持BEQ/BNE/BLT/BGE/BLTU/BGEU。

### 访存模块 (memaccess.v)

支持LB/LH/LW/LBU/LHU/SB/SH/SW全部访存操作，含字节级地址对齐与写使能生成。

### 写回模块 (writeback.v)

四路写回选择：ALU结果、存储器数据、PC+4、立即数（LUI）。

---

## RV32I指令实现说明

| 序号 | 指令 | 类型 | 描述 | 实现状态 |
|------|------|------|------|----------|
| 1 | LUI | U | 加载高20位立即数 | ✅ |
| 2 | AUIPC | U | PC+高20位立即数 | ✅ |
| 3 | JAL | J | 跳转并链接 | ✅ |
| 4 | JALR | I | 寄存器跳转并链接 | ✅ |
| 5 | BEQ | B | 相等跳转 | ✅ |
| 6 | BNE | B | 不等跳转 | ✅ |
| 7 | BLT | B | 小于跳转（有符号） | ✅ |
| 8 | BGE | B | 大于等于跳转（有符号） | ✅ |
| 9 | BLTU | B | 小于跳转（无符号） | ✅ |
| 10 | BGEU | B | 大于等于跳转（无符号） | ✅ |
| 11 | LB | I | 加载字节（符号扩展） | ✅ |
| 12 | LH | I | 加载半字（符号扩展） | ✅ |
| 13 | LW | I | 加载字 | ✅ |
| 14 | LBU | I | 加载字节（零扩展） | ✅ |
| 15 | LHU | I | 加载半字（零扩展） | ✅ |
| 16 | SB | S | 存储字节 | ✅ |
| 17 | SH | S | 存储半字 | ✅ |
| 18 | SW | S | 存储字 | ✅ |
| 19 | ADDI | I | 加立即数 | ✅ |
| 20 | SLTI | I | 小于立即数置位 | ✅ |
| 21 | SLTIU | I | 无符号小于立即数置位 | ✅ |
| 22 | XORI | I | 异或立即数 | ✅ |
| 23 | ORI | I | 或立即数 | ✅ |
| 24 | ANDI | I | 与立即数 | ✅ |
| 25 | SLLI | I | 逻辑左移立即数 | ✅ |
| 26 | SRLI | I | 逻辑右移立即数 | ✅ |
| 27 | SRAI | I | 算术右移立即数 | ✅ |
| 28 | ADD | R | 加法 | ✅ |
| 29 | SUB | R | 减法 | ✅ |
| 30 | SLL | R | 逻辑左移 | ✅ |
| 31 | SLT | R | 小于置位 | ✅ |
| 32 | SLTU | R | 无符号小于置位 | ✅ |
| 33 | XOR | R | 异或 | ✅ |
| 34 | SRL | R | 逻辑右移 | ✅ |
| 35 | SRA | R | 算术右移 | ✅ |
| 36 | OR | R | 或 | ✅ |
| 37 | AND | R | 与 | ✅ |

> ECALL/EBREAK/FENCE 作为空操作处理（NOP行为）。

---

## FPGA上板实现方案

1. 使用Vivado TCL脚本创建工程：`scripts/fpga/vivado/create_project_initial.tcl`
2. 替换约束文件中的管脚映射为组委会指定的实际管脚
3. 综合→实现→生成比特流→下载到FPGA
4. 按下复位键后，CPU从地址`0x00000000`开始执行测试程序
5. 测试结果通过LED和数码管显示

---

## 参考文献

1. *The RISC-V Instruction Set Manual, Volume I: Unprivileged ISA, Version 20191213*
2. *RISC-V非特权指令集手册（中文翻译版）*
