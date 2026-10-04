# M5.3 稳定选曲与场景响应

当前板级DEFER_SONG_BACKGROUND=1：SELECT的KEY4只切选曲状态，不读BMP，维持最后已进入曲目的背景（首次Song01）。仅进入PLAY/LISTEN后锁存目标背景；实际消隐提交完成且跨域确认曲号匹配后，才允许歌曲PCM pop和local层。菜单PCM不依赖选曲曲号，不因换曲停止。后台先预取PCM是允许的，但歌曲sample_position不能提前推进。同一背景重复进入复用现有显示bank。

SCENE_VISUAL=1开启两个固定profile：Song01 indexed_quartz_brightness，六枚镜像切面水晶，共用一份24×80、4-bit索引/15色纹理，真实四频带控制亮度。Song02 upturned_pointed_spectral_slats，两条外尾上翘的弯线，每侧九根尖头长条，三面倒角，高度随真实四频带变化，每次重建完整尖端，禁止裁切半根羽毛。轮廓透明处不绘制，无色键抠掉水晶内部黑色、无矩形底板、无运行时alpha、无新增TF数据/DSP。CORE64球体30FPS保留；新层在中央[256,160,128,128]之外且y<350，TITLE/SELECT关闭，INTRO保留原启动细环。SCENE_VISUAL=0保留原M5.1细环兼容回归。Pause冻结PCM快照；不另建动画时钟。

水晶制作入口scripts/build_m53_crystal_rom.py：原生imagegen透明切面素材→alpha阈值裁边→24×80→15色量化→4-bit索引0透明→Verilog行ROM/调色板。alpha只在PC预处理使用，FPGA只判断索引0。当前ROM已嵌入m2v_music_visual.v；重做素材时替换生成函数，重新预览/STA。正式来源assets/ui/m53_crystal_sprite_v01，半根羽毛候选和矩形灯光候选未采用。generated_m53中manifest/header/chart/thumbnail是本轮转换记录，generated_m52保持18号历史不覆盖。

song.json中的visual.scene_profile记录编译期当前主题身份；它不是任意运行时shader。只有两个已有槽位，不为未添加歌曲预建新配置系统。TF沿用18号七区，19号不要求重写卡。以下M5.2资源格式继续有效。


本轮generated_m53 chart是正式事件导出记录；Song02生产ROM保留FORMAL_CHART历史分支，禁止直接用此导出覆盖。header逐字节相同，正式事件/计数核对一致。

# M5.2 当前 CORE64 profile

Song01/Song02仍共享既有PCM/判定核心，各自song.json保留audio/chart权威与theme/approach；本轮仅更新背景、hybrid_visual和对应编译header。Song01仍84颗/600ms，Song02正式226颗/400ms，历史60/120保留。完整格式仍为现有schema1，不引入第二套运行时metadata播放器。

正式画面：background_static固定640×480 BMP24，background_sequence=null、background_fps=0；local_animation为HDV1 RGB565 little-endian，profile=core64，source64×64，rect[256,160,128,128]，fps30，samples_per_frame1600，frames120，loop=true。Song01局部LBA94208、背景110592；Song02局部98304、背景112640。每帧17扇区（512头＋8192载荷），新动画首帧的header必须标明64×64和F81F色键profile。

核心safe zone允许**球体自身**在固定局部框内动画，实时频谱在上层；顶部Combo/状态和底部P/G/M/夹逼区域禁止视频运动。资源无动画时用正式静态美术＋FPGA实时视觉，不回到2FPS。背景准备完成后才开放下首local，帧尾/校验失败保留上一完整bank；Pause/Resume/Replay沿PCM成功pop，SW3不驱动时间。

CORE_PROFILE=1启用64×64/F81F；默认0保留既有64×32/0000兼容测试。真正黑色0000在CORE64内不透明；PC不透明F81F重映射F81E，输入透明量化F81F，羽化预合成，不做运行时alpha。不要把老HDV1的key flag或9扇区布局当作新17扇区。

公共资源仍在已有m2v_hybrid_package.vh：INTRO局部102400、PCM116736、192000样本/4秒/non-loop；待机106496、756000样本/15.75秒。MENU/SFX功能复用同一PCM FIFO和输出混音；正式歌曲sample_position只由实际歌曲成功pop推进。菜单FIFO reprime可能短静音，不是无缝播放器。

