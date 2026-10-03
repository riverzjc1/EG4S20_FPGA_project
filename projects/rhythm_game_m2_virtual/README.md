# 当前板级入口：M3 左右夹逼节奏候选

主线 `src/board/m2v_board_smoke_top.v`，640×480，Demo Song 01完整40秒/84音符。PLAY每键只提示最近一颗：600ms/16档左右夹逼、键内双侧蓄力、中心到时白块，命中后P/G/M层次反馈；上方开放给正式背景。

SW1复位、SW2暂停/继续、SW3下MANUAL/上AUTO实时切换，125ms保护和玩家共用判定不变。KEY2负责菜单/重开，KEY4切SELECT槽，PLAY时KEY1～4对应四键。

[M3交付报告](../../docs/M3_左右夹逼节奏提示交付报告_2026-10-03.md) · [M3证据/重跑入口](tests/2026-10-03-m3-converge-charge.md) · [M2基线](../../docs/M2_完整歌曲节奏闭环交付报告_2026-10-03.md) · [资源规范](assets/ui/README.md) · [独立谱面](assets/chart/demo_song_01/README.md)

最终routed10609 LUT / 3999 REG / 20 BRAM / 0 DSP，setup+0.139ns / hold+0.003ns、TNS0。M3 SRAM候选保留M2，TF无需重写；未自动下载或写Flash。手动预读/比例/字体/实际同步仍待人工核收，不作实板DONE声明。

预读编译参数 `PREVIEW_MS=600` 沿board/system/scene/song_game透传，改值后重新实现候选；450/600/900ms自动回归通过。旧练习/下落renderer/测试音乐保留在 `FORMAL_SONG=0` 测试配置。旧M2正式像素golden对应历史commit，当前正式画面用M3 runner。
