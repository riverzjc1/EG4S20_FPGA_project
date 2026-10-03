# HX4S20C 板级冒烟工程准备｜2026-09-23

## 2026-10-03 UI 基础设施后续更新

本轮仅显示升级：PLAY固定判定字图、combo/三类计数数字、局部暂停；RESULT四组数字与MAX COMBO；TITLE/SELECT边框/箭头与集中布局；单张公共BMP及四页美术参考。生产640×480、50MHz/+8ns媒体配置、四键窗口/计时/状态机及玩家路径未改。snapshot原mailbox补max_combo，108bit压力测试通过。A2 39033、S3七项、UI约395万golden像素、S4生命周期及50/125MHz官方SDRAM/OSD回归通过。

最终运行 `E:/FPGA_Sim/ui_board_20261003_02`：post-route **7809 LUT、3871 REG、18 BRAM9K、20 DSP**；setup **+0.581ns**、hold **+0.003ns**、STNS/HTNS0、STA覆盖99.91%，读FIFO仍2BRAM；SDC/引脚未改。新UI未生成bit、下载、写TF/Flash、commit/push，也未宣称新版已实板或完成S4真实SPI整机长测。前一四键实板+0.784/+0.011ns及候选bit继续保留，不能与本轮源码混称同一版本。

本轮说明：[UI报告](../../../docs/UI_视觉基础设施_640x480_2026-10-03.md)；[资源规范](../assets/ui/README.md)；证据：[ui-20261003-evidence](ui-20261003-evidence/)。

## 已准备

- 顶层：`src/board/m2v_board_smoke_top.v`，把 S4 核接到官样 PLL、片上 `EG_PHY_SDRAM_2M_32`、TF SPI、HDMI。板载 KEY1（A2）复位；KEY2（B2）进入游戏/暂停；KEY3（C1）在选曲界面切换。KEY2/KEY3 做 20 ms 消抖。
- 上电后 SD 初始化完成且 BMP 解码器就绪时，自动请求**从裸扇区 LBA 0** 读一张 640×480、24-bit BMP。当前顶层只用于首张图和画面/音频链路排障；不代表四键游戏、自动轮播或 FAT 文件读取已实现。
- `src/board/hx4s20c_smoke.adc` 包含 TF、HDMI、SDRAM、按键和六位数码管的 28 条管脚分配，已逐条与本机官样 `lab_ex5_i2s` 的 `pin.adc` 核对一致。`src/board/hx4s20c_smoke.sdc` 约束内部时钟；**板外 TF/HDMI 时序尚未完整约束**。
- 数码管用于黑屏排障，电气位号 0～5 依次显示：TF 初始化、BMP 读取已发起、图像写入完成、显示帧有效、任一媒体错误、游戏 UI 状态。前五位用 `0/1`，第六位用 `0～5`（开场/标题/选曲/游玩/暂停/结果）；具体从左到右的物理方向须上板确认。图像写入完成位在本次复位前保持 `1`；错误位取媒体核的粘滞错误标志。
- 一键构建入口：从仓库根目录运行 `& .\projects\rhythm_game_m2_virtual\scripts\run_board_smoke.ps1 -RunRoot E:\FPGA_Sim\board_smoke_<新名字>`。该入口复制源码、记录 SHA256、检查 ModelSim 绑定、运行 TD 综合/布局/布线、核查 FIFO BRAM 映射；不会把负 WNS 当成通过，也不会自动生成 bitstream。

## 本次实现结果与限制

运行目录：`E:\FPGA_Sim\board_smoke_20260923_02`。ModelSim 顶层绑定成功；TD routed 实现完成；读 FIFO 保持 **2 BRAM**，全设计 **7276 LUT、3605 寄存器、18 BRAM9K**。最终 routed setup WNS **−6.565 ns**、STNS **−292.826 ns**，最差仍在 125 MHz SDRAM 接口；hold WNS +0.027 ns。因此**尚未达到时序验收，也没有经板级验证的可交付位流**。本地 TD 对实现数据库另行生成了排障专用 `board_smoke_DIAGNOSTIC_TIMING_FAIL.bit`（629640 字节，SHA256 `624E1D0B87E9637D9538E6C56DDD137FB2D563AD4A5B2D24979A341655E700D0`）；文件名刻意保留 `TIMING_FAIL`，不可用于最终固化/比赛交付。它未写入任何实物板卡。

