# 竞业达杯 RISC-V CPU 设计文档（总决赛完整版）

> **配置阶段**: `JYD_STAGE_FINAL`
> **CPU架构**: 5级流水线 + Machine特权模式 + Cache
> **指令集**: RV32I + RV32M + RV32F

---

## 总决赛新增特性

```mermaid
graph TD
    subgraph "总决赛完整版架构"
        CPU["CPU Core"]
        CSR["CSR寄存器<br/>mstatus/mie/mtvec/mepc/mcause"]
        EXC["异常/中断处理<br/>exception.v"]
        IC["I-Cache 8KB"]
        DC["D-Cache 8KB"]
        BUS["AHB-Lite 总线"]
        UART["UART 115200"]
        TIMER["MTimer"]
        PLIC["PLIC"]
        I2C["I2C<br/>SHT30"]
        SPI["SPI<br/>OLED"]
        SEG7["SEG7+LED"]
    end
    
    CPU --> CSR
    CPU --> EXC
    CPU --> IC --> BUS
    CPU --> DC --> BUS
    BUS --> UART
    BUS --> TIMER
    BUS --> PLIC
    BUS --> I2C
    BUS --> SPI
    BUS --> SEG7
    
    TIMER -->|timer_irq| PLIC
    UART -->|uart_irq| PLIC
    PLIC -->|ext_irq| EXC
```

---

## Machine特权模式

### CSR寄存器 (csr.v)

| CSR地址 | 名称 | 功能 |
|---------|------|------|
| 0x300 | mstatus | 机器状态（MIE/MPIE/MPP） |
| 0x301 | misa | 指令集架构（RV32IMF） |
| 0x304 | mie | 中断使能（MEIE/MTIE/MSIE） |
| 0x305 | mtvec | 异常入口地址（支持Direct/Vectored） |
| 0x340 | mscratch | 暂存寄存器 |
| 0x341 | mepc | 异常返回PC |
| 0x342 | mcause | 异常原因码 |
| 0x343 | mtval | 异常附加值 |
| 0x344 | mip | 中断挂起状态 |
| 0xB00 | mcycle | 周期计数器 |
| 0xB02 | minstret | 指令退休计数器 |

### 异常/中断处理 (exception.v)

| 异常 | mcause | 优先级 |
|------|--------|--------|
| 外部中断 | 0x8000000B | 最高 |
| 定时器中断 | 0x80000007 | 高 |
| 软件中断 | 0x80000003 | 中 |
| 非法指令 | 0x00000002 | 低 |
| 地址未对齐 | 0x00000004/6 | 低 |
| ECALL | 0x0000000B | 低 |

---

## Cache设计

| 参数 | I-Cache | D-Cache |
|------|---------|---------|
| 大小 | 8KB | 8KB |
| 映射方式 | 直接映射 | 直接映射 |
| 行大小 | 32字节 | 32字节 |
| 写策略 | — | 写回 |

---

## RT-Thread移植

详见 [RT-Thread移植说明](RT-Thread移植说明.md)

## 附加题设计

详见 [附加题_工业环境监测系统设计](附加题_工业环境监测系统设计.md)

---

## 参考文献

1. *The RISC-V Instruction Set Manual, Volume I: Unprivileged ISA*
2. *The RISC-V Instruction Set Manual, Volume II: Privileged Architecture*
3. *RT-Thread 官方RISC-V BSP移植指南*
