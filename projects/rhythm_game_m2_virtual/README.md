# 当前板级入口：M2完整歌曲节奏候选

主线：`src/board/m2v_board_smoke_top.v`，640×480，Demo Song 01完整40秒、84音符、样本主时基、固定四键/1秒8档预读。SW1复位，SW2暂停/继续，SW3下MANUAL/上AUTO实时切换；KEY2负责菜单/重开，PLAY中KEY1～4对应四键。

[M2交付报告](../../docs/M2_完整歌曲节奏闭环交付报告_2026-10-03.md) · [M2证据/重跑入口](tests/2026-10-03-m2-complete-song.md) · [资源规范](assets/ui/README.md) · [独立谱面](assets/chart/demo_song_01/README.md)

内部routed：10290 LUT / 4006 REG / 20 BRAM / 0 DSP，setup +0.336ns、hold +0.003ns、TNS0。M2 SRAM候选已生成并保留M1，TF已备份、更新、全量读回；M2实际下载/比例/字体/试听核收仍待人工，不作实板DONE声明。

旧练习/长轨/测试音乐保留在 `FORMAL_SONG=0` 的默认测试配置，不能拿其8.4秒结束点作为正式M2行为。
