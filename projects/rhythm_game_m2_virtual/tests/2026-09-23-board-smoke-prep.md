# HX4S20C 板级冒烟工程准备｜2026-09-23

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
