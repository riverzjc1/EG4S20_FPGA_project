# HX4S20C 首轮下载包｜2026-09-23

本机下载包：`E:\FPGA_Sim\hx4s20c_board_download_20260923_01`。它是板子到手后给 TD 下载器使用的 **FPGA 位流**，不是 PC 驱动，也不是 TF 卡文件。包内 `manifest.json` 保存位流大小、SHA256 和 routed 时序；下载前先核对实物型号 **HX4S20C / EG4S20BG256** 与哈希。本轮未连接板卡，未实际下载或固化。

| 顺序 | 文件 | 用途与验收边界 |
| --- | --- | --- |
| 1 | `01_board_selftest_TIMING_PASS.bit` | 先通过 USB-B 下载器加载到 FPGA 易失配置，观察六位数码管每 0.5 秒显示并轮转 `0` 到 `5`。routed setup/hold WNS 为 +15.292/+0.381 ns；不依赖 TF、SDRAM、HDMI。 |
| 2，仅排障 | `diagnostic_only/02_media_smoke_TIMING_FAIL.bit` | 首轮自检通过后，才用于观察 TF 初始化、BMP 帧缓存、HDMI 和六位状态显示。routed setup WNS **−6.565 ns**；只能帮助定位故障，**不可作为稳定运行、比赛交付或 Flash 固化版本**。 |

两个文件大小分别为 629643 与 629640 字节；SHA256 见包内 `manifest.json`。第一份与仓库的 [自检归档位流](board-selftest-evidence/board_selftest_TIMING_PASS.bit) 相同。第二份由 `E:\FPGA_Sim\board_smoke_status_20260923_01\td_project\s4_pr.db` 生成，与该次运行 `sources-sha256.csv` 的 39 项当前输入逐一核对一致，未纳入 Git。其源码/约束构建入口是 `scripts/run_board_smoke.ps1`，详情见 [媒体冒烟记录](2026-09-23-board-smoke-prep.md)。

TD 操作顺序：先检查 USB-B 下载器硬件 ID 并安装对应 TD 驱动；连接板卡后，在 TD 下载界面选 FPGA 易失配置下载和第 1 份 `.bit`，观察 KEY1 复位与数码管。成功后如需媒体排障，再选择第 2 份 `.bit`。**不要在首轮使用 Flash/固化命令。** 当前没有可固化的完整作品位流，媒体设计仍须解决 SDRAM 时序违例并通过板级实测。

媒体排障还需要专用 TF 测试卡：本机镜像 `E:\FPGA_Sim\board_media_20260923_01\hx4s20c_lba0_bmp_test.img` 的 SHA256 为 `0835D82A1193E08FF23547BE64210FD34E807EB182A1846E074C1A60AAE2834C`。镜像写入整张卡会覆盖分区表；不能使用有个人数据的卡。普通 FAT 卡上复制 BMP 文件不满足当前裸 LBA 0 读取方式。