追加数码管状态后的运行目录：`E:\FPGA_Sim\board_smoke_status_20260923_01`。独立的 `tb_m2v_board_status.sv` 短仿真通过，整机顶层 ModelSim 绑定通过；TD routed 结果为 **7785 LUT、3647 寄存器、18 BRAM9K**，读 FIFO 仍为 **2 BRAM**。setup WNS **−6.565 ns**、STNS **−295.880 ns**，hold WNS **+0.011 ns**，所以仍是**排障版本，未达到时序验收**。本地更新的 `board_smoke_status_DIAGNOSTIC_TIMING_FAIL.bit` 为 629640 字节，SHA256 `A9EDC133F51E2684DC38E4495C7EC58387346C5B0DE7B16028367CAE801B1AE5`；它取代上一段没有状态显示的排障位流，未下载到实物板。新增数码管诊断约增加 509 LUT，不解决既有 SDRAM 时序违例。

50 MHz / 8 ns SDRAM 相位的**隔离诊断顶层**曾得到 setup WNS +0.521 ns，但后续短帧缓存测试出现刷新超时；把刷新触发点进一步提前后又出现首帧 `zzzzzz` 读回错误，**功能失败**。因此未替换此板级顶层的官样 125 MHz PLL。详见同日 `2026-09-23-sdram-phase-timing-check.md`。

## 板子到手后的最短顺序

1. 核对实物板为 HX4S20C、芯片为 EG4S20BG256，先下载仓库 `tests/board-selftest-evidence/board_selftest_TIMING_PASS.bit`，观察六位数码管按 0→5 每 0.5 秒移动；细节见 `2026-09-23-board-selftest.md`。这一步不需要 TF 卡和显示器。先在当前 Windows TD 环境试下载；只有本机驱动不工作时再尝试虚拟机，虚拟机必须能独占直通板载 USB 下载器。
2. 用**专门测试卡**准备 LBA 0 BMP，确认其确实是 640×480、24-bit、无压缩且方向与现有解码器一致。`scripts/prepare_board_bmp_image.ps1` 只生成本地镜像文件，不会访问物理磁盘。本次生成的 `E:\FPGA_Sim\board_media_20260923_01\hx4s20c_lba0_bmp_test.img` 为 **922112 字节 / 1801 扇区**，SHA256 `0835D82A1193E08FF23547BE64210FD34E807EB182A1846E074C1A60AAE2834C`；输入是 `assets/card_image_0.bmp`。将此镜像写入**整张卡的 LBA 0** 会覆盖分区表/文件系统，**不要对保存个人数据或视频素材的卡这么做**。本轮未写卡。
3. 需要比较 SDRAM 实测时，才下载带数码管状态的 `board_smoke_status_DIAGNOSTIC_TIMING_FAIL.bit`。先记录六位状态，再看 HDMI 静态图和游戏 UI；只要出现不稳定、花屏或欠读，就回到 SDRAM 时钟/刷新排障。由于 setup WNS 为负，不要把“某次能显示”当成时序已闭合。

这里的“下载顶层”指 FPGA RTL 顶层和由 TD 生成的配置位流，**不是 PC 下载驱动**。虚拟机是可选的 TD/驱动运行环境，不改变 FPGA 顶层或时序问题。

本机 TD 安装包同时有 `driver\dl-cable\win10\cyusb.inf`（`VID_0547&PID_1002`，Anlogic USB Cable）与 `driver\al-link\win10\x64\anlocyusb.inf`（`VID_336C&PID_1001`～`1004`，AL-Link 系列）。板子尚未到手，**不能预判其 USB 硬件 ID 或先装某一种驱动**。接板后在 Windows 设备管理器查 USB-B 下载口的硬件 ID，再选匹配的 INF；板上的 USB-UART Type-C 是另一接口。若采用虚拟机，先把该 USB-B 设备独占直通到虚拟机，在虚拟机里核对同一硬件 ID 后再装驱动与运行 TD。

