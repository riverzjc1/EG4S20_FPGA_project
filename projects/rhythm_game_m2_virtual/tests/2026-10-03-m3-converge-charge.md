# M3 自动回归与候选证据

主报告：[M3左右夹逼交付](../../../docs/M3_左右夹逼节奏提示交付报告_2026-10-03.md)。证据在 `m3-20261003-evidence/`；原M2测试与位流作为历史保留。

```powershell
# 新建纯英文目录；正式玩家/像素/229bit快照/实际完整两局歌曲
./projects/rhythm_game_m2_virtual/scripts/run_m3_validation.ps1 -RunRoot E:/FPGA_Sim/m3_new
# 单独比较预读速度，边界 + 最近音符 + 原判定/开关路径
./projects/rhythm_game_m2_virtual/scripts/run_m3_validation.ps1 -RunRoot E:/FPGA_Sim/m3_fast_new -Cases player -PreviewMs 450
./projects/rhythm_game_m2_virtual/scripts/run_m3_validation.ps1 -RunRoot E:/FPGA_Sim/m3_slow_new -Cases player -PreviewMs 900
./projects/rhythm_game_m2_virtual/scripts/run_s3_validation.ps1 -FormalBackground -RunRoot E:/FPGA_Sim/m3_s3_new
./projects/rhythm_game_m2_virtual/scripts/run_renderer_a2.ps1 -RunRoot E:/FPGA_Sim/m3_a2_new
./projects/rhythm_game_m2_virtual/scripts/run_s4_validation.ps1 -M2Song -Cases m1_media,lifecycle,pcm_cdc -RunRoot E:/FPGA_Sim/m3_s4_new
./projects/rhythm_game_m2_virtual/scripts/run_board_smoke.ps1 -RunRoot E:/FPGA_Sim/m3_routed_new
```

`-PreviewMs`只改变player用例实例，production默认值在板级 `PREVIEW_MS=600`；变更实机速度需透传参数重新实现bit。两个参数都会基于48kHz生成16个常量门限，判定窗口不受参数影响。

实际本轮目录：`m3_visual_20261003_04`（player/snapshot及初版UI）、`m3_visual_20261003_05`（最终字形UI）、`m3_font_s3_20261003_01`（旧字形0～255再核）、`m3_fast_20261003_01`、`m3_slow_20261003_01`、`m3_song_20261003_01`、`m3_s3_20261003_01`、`m3_a2_20261003_01`、`m3_s4_20261003_01`；均在 `E:/FPGA_Sim/`。

PNG来自实际RTL RGB输出；`*_fullscreen.png`只是软件缩放至16:9的观看参考，不是720P生产输出或实际显示器照片。`scope-and-inputs.json`证明媒体/谱面/CDC/约束及判定计数段保持M2；CSV记录每轮实际输入hash。最终资源/STA/位流manifest见主报告与证据目录。

实板未下载/核收时只能记为自动工程候选通过。重点请人工核600ms预读的手动可读性、到中心时节拍、宽屏字体、AUTO实时接管、pause/resume及第二局。
