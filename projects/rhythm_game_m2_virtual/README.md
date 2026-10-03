# 当前板级入口：M4 中央音乐核心与环形频谱

Song02双键选曲补丁：Song01四键40秒/84颗保持；Song02完整90秒、60颗派生试玩谱面、KEY1/KEY4，原120颗存档。SELECT的KEY4换曲、KEY2开始；23-bit样本/17-bit实际时间，背景/PCM独立地址。TF前26MiB已备份，新增两区写入与全部未改区域核对通过。routed12646 LUT/4644 REG/20 BRAM/4 DSP，setup+0.226/hold+0.004ns、TNS0。12号SRAM候选已生成，实板完整90秒/双键核收待人工；下方为历史版本。 [交付报告](../../docs/M5_Song02双键选曲补丁_2026-10-04.md)。

当前M5入口：[歌曲视觉包与序列帧基础设施](../../docs/M5_歌曲视觉包与序列帧基础设施交付报告_2026-10-04.md) · [Song Package](assets/songs/README.md) · [回归与证据](tests/2026-10-04-m5-song-sequence.md)。TITLE四帧2FPS循环，PLAY歌曲专属静态背景＋现有音乐核心/频谱/夹逼；完整歌曲与按键逻辑不变。TF已追加动画区并全量回读，不要格式化显示0MB的原始扇区卡。候选父目录 `E:/FPGA_Sim/hx4s20c_board_download_20261004_m5_01/`，PROGRAM_SRAM/5MHz。routed12261 LUT/4617 REG/20 BRAM/4 DSP，setup+0.121/hold+0.003ns、TNS0；M5实板待核收，M4.1已确认通过。

当前入口：[M4.1顶部判定布局](../../docs/M4.1_顶部判定提示布局补丁_2026-10-04.md)。顶部P/G/M直接字图，BIG80ms→NORMAL100ms，COMBO/AUTO与底部反馈不变。routed12178 LUT/4524 REG/20 BRAM/4 DSP、setup+0.135/hold+0.003ns、TNS0。M4实板音乐视觉六项已通过；10_M4_1新布局待下载补核。TF无需改写，候选父目录`E:/FPGA_Sim/hx4s20c_board_download_20261004_m41_01/`，PROGRAM_SRAM/5MHz。下方M4原交付说明保留。

正式PLAY默认启用中央能量核心和16方向环，每段一枚暗刻度＋三枚响应刻度。PCM峰值驱动核心呼吸，750/1500/3000/6000Hz四个固定bin对称映射各四段；弱音收敛，强音外扩，Pause冻结。M3底部左右夹逼/蓄力、判定、COMBO/AUTO/RESULT保持原样。

640×480 / 原正式背景 / Demo Song01完整40秒 / 84音符 / Audio Master Timeline / 玩家与AUTO同一判定路径不变。TF无需改写。SW1复位；SW2上暂停下继续；SW3上AUTO下MANUAL；PLAY的KEY1～4为四键，KEY2负责菜单/重开，SELECT的KEY4切槽。

[M4交付报告](../../docs/M4_中央能量核心与环形频谱交付报告_2026-10-04.md) · [证据/重跑](tests/2026-10-04-m4-energy-ring.md)

最终routed12250 LUT/4538 REG/20 BRAM/4 DSP，setup+0.355ns/hold+0.003ns、TNS0，coverage99.90%。LUT比旧12K目标高250，占器件62.5%。新09_M4 SRAM候选保留08_M3，不写Flash。M4实际律动/暂停/第二局待实板核收；M3工程完成，正式真人手感待外接控制器到货。

板级编译参数 `MUSIC_VISUAL=1`、`CORE_COLOR`、`SPECTRUM_COLOR`、`BAND0/1/2/3_SHIFT=18/16/14/12`、`PEAK_SHIFT=11`、`VISUAL_ATTACK=2` 沿board→system→scene传入。修改后重新实现；`MUSIC_VISUAL=0`回退M3视觉。仅一套固定16段几何表，没有动态Song Package解析器。

以下是保留的M3历史入口：

# 当前板级入口：M3 左右夹逼节奏候选

主线 `src/board/m2v_board_smoke_top.v`，640×480，Demo Song 01完整40秒/84音符。PLAY每键只提示最近一颗：600ms/16档左右夹逼、键内双侧蓄力、中心到时白块，命中后P/G/M层次反馈；上方开放给正式背景。

SW1复位、SW2暂停/继续、SW3下MANUAL/上AUTO实时切换，125ms保护和玩家共用判定不变。KEY2负责菜单/重开，KEY4切SELECT槽，PLAY时KEY1～4对应四键。

[M3交付报告](../../docs/M3_左右夹逼节奏提示交付报告_2026-10-03.md) · [M3证据/重跑入口](tests/2026-10-03-m3-converge-charge.md) · [M2基线](../../docs/M2_完整歌曲节奏闭环交付报告_2026-10-03.md) · [资源规范](assets/ui/README.md) · [独立谱面](assets/chart/demo_song_01/README.md)

最终routed10609 LUT / 3999 REG / 20 BRAM / 0 DSP，setup+0.139ns / hold+0.003ns、TNS0。M3 SRAM候选保留M2，TF无需重写；未自动下载或写Flash。手动预读/比例/字体/实际同步仍待人工核收，不作实板DONE声明。

预读编译参数 `PREVIEW_MS=600` 沿board/system/scene/song_game透传，改值后重新实现候选；450/600/900ms自动回归通过。旧练习/下落renderer/测试音乐保留在 `FORMAL_SONG=0` 测试配置。旧M2正式像素golden对应历史commit，当前正式画面用M3 runner。