官样 `bmp_read` 虽支持逐扇区扫描 BMP 头，但当前 S4 核没有接通该入口，而且扫描方式仍假定 BMP 文件的扇区连续；它不是 FAT 文件系统解析器。为避免改动已验收的媒体核心，本轮板级冒烟先使用独立测试卡与固定 LBA。正常格式化卡上“复制一个 BMP 文件”目前不能保证被这份位流找到。

## 2026-10-03：50 MHz 时序修正与四键慢速练习

- 10月2日媒体排障版已由用户确认 TF 背景图、HDMI、111101 状态、菜单/暂停/结果和声音符合预期。照片：`E:/FPGA_Sim/handoff_20261002/board_media_title_111101_20261002.jpg`。
- 50 MHz/+8 ns 媒体候选版 setup +1.092 ns、hold +0.003 ns；用户随后反馈“似乎没差别”。这是表现一致的观察，未记为完整新版逐项复验。
- 已将该修正纳入板级构建：板用 PLL/global_def 固定50 MHz，帧缓存读数据延后一拍、200 ns guard、10 μs刷新触发。默认125 MHz仿真配置保留。
- 用户选择四个板载按键打音符，并要求简单谱面。本版仅四个单音符，左到右在2/4/6/8秒判定；PERFECT ±100 ms、GOOD ±300 ms，8.4秒结果。沿用四音PCM，单音延长到2秒；不是外部音乐/可编辑谱面验收。
- KEY1/2/3/4=A2/B2/B1/C1，对应左到右四轨。菜单KEY2开始/重开，KEY4选曲；SW1=C8上拨复位、下拨正常，SW2=C7上拨暂停、下拨继续。SW6上拨显示数码管。引脚据官方手册第18/19页和8_key_sw约束核对。
- 新位流：`E:/FPGA_Sim/hx4s20c_board_download_20260923_01/04_four_key_practice_TIMING_PASS_CANDIDATE.bit`。SHA256 `678E6B1102EB985A1BCD55B6A7EF02C630D863EB1A9F477EFD0BF964B7279546`。用户手动 PROGRAM_SRAM/5 MHz；现有TF裸BMP镜像不用重写。
- 当前板级 routed setup WNS **+0.784 ns**、STNS0；hold WNS **+0.011 ns**、HTNS0；覆盖99.91%，8140 LUT/3828 REG/18 BRAM/22 DSP。SDC未新增时序豁免；外部TF/HDMI接口仍需实板确认。新四键位流尚未板测，未写Flash。
- 50 MHz帧缓存回归：921600写入、2457600像素、8完整帧、8 μs服务暂停和刷新期限核对通过；`E:/FPGA_Sim/s2_sdram50_repo_20261003_01/td_project/framebuffer.log`。125 MHz原配置同量回归也通过：`E:/FPGA_Sim/s2_repo125_20261003_01/td_project/framebuffer.log`。
- 新练习行为测试通过（四轨显示时刻、消抖、PERFECT/GOOD/错键MISS、暂停/继续、结果/重开）；复跑 `scripts/run_s3_validation.ps1 -Cases practice`。日志 `E:/FPGA_Sim/s3_practice_canonical_20261003_01/practice.log`。A2 39033差分、原S3 render/scene亦通过。没有声称新50 MHz版本已完成S4真实SPI/HDMI整机长测。
- 构建复跑 `scripts/run_board_smoke.ps1`；本轮完整源码/约束/TD报告/bitgen TCL在 `E:/FPGA_Sim/board_practice_20261003_01`，全部构建输入哈希已核对。未提交/推送Git，未自动下载。

### 2026-10-03 四键练习实板反馈