转换入口scripts/build_m52_living_core.py；静态背景/音频/谱面继续由prepare_song_package.py输出generated_m52，audio/chart原件不重复制作。公共profile由前者写回现有header，不另建运行时权威。生产记录、actual compositor预览、已写TF manifest和routed验收见[M5.2报告](../../../../docs/M5.2_活体晶核与待机音效返工_2026-10-04.md)。下方为历史格式与说明。

---

> 当前以2026-10-04 M5.1扩展为准：[正式视觉与谱面交付](../../../../docs/M5.1_正式动态视觉与Song02正式谱面_2026-10-04.md)。旧31/lane、TITLE2FPS与60-note说明保留为历史。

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


## M5.1 当前编译包规范

`animation.runtime_enabled=false`关闭全屏序列；`prepare_song_package.py`不再默认制造/输出4张亮度轮换图，manifest的fps=0/payload=null。历史源帧/TF扇区不删除。`watch`的historical_frames/historical_frame_count保留出处，正式frame_count=0。TITLE用稳定Song01背景；LISTEN沿各自play_background，隐藏游戏HUD。

`hybrid_visual`沿用HDV1。编译profile共两个：song源64×32/显示[480,224,128,64]，intro源64×32/显示[256,200,128,64]。前者15/24/30FPS、最多60帧，后者本轮固定60帧30FPS/不循环；每帧1头＋8载荷扇区，零键只为透明，不透明RGB565黑自动写0001。游戏safe zones照旧；intro不进入PLAY，只有独立开机状态可用核心区域。无新任意矩形GUI、mask解码或运行时alpha。

Song02 Formal Chart资源为`chart/formal/`，226 notes、lane_mask15、approach_ms400。`formal_chart`记录8bit cursor、10bit counters/max/Combo、1颗/lane预读及历史60/120路径；同lane最短725ms大于400ms approach＋300ms最迟判定，重叠0。Song01保持原84 notes/600ms。当前每lane255、总1020上限，不能编入256/lane。JSON在PC校验/生成，FPGA不解析JSON/FAT。

正式ROM仍以build_song02_formal.py生成的带FORMAL_CHART选择模块为权威，默认0保留历史60回归，板级为1。通用prepare_song_package.py会输出所选chart的独立ROM候选，**不要覆盖该兼容ROM后丢掉历史分支**；生成目录`generated_m51/`保存正式header/manifest/thumbnail。板级参数已经启用SONG2_FORMAL1、COUNT_BITS10、M51_VISUAL1、INTRO_AUDIO1，无需重新建立底层。

新资源入口`assets/ui/m51_intro_v01/`保存source视频/WAV/workflow/seed/环境、hybrid、Intro PCM、预览与manifest。LBA86016..86555为Intro HDV1；90112..90486为96000样本PCM，不能与可选全屏资源冲突。当前物理卡已写这两个窗口，其他字节核回不变。

```powershell
# 已注册视频转局部：默认不抽全屏低FPS层；需要时显式--full-fps，但当前正式运行禁用。
python projects/rhythm_game_m2_virtual/scripts/prepare_hybrid_visuals.py --source E:/Media/song.mp4 --ffmpeg E:/Tools/ffmpeg.exe --crop 480 224 128 64 --fps 30 --out E:/FPGA_Sim/new_song_local
# 本轮固定Intro：只提取核心光流，PC羽化/预合成，末帧透明，声音保留音高对齐2秒。
python projects/rhythm_game_m2_virtual/scripts/build_m51_intro.py --video <source.mp4> --audio <raw.wav> --background <registered_640x480.bmp> --ffmpeg <ffmpeg.exe> --out E:/FPGA_Sim/new_intro
# 重新从真实Song02 PCM分析正式谱面，历史CSV不变。
python projects/rhythm_game_m2_virtual/scripts/build_song02_formal.py
```

视频输入当前Intro要求注册640×480、至少2秒；模板不能自动纠正AI移动建筑，失败应放弃该动态区域并使用静态＋实时层。未来Seedance/普通视频/图片序列均在PC完成解码/构图/裁切/颜色转换，保留metadata与原素材，禁止直接把MP4放TF。静态ChatGPT图可直接作为play_background，经现有adapt/审图流程，不要求生成轮换图。
