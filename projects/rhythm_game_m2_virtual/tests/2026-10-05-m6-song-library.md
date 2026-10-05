# M6：20首通用TF曲库自动回归

固定19号视觉/字体/正式84与226双谱，21号CUSTOM接口保持。新增03..20独立曲包、自动目录/双向选曲、旧CUSTOM额外入口；只复用当前判定及两张SELECT卡片。

## 已完成验证

| 覆盖 | 结果与证据目录（E:/FPGA_Sim下） |
|---|---|
| PC编谱/MIDI/TF/CUSTOM/完整歌曲包 | 13组单测PASS；library_timing_capacity_02/pc-tests.log |
| UART谱协议异常/CRC/commit/旧槽保护 | 58检查5提交；library_unit_final_01/protocol.log |
| 真实115200 UART | 50MHz，±1.6%波特率、毛刺、frame、reset PASS；library_unit_final_01/uart.log |
| 原M6 Manual/Auto/P-G-M/Pause/Replay/第二局/1024/Max | 16局46检查PASS；library_unit_final_01/game.log |
| 旧TF冷启/更新/墓碑/半包/CRC/timeout/CDC/1024 | 15局56检查97扇区PASS；library_unit_final_01/tf.log |
| 新目录20曲/跳空/环绕/Song20/03-04/删除/旧音频地址回退 | 14局334扇区PASS；library_timing_capacity_02/library.log；含120秒1024-note包Manual/Auto/全MISS/Combo/Max/Pause/第二局 |
| 新SELECT真实像素/SONG01-20/CUSTOM标签 | 1,228,800像素4页面PASS；library_ui_02 |
| 新音频源/描述符/暂停/Replay/实际SPI | 4800真实03/04 PCM样本、30扇区PASS；library_spi_final_01/library_audio |
| 原TF经实际CMD17/官方FIFO解析 | 3扇区1536字节PASS；library_spi_final_01/m6_tf_spi |
| 原双曲完整PCM与CDC/Auto/LISTEN/Pause/Replay | 4局12,480,000 PCM、12,482,200跨域样本，sent=delivered PASS；library_frozen_01/dual、watch |
| M3/M4/状态快照CDC | 2575检查、6,451,200像素、418快照（3比例/停止源/复位）PASS；library_frozen_01/player、music_ui、snapshot |
| 正式Manual与判定边界/容量 | 2局226-note、452检查、520容量fixture PASS；library_capacity_01 |
| MENU/INTRO/SFX源切换/循环/重开 | 2,136,256 PCM、8351请求PASS；library_menu_01 |
| 实际板级KEY/SW适配 | PASS；library_board_adapter_01；注册启动完成信号后library_reset_adapter_03再次PASS，含PLL停钟复位/再次启动、SW1即时复位，Errors=0、Warnings=0 |
| 新整机实际SPI/BMP/官方SDRAM/像素/PCM/local/Pause/Replay/LISTEN | timing寄存补丁前library_media_final_01、补丁后library_timing_media_02均PASS：7000真实PCM、2张BMP、10,750,150像素、43,560局部检查；最终9分56秒，Errors=0、Warnings=41（厂商IP端口） |
| 实卡03/04音乐+谱提交/完整回读/原资源保护 | PASS；library_card_20261005_01，前64MiB与旧CUSTOM16KiB完全一致 |
| 19号基线保护 | 443文件PASS；恢复包baseline-protection.json：正式ROM、全部已跟踪美术/字体/媒体和SDC与19号一致；ADC保留20/21号已加入的UART F12/D12、22号未改 |

真实新增PCM整机测试播放的是歌曲前缀，之后在fixture推动sample position验证Result时长门限，不计为完整90/100秒实板听歌。全部音符另由目录游戏回归验证，整首PCM由PC实卡SHA回读验证。新曲实板冷启/HDMI听感/按键实玩/Flash固化尚未执行。

统一回归入口：`scripts/run_m6_regression.ps1 -SongLibrary -RunRoot E:/FPGA_Sim/fresh_library_regression`。`-SongPack`可指定恢复包里的five-song-source.zip，默认本地作曲归档。

仅厂商FIFO/受保护IP已知端口告警；项目新增RTL无未知告警。全部日志保留真实执行结果。

## 实现核收

第一轮library_sta_01：routed setup -2.228ns、TNS -143.966ns，hold +0.030ns，不接受、不生成可下载bit。关键SD所有权到BMP路径增加对齐byte/valid/END寄存；SELECT模式及package时长上限寄存，移除菜单decode直接进入判定与谱事件检查的链路。原时钟/引脚/SDC例外保持。最终routed结果、bit/hash与来源一致性核收后追加。

第二轮library_sta_02：routed18883LUT/7085REG/47BRAM9K/5DSP，setup -1.905ns/TNS -64.637ns、hold +0.038ns/TNS0，仍不接受。像素 +0.291ns、mem -0.076ns；主要剩余是原启动计数decode到100MHz复位树的recovery，以及官方FIFO的Gray→binary路径。将启动完成decode寄存（启动延后一晶振周期、SW1异步立即断言不变），适配回归通过；第三轮seed3/max_fanout40，未改SDC或FIFO功能。
