# 竞业达杯 RISC-V CPU 设计文档（分赛区进阶版）

> **配置阶段**: `JYD_STAGE_DIVISION`
> **CPU架构**: 5级经典流水线（IF→ID→EX→MEM→WB）
> **指令集**: RV32I + RV32M（乘除法）

---

## 相对初赛版本的升级要点

| 特性 | 初赛 | 分赛区 |
|------|------|--------|
| CPU架构 | 单周期 | **5级流水线** |
| 指令集 | RV32I | **RV32I + RV32M** |
| 冒险处理 | 无 | **前推 + 暂停** |
| 分支预测 | 无 | **2位饱和计数器** |
| 总线 | 直连 | **AHB-Lite** |
| 定制指令 | 无 | **预留扩展接口** |

---

## 5级流水线架构

```mermaid
graph LR
    IF["IF<br/>取指"]
    ID["ID<br/>译码"]
    EX["EX<br/>执行"]
    MEM["MEM<br/>访存"]
    WB["WB<br/>写回"]
    
    IF --> |IF/ID寄存器| ID
    ID --> |ID/EX寄存器| EX
    EX --> |EX/MEM寄存器| MEM
    MEM --> |MEM/WB寄存器| WB
    
    EX -.->|前推| ID
    MEM -.->|前推| ID
    WB -.->|前推| ID
```

---

## 冒险处理 (hazard.v)

### 数据冒险

| 冒险类型 | 检测条件 | 解决方案 |
|----------|----------|----------|
| EX→ID前推 | EX.rd = ID.rs1/rs2 | ALU结果直接前推 |
| MEM→ID前推 | MEM.rd = ID.rs1/rs2 | MEM结果前推 |
| WB→ID前推 | WB.rd = ID.rs1/rs2 | WB数据前推 |
| Load-Use | EX是LOAD且rd=ID.rs | **暂停1周期** + 插入NOP气泡 |

### 控制冒险

分支指令和跳转指令在EX阶段确定结果后，冲刷IF和ID阶段已取出的错误指令。

---

## 分支预测器 (bpu.v)

采用**两位饱和计数器**动态分支预测：

```mermaid
stateDiagram-v2
    SNT: 强不跳转(00)
    WNT: 弱不跳转(01)
    WT: 弱跳转(10)
    ST: 强跳转(11)
    
    SNT --> WNT: 实际跳转
    WNT --> WT: 实际跳转
    WT --> ST: 实际跳转
    ST --> ST: 实际跳转
    
    ST --> WT: 实际不跳转
    WT --> WNT: 实际不跳转
    WNT --> SNT: 实际不跳转
    SNT --> SNT: 实际不跳转
```

- BHT表大小：256项
- BTB：存储跳转目标地址
- 预测错误时冲刷流水线并修正PC

---

## RV32M乘除法指令

| 指令 | 功能 | 实现方式 |
|------|------|----------|
| MUL | 乘法低32位 | Verilog `*` 运算符 |
| MULH | 有符号乘高32位 | `$signed` 扩展乘法 |
| MULHSU | 有符号×无符号高32位 | 混合符号乘法 |
| MULHU | 无符号乘高32位 | 无符号扩展乘法 |
| DIV | 有符号除法 | Verilog `/` 运算符 |
| DIVU | 无符号除法 | 无符号除法 |
| REM | 有符号取余 | Verilog `%` 运算符 |
| REMU | 无符号取余 | 无符号取余 |

> 除数为0时：DIV/DIVU返回`0xFFFFFFFF`，REM/REMU返回被除数。

---

## 定制指令扩展接口

### 扩展方法

1. 在`jyd_config.vh`中定义新操作码
2. 在`idecode.v`的`CUSTOM_OPCODE`分支中添加译码逻辑
3. 在`execute.v`的`ALU_CUSTOM`分支中添加执行逻辑

### 示例定制指令

| 指令 | funct3 | 功能 | 用途 |
|------|--------|------|------|
| CUSTOM_ADD3 | 000 | rd = rs1 + rs2 + imm | 三操作数加法 |
| CUSTOM_ANDOR | 001 | rd = (rs1 & rs2) \| imm | 复合逻辑 |
| CUSTOM_PACK | 010 | rd = {rs1[15:0], rs2[15:0]} | 半字打包 |

详细实现流程参见：[定制指令实现流程指南](定制指令实现流程指南.md)

---

## 参考文献

1. *The RISC-V Instruction Set Manual, Volume I: Unprivileged ISA*
2. Patterson & Hennessy, *Computer Organization and Design RISC-V Edition*
