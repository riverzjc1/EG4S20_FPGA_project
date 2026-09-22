# M2-V6：无板卡媒体链路分层验证

## 结论

2026-09-22 实际运行 ModelSim SE-64 10.4 和 TD 6.2.168116：10 个功能测试全部出现 PASS，
官方派生 lab_ex5 工程完成综合、布局布线和 bitstream 生成，**最终时序未闭合**。
这是分层验证，不是整机全系统仿真通过，也不是可直接交付上板的游戏 bitstream。

没有修改游戏玩法 RTL，也没有覆盖已有网页反馈改动。此次新增测试台与运行脚本，
并修复 6 个旧 M2 `.do` 的批处理调用方式；没有执行 Git 提交或推送。

## 路径与复现

全部编译运行在英文目录，仓库仅保留源码、脚本、报告和精简证据。

- 最终 ModelSim 运行目录：`E:\FPGA_Sim\media_validation_20260922_145417\rhythm_game_m2_virtual\src\sim`
- TD 隔离副本：`E:\FPGA_Sim\media_validation_20260922\official_td`
- 原始本地例程：`E:\FPGA_Sim\hx4s20_official_2026\lab_ex4_tf` 和 `lab_ex5_i2s`
- 本文“例程”指上述本地版本，本次没有改动其 RTL；不宣称与出厂压缩包逐字一致。
- 证据归档：[media-validation-evidence](media-validation-evidence/)。完整工程、波形及 bitstream 留在英文运行目录，不加入仓库。

在仓库根目录 PowerShell 运行：

```powershell
& .\projects\rhythm_game_m2_virtual\scripts\run_media_validation.ps1
```

脚本默认创建时间戳英文目录；可用 `-RunRoot`、`-ModelSim`、`-OfficialRoot` 更换环境。
为防覆盖，目标运行目录必须不存在。`-SkipBaseline` 只跑新增媒体、SPI、720p 与例程音频共 4 项。
脚本同时检查进程退出码、日志中的 PASS 以及 Error/Fatal/FAIL；Warnings 会直接显示。
例程 RTL 为本地依赖，脚本不联网下载。测试模型不可综合，不加入 TD 工程。

TD 本轮在例程副本的以下目录依次执行同名脚本：

```text
src/td_project/HDMI1.4b_Transmitter_v1.0_Runs/syn_1
src/td_project/HDMI1.4b_Transmitter_v1.0_Runs/phy_1
```

每个目录中的命令为：

```powershell
& 'E:\Anlogic\TD_6.2.1_Engineer_6.2.168.116\bin\td_commands_prompt.exe' 'HDMI1.4b_Transmitter_v1.0.tcl'
```

综合数据库更新于 14:50:06；布局布线报告更新于 14:53:16；bitstream 更新于 14:53:18，
大小 629,624 字节。不是沿用复制前旧报告。

## 测试结果及覆盖边界

| 测试 | 本轮结果 | 实际验证内容 |
|---|---|---|
| sd_spi | PASS | 实例化例程 SD 控制器，连接 SPI 引脚级卡模型；CMD0/8/55/41/16/17、初始化 busy 后重试、延迟数据令牌、扇区 7 和 8 各 512 字节逐字节比较 |
| media_path | PASS | 例程 BMP 解码 RTL 读取两张真实 640×480 RGB888 BMP，每图 307,200 像素全部核对；非法 BMP 签名拒收；扇区服务带等待与字节间隙 |
| media_path 视频部分 | PASS | 行为帧缓存写入与底向上 BMP 翻转；按例程 DE/HS/VS 逐像素扫描两帧，每帧 420,000 时钟、307,200 有效像素，并导出 PPM |
| timing720 | PASS | 例程时序模块参数改为 1280×720；1,237,500 总周期、921,600 有效像素、HS 30,000 周期、VS 8,250 周期 |
| media_path 音频部分 | PASS | 50 MHz 下并行检查 6,132 个 PCM 采样，间隔仅 1041/1042 周期，左右声道一致且无未知值 |
| official_audio | PASS | 本地例程 tone→I2S receiver→ACR；3 ms 内 143 个音频帧、2 次 ACR、N=6144 |
| framebuffer | PASS | 既有行为双帧缓存、手动切图、自动切回 |
| ui_overlay | PASS | BMP 背景与标题/选曲/游戏/暂停/结算 OSD |
| pcm_sequence | PASS | 480 个 48 kHz 双声道 PCM 帧；导出 10 ms WAV，仅作接口测试，非音乐演示 |
| ui_snapshot | PASS | 请求/应答快照更新的功能一致性，不是物理亚稳态验证 |
| m1_snapshot_integration | PASS，5 条端口警告 | 判定 P=2、G=1、M=1 与像素域快照一致 |
| virtual_top | PASS，5 条端口警告 | 菜单→选曲→游戏→暂停→恢复→结算生命周期和 PCM 启停 |

