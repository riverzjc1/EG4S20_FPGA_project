# Song02 v10：FPGA 导入候选与音乐 AI 交接

用户已认可 v10 音乐方向并要求整理为 FPGA/后续 AI 可用资产。音乐完整90秒，生成目标174 BPM、G major、4/4；用户尚未验收谱面与板级播放。本轮不改生产 RTL、不下载、不写 TF/Flash、不提交 Git。

## 资产入口

- 本地音乐原件：`E:/AI_codex_workspace/AIGC/fpga-demo-song-02-v10/`。
- 可携带候选目录：`E:/AI_codex_workspace/AIGC/fpga-demo-song-02-v10/fpga-import/`。
- 压缩包：`E:/AI_codex_workspace/AIGC/fpga-demo-song-02-v10/song02-v10-fpga-ai-package.zip`。
- `song.json`：沿用现有 Song Package 字段，ID2、4320000样本、120notes、600ms approach；标记需23-bit适配，不能直接运行旧打包器后上板。
- `song02-v10-master.wav`、`song02-v10-preview.mp3`：完整立体声母版与试听。
- `song02-v10-48k-mono.wav`、`song02-v10-48k-mono-s16le.pcm`：48kHz/16-bit单声道，PCM无文件头。按现有打包器规则取左右声道平均并四舍五入；保持90秒、不改速、不加增益。
- `audio_lba32768.bin`：PCM尾部补齐512字节的候选扇区载荷；不是整张卡镜像，没有写卡。
- `chart.csv`：唯一谱面编辑源；`sample-index-chart.csv`为精简导入视图，`chart.mem`为派生七位十六进制数据，`m2v_chart_rom_23bit_candidate.v`为派生23-bit ROM。改CSV后应重新派生，不能分别手改。
- `chart-analysis.json`、`audio-onsets-chart.png`、`dense-passage-detail.png`、`manual-review-notes.csv`、`strong-confidence-notes.csv`：真实音频分析与审听索引。
- `integration-report.json`、`checksums.json`：转换/约束检查及SHA256。

## 本版谱面

从真实母版的四频段正向对数谱通量局部峰选择120个note，不按174BPM机械铺网格；每轨30个。音符时间使用从原母版开始的0-based48kHz PCM frame index，不是交错立体声样本编号。`time_ms = sample_index / 48`，lane0～3对应KEY1～4。

最短全局间隔170ms；最短同轨间隔1200ms，满足当前600ms提示、±300ms GOOD及每轨仅显示最近head的逻辑。即使前一note到+300ms后MISS，下一note仍能获得完整600ms提示。高密度段通过换轨处理；不含双押。

波形综合起音/能量指标最高的8秒窗口是55.5～63.5s，选19notes（2.375notes/s），适合重点检查高速段手感。这是音频测量窗口，不是已由AI听觉确认的“最昂扬段落”。全曲116个HIGH起音证据点、4个REVIEW点；HIGH仅表示多频段强瞬态，不保证乐器身份或音乐意义。4个REVIEW及窗口边界建议优先人工审听。FFT起音有约20～30ms估计偏移；尚未补偿HDMI音频输出/按键实测延迟。

## 当前 FPGA 兼容限制与最小修改路线

1. 当前`prepare_song_package.py`要求`audio_samples < 2**21`，`m2v_demo_audio.v`的played/sample_position与`m2v_song_game.v`的target为21-bit。90秒需要4320000样本，22-bit也不够，必须23-bit。不能屏蔽高位、截断或把90秒悄悄改成43秒。
2. 下一位工程AI应沿现有音频→system→scene→song_game→chart_rom链改样本时间相关端口/寄存器/常量为23-bit，包括cue差值、auto_floor、AUTO_JOIN_GUARD计算。带符号时间距离需24-bit；ROM sentinel改23'h7fffff。检查动画时基及board wrapper相关连线。不要全局替换所有[20:0]，SDRAM地址等不属于音乐时间域。
3. `game_time_ms`目前16-bit，90秒会越过65535ms；检查所有使用处，需要时扩为17-bit，避免HUD或时间相关逻辑回绕。每轨head仍5-bit，30notes/轨无需扩容；分数/计数无需为本曲另建系统。
4. 原音频LBA8192的90秒PCM会延伸到动画LBA16384。候选改用音频LBA32768，16875扇区，末LBA49642；背景LBA4096、旧TITLE4帧动画LBA16384～23587保留。检查实际卡资源布局后再写，不能把载荷写到旧8192地址。候选包PLAY背景复用Song01，不是新美术方案。
5. 在现有`prepare_song_package.py`中同步修改样本限制与ROM输出位宽，复用它完成板级header和媒体资源生成；候选ROM仅供检查，不直接覆盖生产文件。TITLE动画可复用已有资源。本轮未添加第二个生产打包器，`build_candidate.py`只输出离线音频/谱面候选与交接包。
6. 对修改后的90秒链路做关键回归：43.69s/65.535s/87.38s附近无回绕，音画谱面对齐，120notes消费完整，暂停/复位/Auto-Play与结束进入RESULT正确，TF载荷不重叠，再走现有综合/时序/板测流程。不要把本包的离线检查当作板级验收。

## 交给下一位 FPGA AI 的提示词

读取仓库AGENTS.md、当前交接和本文件。用户认可Song02-v10音乐方向，现有候选包在上述路径。以完整90秒为目标，先审查候选包hash/PCM/谱面，沿现有Song Package和HDMI PCM播放链最小修改支持23-bit样本时间，核查17-bit毫秒时间和新音频LBA32768，不另建架构。保持600ms提示及每轨最近head；以chart.csv为谱面编辑源。按现有流程完成仿真/时序，再根据用户授权处理下载写卡。不得复用旧Song02谱面，不得静默裁短音乐，不得自动提交或推送。

## 交给下一位音乐 AI 的提示词

沿用现有ACE-Step工作流和模型环境。用户认可Song02-v10：战士突袭交战、强烈快速鼓组、小号主奏、清晰快速到达的高潮和胜利宣告。先读原目录MUSIC_BRIEF、caption及music-report，播放用户指定位置再修改。生成配置XL Turbo/8steps/no-thinking/seed2026100413，完整caption、原CLI和响应在包内；当前SSH13701连接被拒绝，不能假定服务在线或自动下载模型。原始WAV在原目录保留，包内master与原始PCM一致；不是分轨或可编辑MIDI。若用户只改局部优先Repaint；修改后重新分析真实WAV与谱面，旧sample-index不能自动沿用。用户负责主要听审，不能用LM/波形指标代替。

## 内部音序边界

本包可用于HDMI PCM原曲播放与四键判定，不包含完整旋律MIDI、乐器分轨或FPGA内部合成音序。谱面120notes是判定事件，不能当作120个有音高的乐音。若后续走内部合成路线，需另做旋律音高/时长与鼓组编配转录，不能无依据从起音强度推音高。
