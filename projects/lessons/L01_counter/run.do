# L01 run.do —— ModelSim 批处理脚本
# 用法（在 ModelSim 中执行）：
#   命令行: vsim -c -do run.do
#   GUI:    打开 ModelSim → Transcript 窗口输入  do run.do
# 会生成可查看的波形文件 wave.do 与列表窗口

# 清理并重建工作库
if {[file exists work]} { vdel -all }
vlib work
vlog counter.v tb_counter.v

# 以 GUI 方式加载（如果 vsim -c 则无波形，用 -gui 才有）
vsim work.tb_counter

# 把顶层 tb 下所有信号加入波形窗口
add wave -radix unsigned /tb_counter/clk
add wave -radix unsigned /tb_counter/rst_n
add wave -radix unsigned /tb_counter/cnt

# 运行 300ns
run 300ns

# 打开波形窗口并放大到全貌
wave zoom full