表中 media_path 的三个子项属于一个测试进程；总计 10 个独立测试进程。
新增 4 项没有编译/仿真 Warning/Error。两个旧集成测试各有 5 条告警：
M1 新增 `judge_flash_ms`、`judge_lane`、`judge_type`、`note_active` 四个输出尚未接入旧 M2 实例。
它们不影响本轮统计/HUD 快照断言，但**不能据此声称 M2 已显示最新音符消除与命中特效**。
本次保留并记录这些警告，没有隐藏告警或顺手扩展集成范围。

旧 `.do` 曾使用 `vsim ... -do "run -all; quit -f"`，本轮外层批处理触发
`Ignoring nested -do argument`，导致进程退出 0 却未执行测试。已拆为 `vsim`、`run -all`、
`quit -f` 三条，重新跑完上述回归。只看退出码会漏掉此问题。

## 不能从本轮推出的结论

- SPI 两扇区测试与大 BMP 测试是分开的。大图片输入位于扇区服务接口，不是完整图片逐 SPI bit 传输；不验证 FAT、CRC、SDSC、拔卡或完整 SD 标准兼容性。SPI 初始化分频为加速仿真调整，不是实卡初始化频率证明。
- 缓存是 testbench 行为数组，写入同步、读出在像素采样点完成。**未接真实 SDRAM 控制器，不模拟刷新、突发、CAS 延迟、仲裁、DQ 三态或器件时序**；也未验证边显示边加载时的欠读和撕裂风险。
- 640×480 使用例程 25 MHz，约 59.52 Hz；720p 使用理想 74.25 MHz 测试时钟。720p 只验证扫描计数，不代表 720p 帧缓存带宽、PLL、TMDS 或显示器兼容性已经达标。
- 没有完整 HDMI 包/TMDS 接收端解码验收。ACR 测试使用理想 12.288 MHz；真实例程 PLL 频率/约束与理想 48 kHz 的一致性仍应核对。
- TD 综合的是本地 **lab_ex5 媒体基线**，不是加入游戏/HUD/频谱后的完整 M2。生成 bitstream 不等于时序通过、上电运行通过或现场要求完成。
- 此次没有新增频谱算法或游戏动画，也没有板测。

## TD 实测结果

| 指标 | 结果 |
|---|---:|
| 器件 | EG4S20BG256 |
| LUT | 3,971 / 19,600，20.26% |
| 寄存器 | 3,790 / 19,600，19.34% |
| BRAM9K | 20 / 64，31.25% |
| PLL | 3 / 4 |
| DSP | 0 / 29 |
| 最终 Setup WNS | **−6.699 ns** |
| 最终 Setup TNS | **−293.216 ns** |
| Setup 违例端点 | **70** |
| Hold WNS / TNS | +0.003 ns / 0 ns |
| STA coverage | 95.97% |

最差路径报告涉及 `U3/sdram.dq[0]` 到 `U3/sdram_syn_1.bpad`，
125 MHz 相位时钟与 `ext_mem_clk` 间预算为 4 ns。该证据表明下一步应核查 SDRAM
接口时钟、相位及 I/O 约束的建模，并确认是否存在真实实现问题；**不能仅凭这一条报告断定
控制器有逻辑 bug，更不能通过放宽约束或随意设置 false path 宣称修好**。
本轮保留原约束，未尝试掩盖违例。

以上资源仅是媒体基线，不可把剩余比例直接当作整机游戏/FFT 必定可用的资源承诺。

## 本地例程源码指纹（SHA-256）

```text
bmp_read.v
CA3F998FC71B06C9409D2F21F47136BB2DCFE9BF56DCB033DA63B431FCBE68F1
sd_card_top.v
D5031B5B809A8DF0A2C8CCA194A511C5F74236E810CBE5E8436359F9E5F26A39
color_bar.v
AFE1F56714EC58D2477BA1717E5A36C5A0DA5FE5C07D70D11AA5ACE710C4B152
```

## 推荐下一切片

优先补真实 SDRAM 控制器与匹配器件模型的读写/刷新测试，同时审计上述 SDRAM 时序约束。
通过后将 TF、缓存、640×480 扫描与 M2 OSD 接成同一可综合顶层，再验证 HDMI 音频封包。
保持 640×480 为验收主线，不先扩张到 720p。上板仍需检查电气连接、显示器兼容性及固化启动。
