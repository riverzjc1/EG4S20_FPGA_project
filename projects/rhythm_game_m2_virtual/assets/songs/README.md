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

`song02_v10/song.json`：完整90秒/4320000样本，独立audio/master、原始120-note存档与60-note双键派生谱面、独立PLAY背景入口、23-bit ROM、lane_mask=9、KEY1/KEY4、600ms提示。每轨30颗，实际最短同轨1030ms。背景当前为独立Song02阳光主题，独立LBA24576；音频LBA32768。TITLE复用四帧2FPS公共动画。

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


## HDV1 Hybrid Visual 扩展（2026-10-04）

当前完整报告：[M5混合动态视觉](../../../../docs/M5_混合动态视觉补丁_2026-10-04.md)。Song01的`hybrid_visual`配置静态正式底图、局部帧路径/FPS/帧数/rect/loop/LBA、samples_per_frame、judge_position和visual_safe_zones；Song02的local_animation=null正常走静态fallback。JSON是编辑入口，硬件读取编译header，不运行JSON/FAT解析。

本轮正式PLAY背景FPS=0，local=30 FPS，64×32 RGB565源帧显示128×64；TITLE/LISTEN原2 FPS保留。底部判定布局采用全工程编译配置`HDV_JUDGE_BOTTOM=1`，通过system→scene→compositor传递；可设0恢复顶部布局，须同步重审safe zones并重新编译。当前`HDV_FRAMES`、`HDV_SAMPLES_PER_FRAME`、`HDV_LBA`均来自打包器生成header。Board仅Song01启用local，Song02保留独立底图。

硬件profile固定rect480,224,128,64；FPGA支持1..60帧/15、24、30 FPS编译配置。local模块LOOP=0有单元回归，当前发布board循环固定为true；若改非循环，需将system实例的local LOOP参数显式绑定并重跑实现，不能只改JSON冒称已生效。无昂贵alpha，RGB565的0000透明。必须提供稳定相机/构图的RGBA sprite，或与当前背景配准的预合成patch，避免移动主体切边。

### 资源制作

使用新的输出目录，不覆盖已认可资源。保持每帧动画位置、色彩与照明稳定；高细节区域避开manifest所列HUD/频谱/四键安全区。局部源帧64×32，显示2倍；暂不支持随意改rect、宽高、多个sprite或tile流。背景本身可用ChatGPT Image正式静态图，局部候选可来自Seedance/普通视频、RGBA序列或PC程序制作。

```powershell
# 复现Song01连续透视光轨：不调用生成模型，不修改正式背景。
python projects/rhythm_game_m2_virtual/scripts/prepare_hybrid_visuals.py --package projects/rhythm_game_m2_virtual/assets/songs/demo_song_01/song.json --out E:/FPGA_Sim/hdv_candidate_new
# PNG/BMP/JPEG/WebP序列，RGBA透明优先。预裁切64×32无需--crop。
python projects/rhythm_game_m2_virtual/scripts/prepare_hybrid_visuals.py --source E:/FPGA_Media/sprites --fps 30 --out E:/FPGA_Sim/hdv_sprites_new
# 640×480视频：PC抽帧，固定右侧patch裁切；背景必须与素材配准。
python projects/rhythm_game_m2_virtual/scripts/prepare_hybrid_visuals.py --source E:/FPGA_Media/song01.mp4 --ffmpeg E:/Tools/ffmpeg.exe --crop 480 224 128 64 --fps 30 --frames 60 --full-fps 2 --out E:/FPGA_Sim/hdv_video_new
# 高质量静态背景的局部patch封装测试。
python projects/rhythm_game_m2_virtual/scripts/prepare_hybrid_visuals.py --source E:/FPGA_Media/background.png --crop 480 224 128 64 --out E:/FPGA_Sim/hdv_static_patch_new
```

视频无需在FPGA上解析MP4/H.264。FFmpeg在PC端解码、抽取local高FPS与可选低FPS全屏层；后者输出BMP24，仍由原M5序列路径播放，当前PLAY未启用。输出包括local_animation.bin、local_*.png、manifest.json、tf-manifest.json、m2v_hybrid_package.vh；视频另有background_sequence.bin及frame BMP。当前profile最大60帧，视频默认只取最初2秒，长片需分段设计而非直接大量堆帧；工具不自动做主体跟踪、抠像或镜头配准。

`tf-manifest.json`给出文件/LBA/长度/SHA。Local当前81920..82459；可选低FPS背景默认82944起，与现有V03所有区间不重叠。最终素材审查后更新song.json、复制生成header至src/board，再跑local/真实SPI/compositor/routed。资源修改本身也必须通过头/校验/显示检查，不自动覆盖当前TF或Flash。

未来不同主题换素材时先使用preview/contact sheet验证：中央主体与频谱不可被遮挡，底部P/G/M区域和按键清楚，不出现暗色矩形/亮度突变/边缘黑框。safe zones几何检查只是第一层，仍需看实际完整输出。
