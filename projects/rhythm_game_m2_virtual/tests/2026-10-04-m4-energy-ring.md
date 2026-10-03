# M4回归与实现入口（2026-10-04）

[完整报告](../../../docs/M4_中央能量核心与环形频谱交付报告_2026-10-04.md) · [证据](m4-20261004-evidence/) · [44个routed输入hash](m4-20261004-evidence/routed/sources-sha256.csv) · [受保护M3输入](m4-20261004-evidence/protected-inputs.json)

最终工程通过；M4实板核收未自动完成。M3工程完成、真人手感等外接控制器。

重跑需全新纯英文目录，默认ModelSim/TD路径沿现有工程：

```powershell
& projects/rhythm_game_m2_virtual/scripts/run_m4_validation.ps1 -RunRoot E:/FPGA_Sim/m4_repeat_fresh
& projects/rhythm_game_m2_virtual/scripts/run_s3_validation.ps1 -FormalBackground -RunRoot E:/FPGA_Sim/m4_s3_repeat_fresh
& projects/rhythm_game_m2_virtual/scripts/run_s4_validation.ps1 -M2Song -Cases m1_media,lifecycle,pcm_cdc -RunRoot E:/FPGA_Sim/m4_s4_repeat_fresh
& projects/rhythm_game_m2_virtual/scripts/run_renderer_a2.ps1 -RunRoot E:/FPGA_Sim/m4_a2_repeat_fresh
& projects/rhythm_game_m2_virtual/scripts/run_board_smoke.ps1 -RunRoot E:/FPGA_Sim/m4_routed_repeat_fresh
```

board runner仅生成实现报告，必须独立核对routed setup/hold非负、TNS0，才能bitgen。当前正式实现root为 `E:/FPGA_Sim/m4_board_routed_20261004_03`。首版−0.038ns已拒绝，未生成发布bit。

最终数据：12250 LUT/4538 REG/20 BRAM/4 DSP，setup+0.355/hold+0.003ns，TNS0。输入44项均匹配当前文件；没有新增约束例外。LUT略超旧12K目标250，器件62.5%。

证据对应：`unit_final`为最终26bit分析器98304状态/1536帧对照；`legacy_final`为M3玩家/UI/229bit CDC；`song_final`为最终分析器完整两局及Live SW3；`s3_final`为缩减后旧频谱/scene；`s4_final`为缩减后真实SPI媒体；`visual_final`为最终固定匹配renderer及192刻度像素/15帧等价。`visual`保存同样RGB的PNG和宽屏软件预览。初版`unit/song/s3/s4`及`prototype01`按尝试保留，不能替代最终routed hash核对。

人工：09_M4 / PROGRAM_SRAM / 5MHz，原TF，KEY2→SELECT→KEY2→PLAY；看强弱音与四区变化，SW2冻结/恢复，SW3切换不停音乐，判定优先/底键不遮挡，RESULT及第二局正常。不切720P、不写Flash。
