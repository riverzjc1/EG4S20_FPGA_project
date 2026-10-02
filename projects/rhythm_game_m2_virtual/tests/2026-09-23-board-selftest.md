# HX4S20C 首次下载自检位流｜2026-09-23

## 用途与预期现象

这是板子到手后**先于 TF、SDRAM、HDMI**下载的最小自检。使用 50 MHz 晶振、KEY1 低有效复位和六位数码管。下载后按一下 KEY1，数码管应每 **0.5 秒**移动一次点亮位置，依次显示 `0、1、2、3、4、5`，然后回到 `0`。其余位熄灭。测试不依赖 TF 卡、显示器或音频设备。

若 TD 无法识别 USB-B 下载器，先核对设备管理器的 USB 硬件 ID 与 TD 驱动 INF；不要先改 RTL。若可下载但数码管不动，检查板卡电源、KEY1、50 MHz 晶振和板卡型号；若移动方向/字符与预期不同，记录实物现象再核对数码管丝印与官方管脚表。此时不要把 TF/HDMI 故障混进首轮定位。

## 结果

源码：`src/board/m2v_board_selftest_top.v`；约束：`src/board/hx4s20c_selftest.adc` 与 `.sdc`；短测试台：`src/sim/tb_m2v_board_selftest.sv`。16 条 ADC 引脚分配与官方 `lab_ex5_i2s` `pin.adc` 逐条一致。

运行入口：

```powershell
& .\projects\rhythm_game_m2_virtual\scripts\run_board_selftest.ps1 -RunRoot E:\FPGA_Sim\board_selftest_<新名字>
```

该脚本记录输入 SHA256，先跑 ModelSim 六位循环测试，再进行 TD 综合、布局布线；只有 routed setup 和 hold WNS 均非负时才生成 bitstream。本次 `E:\FPGA_Sim\board_selftest_20260923_01` 结果：仿真 PASS，routed setup WNS **+15.292 ns**、hold WNS **+0.381 ns**。位流在 `td_project\board_selftest_TIMING_PASS.bit`，629643 字节，SHA256 `B4DC85B51DF6342303688E9B33EB98C00C24BE4EBB4F97D2032BDA6BF853473F`。

可直接交给队友的副本已归档在 [board-selftest-evidence/board_selftest_TIMING_PASS.bit](board-selftest-evidence/board_selftest_TIMING_PASS.bit)，同目录保存功能日志、routed 报告、构建输入 SHA256、结果 JSON 与证据文件哈希。它与上述本机原始位流的 SHA256 完全一致。

这证明本地自检设计的内部 50 MHz 时序与位流生成通过；**尚未证明真实板卡下载、数码管电气或其它外部接口**。下载后只运行在 SRAM 配置中；不要在首轮自检时固化到 QSPI Flash。板测现象需另行记录。

## 2026年10月2日首次实板验证

用户通过BitWriter手动下载`01_board_selftest_TIMING_PASS.bit`，模式PROGRAM_SRAM、5MHz，目标EG4S20BG256。TD日志`E:/Anlogic/TD_6.2.1_Engineer_6.2.168.116/bin/log/bw_2026-10-02_22-28-09.log`记录相同位流路径、JTAG配置和`GUI-1001 : Downloading succeeded!`。下载包SHA256仍为`B4DC85B51DF6342303688E9B33EB98C00C24BE4EBB4F97D2032BDA6BF853473F`。

用户将SW6上推切到数码管，重新下载后保持通电且不按其它按键，确认数字依次为0、1、2、3、4、5并循环；位置从正面左起第三位移动到最右位，每次一位亮，约每半秒移动。结论：首次SRAM下载与50MHz计数/六位数码管显示实板自检通过。观察依据为用户现场反馈，无照片或视频；用户进一步确认短按KEY1后立即回到起始位置显示0，KEY1复位实板验证通过。

初次反馈为0至9及更多符号，与本位流不符；重新下载后的受控观察符合预期。用户随后反馈上次按错了按键，判断误按Config；该反馈与重新加载默认Flash例程的解释一致，未作独立复现。未写Flash，未验证TF、SDRAM、HDMI、音频或完整游戏；整体媒体时序违例仍开放。