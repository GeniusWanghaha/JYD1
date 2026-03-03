# RT-Thread RISC-V 移植说明

---

## 1. 移植概述

将RT-Thread实时操作系统移植到本RISC-V CPU上，实现多线程调度、Shell交互等功能。

### 硬件要求
- Machine特权模式支持（CSR读写、异常/中断处理）
- MTimer定时器（系统节拍源）
- UART串口（Shell交互）
- 256KB IMEM + 256KB DMEM

---

## 2. BSP创建步骤

### 步骤1: 创建BSP目录
```
rt-thread/bsp/jyd-riscv/
├── board/
│   ├── board.c          # 板级初始化
│   ├── board.h          # 硬件地址定义
│   └── linker.ld        # 链接脚本
├── drivers/
│   ├── drv_uart.c       # UART驱动
│   └── drv_timer.c      # 定时器驱动（系统节拍）
├── applications/
│   └── main.c           # 应用主函数
├── Kconfig
├── SConscript
└── rtconfig.h           # RT-Thread配置
```

### 步骤2: 启动文件 (startup.S)
```assembly
.section .text.entry
.globl _start
_start:
    # 设置栈指针
    la sp, _stack_top
    # 设置mtvec（异常入口）
    la t0, trap_handler
    csrw mtvec, t0
    # 跳转到C入口
    call rt_hw_board_init
    call rtthread_startup
    j .
```

### 步骤3: 中断处理
```c
void trap_handler(void) {
    uint32_t mcause;
    csrr(mcause, mcause);
    if (mcause & 0x80000000) {
        // 中断
        if ((mcause & 0x7F) == 7) {
            // 定时器中断 → RT-Thread时钟节拍
            rt_tick_increase();
            // 重新设置mtimecmp
        }
    } else {
        // 异常处理
    }
}
```

### 步骤4: 系统节拍配置
- MTimer频率 = 系统时钟 = 50MHz
- RT-Thread节拍 = 1000Hz（每1ms一次中断）
- mtimecmp增量 = 50000000 / 1000 = 50000

### 步骤5: UART驱动适配
实现`rt_hw_serial_register()`并注册到RT-Thread设备框架，支持Shell（FinSH）。

---

## 3. 验证步骤

1. 编译RT-Thread BSP：`scons --exec-path=/path/to/riscv-toolchain/bin`
2. 生成hex文件，加载到IMEM
3. 连接UART串口终端（115200波特率）
4. 复位后应看到RT-Thread启动日志：

```
 \ | /
- RT -     Thread Operating System
 / | \     4.x.x build Mar 2026
 2006 - 2026 Copyright by RT-Thread team
msh >
```

5. 输入`list_thread`命令验证多线程调度
6. 输入`ps`命令查看线程状态

---

## 4. 常见问题

| 问题 | 原因 | 解决方案 |
|------|------|----------|
| 无启动日志 | UART未正确初始化 | 检查波特率分频 |
| 系统挂死 | 中断未正确配置 | 检查mtvec和mie |
| Shell无响应 | UART接收中断未使能 | 检查PLIC配置 |
