# 2026-10-03 M2正式歌曲、SW3与反馈验证

完整设计/回归/STA/位流/人工核收见 [M2报告](../../../docs/M2_完整歌曲节奏闭环交付报告_2026-10-03.md)，原始证据见 [归档入口](m2-20261003-evidence/README.md)。M2内部验证通过，M2显示器照片/试听和SRAM下载待人工。

新测试：`tb_m2v_m2_player.sv`、`tb_m2v_m2_song.sv`、`tb_m2v_m2_ui.sv`；扩展原snapshot stress为229 bit。正式路径测试使用真实Demo PCM与独立chart.mem，不以人为方波/BPM栅格代替。

在仓库根运行，RunRoot必须选择新的纯英文路径：

```powershell
projects/rhythm_game_m2_virtual/scripts/run_m2_validation.ps1 -RunRoot E:/FPGA_Sim/m2_new
projects/rhythm_game_m2_virtual/scripts/run_s3_validation.ps1 -FormalBackground -RunRoot E:/FPGA_Sim/m2_s3_new
projects/rhythm_game_m2_virtual/scripts/run_s4_validation.ps1 -M2Song -Cases m1_media,lifecycle,pcm_cdc -RunRoot E:/FPGA_Sim/m2_s4_new
projects/rhythm_game_m2_virtual/scripts/run_renderer_a2.ps1 -RunRoot E:/FPGA_Sim/m2_a2_new
projects/rhythm_game_m2_virtual/scripts/run_m1_audio.ps1 -RunRoot E:/FPGA_Sim/m2_fifo_new
projects/rhythm_game_m2_virtual/scripts/run_board_smoke.ps1 -RunRoot E:/FPGA_Sim/m2_routed_new
```

`m1_media`是沿用的夹具名称；`-M2Song`实际启用FORMAL_SONG=1/FULLSCREEN=1和M2背景。板级routed脚本不自动生成/下载bit，必须先核routed setup/hold非负再生成。
