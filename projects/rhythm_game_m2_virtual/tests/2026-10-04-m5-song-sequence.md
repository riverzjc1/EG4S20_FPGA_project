> 本轮后续验收入口：[Hybrid补丁](../../../docs/M5_混合动态视觉补丁_2026-10-04.md)，证据`hybrid-20261004-evidence/`。初版历史数值不用于新位流。

# M5 Song Package / TITLE序列帧回归

交付报告：[M5](../../../docs/M5_歌曲视觉包与序列帧基础设施交付报告_2026-10-04.md)。原始证据：[m5-20261004-evidence](m5-20261004-evidence/)。工程基线M4.1已获负责人实板认可；M5 SRAM下载与真实卡持续吞吐待人工。

## 重跑

使用新的纯英文目录，ModelSim 10.4与现有TD官方IP。完整入口默认包含loop/nonloop及实际CMD17/BMP/SDRAM动画、原生SPI音频：

```powershell
& projects/rhythm_game_m2_virtual/scripts/run_m5_validation.ps1 -RunRoot E:/FPGA_Sim/m5_verify_new
```

`-SkipSpi`仅快速装载调度/时钟单元测试，不代表媒体链通过。完整媒体case耗时较长；现有SPI官方IP仍采用既有vendor警告白名单，新项目警告视为失败。

```powershell
python projects/rhythm_game_m2_virtual/scripts/prepare_song_package.py --package projects/rhythm_game_m2_virtual/assets/songs/demo_song_01/song.json --output E:/FPGA_Sim/song01_new
python projects/rhythm_game_m2_virtual/scripts/analyze_animation_bandwidth.py --frame-ms 354.002 --output E:/FPGA_Sim/animation-bandwidth.json
```

资源工具与有序帧输入两条路径生成动画镜像SHA相同；header逐字节等于生产板级header，chart ROM除首行注释外完全等于原84-note ROM。静态/音频组件与TF原备份对应区域逐字节一致。

## 覆盖与证据范围

| 检查 | 证据 | 边界 |
|---|---|---|
| loop/nonloop、第一帧、预取、慢载保持前帧、消隐commit、Pause/Resume/Replay/第二局/在途reset/非法头 | release/loop0.log、loop1.log | 受控装载fixture，包含1/2/4/6/8/30FPS deadline与样本模式 |
| 原生SPI/BMP/真实SDRAM双bank动画，全部写/显示像素比较，退出TITLE恢复静态后PCM/暂停 | release/media.log | 当前640×480，serializer未跑高速时钟；不冒称新增TMDS串行验收 |
| 原生CMD17音频，变动token延迟、pause/end/replay/abort | release/audio.log | prefix PCM，完整PCM另由full-song验证 |
| 静态fallback媒体链 | static-spi/ | BACKGROUND_ANIMATION=0，完整307200像素写入、1200 PCM |
| 40秒完整两局/84note/RESULT/PCM输出CDC/实际音乐视觉/SW3 | full-song/ | 3840000 PCM字节等价，最终音频准入pipeline |
| M4.1音乐像素、UI、Live SW3玩家、快照CDC | m4-regression/ | 仅使用四份各自PASS日志；未将早期song fixture失败合并为整套通过 |
| routed/area/47输入hash/bit | routed/、download/、routed-input-verification.json | 实现前后源字节匹配，未修改约束；首轮失败保留routed-rejected/ |
| TF备份/写入/全量回读/前8MiB不变 | tf/ | USB物理读写通过，不能当作板卡SPI吞吐实测 |
| 30FPS实验 | bandwidth.json | 带宽与串行服务模拟；没有30FPS硬件动画或RGB565解码 |

慢装载测试先断言late_ticks>0，最后在途reset将late_ticks清零，所以PASS行late=0不能解释为没有注入延迟。非法BMP头拒绝回退与永久卡无响应是不同情况：后者保留前台完整帧但需复位/静态候选。

早期媒体仿真已有功能PASS但testbench超时literal触发vlog-2597；改为64bit后最终完整复跑。早期裸SPI音频fixture在CMD16结束前提交脉冲，修正等待后复跑。生产SD/IP、HDMI serializer、判定窗/玩家事件路径、snapshot/renderer/compositor未为测试修改；受保护输入列表见protected-inputs.json。

## 人工核收

TF插回板卡，PROGRAM_SRAM/5MHz下载11_M5，TITLE停留5秒看轻微扫动，快切SELECT/PLAY检查完整帧和歌曲开头；AUTO完整40秒、SW2暂停/恢复、RESULT第二局及SW1reset。M5未人工核收前不写实板PASS。G:0MB是扇区0直接BMP的原始媒体布局，不格式化。
