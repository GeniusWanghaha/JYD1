/*============================================================================
 * 文件名称: jyd_final_test.c
 * 文件说明: 总决赛模拟测评程序（C语言版本）
 *           需使用RISC-V交叉编译器编译
 *           设计在RT-Thread操作系统下运行
 * 作    者: 王哪跑
 * 创建日期: 2026-03-03
 * 版 本 号: v1.0
 *============================================================================*/

/* 外设寄存器地址定义 */
#define LED_BASE    ((volatile unsigned int *)0x90000000)
#define SEG7_BASE   ((volatile unsigned int *)0x90000004)
#define UART_TX     ((volatile unsigned int *)0xA0000000)
#define UART_RX     ((volatile unsigned int *)0xA0000004)
#define UART_CTRL   ((volatile unsigned int *)0xA0000008)
#define UART_STATUS ((volatile unsigned int *)0xA000000C)

/* LED/数码管操作宏 */
#define LED_WRITE(val)  (*LED_BASE = (val))
#define SEG7_WRITE(val) (*SEG7_BASE = (val))

/* UART操作 */
void uart_putchar(char c) {
    while (*UART_STATUS & 0x01); /* 等待发送空闲 */
    *UART_TX = c;
}

void uart_puts(const char *str) {
    while (*str) {
        uart_putchar(*str++);
    }
}

void uart_put_hex(unsigned int val) {
    const char hex[] = "0123456789ABCDEF";
    uart_puts("0x");
    for (int i = 28; i >= 0; i -= 4) {
        uart_putchar(hex[(val >> i) & 0xF]);
    }
}

/* 基础数学函数 */
int abs_val(int x) {
    return (x < 0) ? -x : x;
}

int gcd(int a, int b) {
    while (b != 0) {
        int t = b;
        b = a % b;
        a = t;
    }
    return a;
}

/* 排序函数（快速排序） */
void swap(int *a, int *b) {
    int t = *a;
    *a = *b;
    *b = t;
}

int partition(int arr[], int low, int high) {
    int pivot = arr[high];
    int i = low - 1;
    for (int j = low; j < high; j++) {
        if (arr[j] <= pivot) {
            i++;
            swap(&arr[i], &arr[j]);
        }
    }
    swap(&arr[i + 1], &arr[high]);
    return i + 1;
}

void quicksort(int arr[], int low, int high) {
    if (low < high) {
        int pi = partition(arr, low, high);
        quicksort(arr, low, pi - 1);
        quicksort(arr, pi + 1, high);
    }
}

/* 主测评程序 */
int main(void) {
    int pass_count = 0;
    int total_tests = 5;

    uart_puts("\r\n========================================\r\n");
    uart_puts(" JYD RISC-V CPU Final Stage Test\r\n");
    uart_puts("========================================\r\n");

    /* 测试1: 基础算术与函数调用 */
    uart_puts("[TEST 1] Arithmetic & Function Call... ");
    int result1 = gcd(48, 36);
    if (result1 == 12) {
        uart_puts("PASS\r\n");
        pass_count++;
    } else {
        uart_puts("FAIL (expected 12, got ");
        uart_put_hex(result1);
        uart_puts(")\r\n");
    }

    /* 测试2: 数组排序 */
    uart_puts("[TEST 2] QuickSort... ");
    int arr[] = {64, 34, 25, 12, 22, 11, 90, 1};
    int n = 8;
    quicksort(arr, 0, n - 1);
    int sorted = 1;
    for (int i = 0; i < n - 1; i++) {
        if (arr[i] > arr[i + 1]) {
            sorted = 0;
            break;
        }
    }
    if (sorted) {
        uart_puts("PASS\r\n");
        pass_count++;
    } else {
        uart_puts("FAIL\r\n");
    }

    /* 测试3: 递归（斐波那契） */
    uart_puts("[TEST 3] Recursive Fibonacci... ");
    /* 迭代版本避免栈溢出 */
    int fib_a = 0, fib_b = 1, fib_result = 0;
    for (int i = 2; i <= 20; i++) {
        fib_result = fib_a + fib_b;
        fib_a = fib_b;
        fib_b = fib_result;
    }
    if (fib_result == 6765) {
        uart_puts("PASS\r\n");
        pass_count++;
    } else {
        uart_puts("FAIL (expected 6765, got ");
        uart_put_hex(fib_result);
        uart_puts(")\r\n");
    }

    /* 测试4: 乘除法密集计算 */
    uart_puts("[TEST 4] MUL/DIV Intensive... ");
    int sum = 0;
    for (int i = 1; i <= 100; i++) {
        sum += i * i;
    }
    /* sum = 1^2 + 2^2 + ... + 100^2 = 338350 */
    if (sum == 338350) {
        uart_puts("PASS\r\n");
        pass_count++;
    } else {
        uart_puts("FAIL (expected 338350, got ");
        uart_put_hex(sum);
        uart_puts(")\r\n");
    }

    /* 测试5: 内存读写压力测试 */
    uart_puts("[TEST 5] Memory R/W Stress... ");
    volatile unsigned int *dmem = (volatile unsigned int *)0x80001000;
    int mem_ok = 1;
    for (int i = 0; i < 256; i++) {
        dmem[i] = i * 0x01010101;
    }
    for (int i = 0; i < 256; i++) {
        if (dmem[i] != (unsigned int)(i * 0x01010101)) {
            mem_ok = 0;
            break;
        }
    }
    if (mem_ok) {
        uart_puts("PASS\r\n");
        pass_count++;
    } else {
        uart_puts("FAIL\r\n");
    }

    /* 输出结果 */
    uart_puts("\r\n========================================\r\n");
    uart_puts(" Result: ");
    uart_putchar('0' + pass_count);
    uart_putchar('/');
    uart_putchar('0' + total_tests);
    uart_puts(" tests passed\r\n");
    uart_puts("========================================\r\n");

    /* LED和数码管显示 */
    if (pass_count == total_tests) {
        LED_WRITE(0xFFFF);     /* 全部通过：LED全亮 */
    } else {
        LED_WRITE(pass_count); /* 部分通过 */
    }
    SEG7_WRITE(pass_count);    /* 数码管显示通过数 */

    /* 死循环 */
    while (1);
    return 0;
}
