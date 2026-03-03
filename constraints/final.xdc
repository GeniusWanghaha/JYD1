##============================================================================
## 文件名称: final.xdc
## 文件说明: 总决赛阶段FPGA管脚约束模板（Xilinx XDC格式）
##           在初赛约束基础上增加UART、I2C、SPI管脚
## 适用芯片: [组委会指定芯片型号，如XC7A35T]
## 注    意: 请根据组委会提供的官方管脚约束文件替换以下占位管脚
## 作    者: 王哪跑
## 创建日期: 2026-03-03
##============================================================================

## === 基础管脚（同初赛约束，参见initial.xdc） ===
set_property -dict {PACKAGE_PIN W5 IOSTANDARD LVCMOS33} [get_ports clk]
create_clock -period 20.000 -name sys_clk [get_ports clk]

set_property -dict {PACKAGE_PIN R2 IOSTANDARD LVCMOS33} [get_ports rst_n]

## LED和数码管管脚（省略，同initial.xdc）

##====================================================================
## UART管脚
## [需根据组委会提供的官方管脚约束文件替换]
##====================================================================
set_property -dict {PACKAGE_PIN A18 IOSTANDARD LVCMOS33} [get_ports uart_rxd]
set_property -dict {PACKAGE_PIN B18 IOSTANDARD LVCMOS33} [get_ports uart_txd]

##====================================================================
## I2C管脚（传感器，附加题）
## [需根据组委会提供的官方管脚约束文件替换]
##====================================================================
set_property -dict {PACKAGE_PIN C17 IOSTANDARD LVCMOS33} [get_ports i2c_scl]
set_property -dict {PACKAGE_PIN D18 IOSTANDARD LVCMOS33 PULLUP true} [get_ports i2c_sda]

##====================================================================
## SPI管脚（OLED显示屏，附加题）
## [需根据组委会提供的官方管脚约束文件替换]
##====================================================================
set_property -dict {PACKAGE_PIN E18 IOSTANDARD LVCMOS33} [get_ports spi_sclk]
set_property -dict {PACKAGE_PIN F18 IOSTANDARD LVCMOS33} [get_ports spi_mosi]
set_property -dict {PACKAGE_PIN G18 IOSTANDARD LVCMOS33} [get_ports spi_cs_n]
set_property -dict {PACKAGE_PIN H17 IOSTANDARD LVCMOS33} [get_ports spi_dc]
