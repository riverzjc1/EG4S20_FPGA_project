# 仓库工作约定

默认采用 Minimum Sufficient Implementation：复用已有实现，只完成当前需求，不建立第二套工程或额外抽象，不重构无关代码。

## 当前入口

先读 `README.md`、`docs/reproduce.md`。当前权威源码是 2026-11-10 最终提交包整理出的 `projects/rhythm_game_m2_virtual/project/`；顶层为 `m2v_board_smoke_top`，器件 HX4S20C / EG4S20BG256，主时钟 50 MHz。钢琴已经包含在这套工程中。旧 Git 提交中的阶段状态不能覆盖当前入口。

- HDL、ROM、约束和构建顺序以 `project/td_project/board_smoke.prj` 及同目录 Tcl 为准。
- 核心文档放 `docs/`；工具和制造文件放各自 `projects/` 子目录。
- FPGA 工具在纯英文、无空格的绝对路径运行。不要另建 Vivado 工程。
- 优先复用安路官方 HDMI、PLL、FIFO、SDRAM IP。保持同步 RTL、复位释放和 CDC 处理；禁止通过错误约束掩盖时序问题。
- RTL 改动运行相关仿真，再检查 routed STA 与资源；单纯文档/目录整理不需要全工程综合。历史报告只能标为历史证据。
- 不擅自下载到板卡、写 TF/Flash。离线编谱、镜像检查和仿真可以直接做。
- 不提交视频、媒体载荷、固件、EDA 数据库、波形、工具缓存和安装包；运行数据通过 Release 提供。必要的 ROM `.hex`/`.vh` 属于源码输入，要保留。
- 不自动增加开源许可证覆盖厂商 IP 或第三方媒体，保留各自署名和许可。
- Git 主干为 `main`，远端 `riverzjc1/EG4S20_FPGA_project`。不强推、不重写历史。
- 精确暂存本任务文件，禁止 `git add .` / `git add -A`。用户明确要求提交或整理 GitHub 时可提交并推送，否则先保留本地改动。
