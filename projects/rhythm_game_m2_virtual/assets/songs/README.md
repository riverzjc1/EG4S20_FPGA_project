# 编译期 Song Package（M5）

每首歌一个目录，`song.json` 是歌曲参数与资源路径的唯一编辑入口。当前板级支持 `demo_song_01` 与 `song02_v10` 两个真实歌曲包；SELECT沿用原两个槽位。系统公共资源不再代表每首歌最终背景。

Song 01 目录：

- `song.json`：ID/曲名、48 kHz/1920000 样本、84-note chart 路径、600 ms approach、主题/核心/频谱颜色和分析增益、动画范围/FPS/loop、TF 地址、可选 TITLE/SELECT/RESULT 与未来 metadata 槽位。
- `visual/play_background.bmp`：歌曲独立 PLAY 背景，沿用 M4.1 已核收的全屏补偿版本。
- `generated/thumbnail.png`：160×120 缩略图，预留选择页使用，本轮不改菜单。
- `generated/frames/`：四张 BMP24，TITLE 2 FPS 循环。源图与 audio master 路径仍引用已归档原件，不复制第二套音频权威。
- `generated/m2v_song_package.vh`：板级参数；`generated/m2v_chart_rom.v`：由 chart.csv 生成的四轨 ROM。Song 01 的生成逻辑与当前 84-note ROM完全相同。
- `generated/manifest.json` / `animation_lba16384.bin`：输入/帧 SHA、扇区布局、动画增量镜像。

## Song 02 双键试玩

`song02_v10/song.json`：完整90秒/4320000样本，独立audio/master、原始120-note存档与60-note双键派生谱面、独立PLAY背景入口、23-bit ROM、lane_mask=9、KEY1/KEY4、600ms提示。每轨30颗，实际最短同轨1030ms。背景当前复制已核收Song01美术，独立LBA24576；音频LBA32768。TITLE复用四帧2FPS公共动画。

Song02转换命令加 `--header-prefix M5_SONG2 --rom-module m2v_song02_chart_rom`；复制header到`src/board/m2v_song02_package.vh`、ROM到`src/hdl/m2v_song02_chart_rom.v`。SELECT的KEY4切曲、KEY2开始。玩法模块复用，同一判定核心和Live Auto。当前两首共用编译期视觉颜色/增益/600ms；metadata保留独立字段，尚未实现运行时palette/approach切换。

## 后续歌曲接入

创建独立目录及 `song.json`，填入真实 audio/master/chart/cover/play_background。设置主题、视觉增益、approach 与动画。运行：

```powershell
python projects/rhythm_game_m2_virtual/scripts/prepare_song_package.py --package <song.json> --output <新的输出目录>
```

审查输出后，将生成 header 复制到 `src/board/m2v_song_package.vh`，chart ROM复制到 `src/hdl/m2v_chart_rom.v`，按 manifest 写对应 TF 扇区，再回归/实现。板级从 header 向现有模块传参数，不复制玩法 RTL。

当前限制：板级编译进两首、SELECT运行时选曲，四轨每轨最多31音符；转换器支持21/23-bit样本地址，当前生产使用23-bit，总样本数小于2^23；不提供动态曲库/FAT/UART metadata解析。系统/scene 的参数默认值用于旧测试，正式板级由生成 header 覆盖。未来动态载入可沿 schema_version、song_id、asset offsets/length/hash 增加版本化读取器，无需在此轮先实现。

音乐与主时基仍为 48 kHz；不是可任意改变采样率的播放器。歌曲包的 sample_rate 必须为48000。不同歌曲的核心/频谱颜色、增益和 approach 已可编译配置；theme_color用于美术/metadata，未新建全局换肤引擎。

生成目录还包括background_lba4096.bin与audio_lba8192.bin独立扇区载荷，manifest给出offset/bytes/hash。转换器从原WAV master产生48kHz/16bit mono并核对现有PCM，源文件保持原样。M5初版只追加动画区；Song02补丁追加独立背景与音频区，保留旧区。PLAY样本deadline为已验证基础接口，尚未生产接入流式背景；后续需要音频优先扇区仲裁与目标帧选择，不可把TITLE顺序播放宣称为已完成歌曲锁相动画。