用户在本对话报告已观察到 GOOD/PERFECT 判定反馈，并明确确认暂停和复位正确；同时描述 MISS 红色反馈并询问结果汇总。源码核对：PERFECT 青蓝色（#6EF5FF）、GOOD 黄色（#FFD055）、MISS 红粉色（#FF728B）；练习窗口分别为±100 ms和±300 ms。结算页现有 RESULT 标题及三类计数长度条，没有判定文字或具体数字。记录为用户实测的四键判定/暂停/复位通过，不扩大为长期稳定性、新S4长测或完整作品验收。本轮仅更新记录，未改RTL、重新生成位流、下载、写Flash或提交Git。


### 2026-10-03 GitHub/Notion进度核对与证据归档

同步前GitHub main与本地HEAD均为4559294；GitHub仍只有上一轮备份，Notion顶部技术口径仍为9月22日，末尾有10月2日备份记录。本轮将当前四键练习源码、板用50 MHz PLL/刷新定义、测试台、位流及证据同步归档，保留其他支线与历史状态。当前固定谱面是四音练习，不是完整曲目/可编辑谱面平台；判定文字和结果数字仍未实现。下一步优先完善这两项最小显示，再推进完整简单曲目与载谱，之后验收固化及长期稳定性。

仓库内可复核证据统一在[board-practice-evidence](board-practice-evidence/)，包括当前bit、完整内部STA报告/资源/时序例外、构建输入哈希、回归日志和旧媒体版照片。`sha256.csv`覆盖所有归档文件。照片来自10月2日旧媒体版，不当作新版四键判定截图；暂停/复位与GOOD/PERFECT反馈属于用户口述板测证据。50 MHz测试台在该目录保留，可用已归档板用global_def和官样依赖复跑；125 MHz默认仿真入口保持不变。完整TD数据库与官样依赖仍在本机`E:/FPGA_Sim`，本轮未重跑仿真/实现或操作硬件。


### 2026-10-03 M1正式视听候选

正式资源/TF写卡/回归/内部STA及06候选位流已核对，实际SRAM下载与画面比例/试听待人工；正式背景LBA4096、Demo PCM LBA8192，旧LBA0测试图保留。游戏仍640×480四音练习，8.4秒RESULT，窗口/时基/Auto-Play路径不变。最终setup +1.092ns、hold +0.003ns、7948 LUT/4021 REG/20 BRAM/20 DSP，TNS0。下载父目录`E:/FPGA_Sim/hx4s20c_board_download_20261003_m1_01/`，PROGRAM_SRAM/5MHz，不写Flash。详见[M1报告](../../../docs/M1_正式视听基线_2026-10-03.md)与[m1证据](m1-20261003-evidence/acceptance.json)。


## 2026-10-03 M2完整歌曲候选

正式40秒/84颗实际PCM起音谱面、sample消费主时基、固定四键/1秒8档预读与强化反馈已接入。SW3=C6（官方手册印刷18页/合并PDF35页及8_key_sw约束核对），下MANUAL/上AUTO可实时切换，125ms保护窗，不重启音乐/谱面/计数。640×480保持；用户已确认显示器全屏拉伸，新背景以完整16:9母版压入640×480进行反向补偿，M1 crop留档。

两局逐样本/输出CDC、全部谱面预读、P/G/M与SW3、像素/229bit快照、最终A2/S3、真实SPI/BMP/SDRAM/PCM前缀通过。最终routed10290 LUT/4006 REG/20 BRAM/0 DSP，setup+0.336ns、hold+0.003ns、TNS0、coverage99.88%，无新增SDC例外。

候选父目录：`E:/FPGA_Sim/hx4s20c_board_download_20261003_m2_01/`，Add `07_M2_complete-song_rhythm-cue_SW3_V01_TIMING_PASS_CANDIDATE.bit`，PROGRAM_SRAM/5MHz；M1文件未覆盖、未写Flash。TF已备份首8MiB并更新LBA4096媒体，全量读回匹配。M2 SRAM下载、实际音乐节奏/字体/比例与第二局人工核收仍待做。完整说明见[交付报告](../../../docs/M2_完整歌曲节奏闭环交付报告_2026-10-03.md)，回归见[M2索引](2026-10-03-m2-complete-song.md)。
