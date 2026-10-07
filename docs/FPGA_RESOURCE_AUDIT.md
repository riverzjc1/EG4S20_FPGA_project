# FPGA_RESOURCE_AUDIT

2026-10-05。冻结基线：`6556b27dce7b39e7519bce145dd33d7156be934c`（22号，负责人确认实板通过）。本报告随每组优化更新；未测量的收益只作为估计。

## 1. 当前资源与证据

| 报告 | LUT | FF | BRAM9K | DSP |
|---|---:|---:|---:|---:|
| 基线综合 s4_gate.area | 15211 | 7844 | 64 | 5 |
| 基线 routed s4_phy.area | 16015 (81.71%) | 8150 | 64/64 | 5 |

setup WNS +0.211 ns，hold WNS +0.024 ns，两项 TNS 0。权威目录：`E:/FPGA_Sim/display_sta_05/td_project`。没有虚构 routed hierarchy：TD 的模块细分来自综合报告，布线插入成本另列。层级 LUT=lut+ripple；独占扣除直接子树，避免重复计数。

## 2. Top 20 LUT consumers（综合独占排序）

| 实例／模块 | 独占 LUT | 含子树 LUT | FF（含子树） | BRAM（含子树） | DSP（含子树） | 占综合总 LUT |
|---|---:|---:|---:|---:|---:|---:|
| song_game$engine / m2v_song_game | 4067 | 4071 | 354 | 0 | 0 | 26.74% |
| baked_display$renderer / m2v_asset_compositor | 2246 | 2784 | 1012 | 17 | 0 | 14.77% |
| custom_chart$store / m2v_custom_chart | 1341 | 1341 | 860 | 6 | 1 | 8.82% |
| reader / m2v_chart_tf | 854 | 930 | 556 | 1 | 0 | 5.61% |
| bands / pcm_spectrum_4band | 794 | 794 | 405 | 0 | 4 | 5.22% |
| music / m2v_music_assets | 538 | 538 | 105 | 6 | 0 | 3.54% |
| u_snapshot / m2v_ui_snapshot | 483 | 483 | 448 | 0 | 0 | 3.18% |
| hybrid_visual$local_layer / m2v_local_animation | 391 | 391 | 249 | 16 | 0 | 2.57% |
| framebuffer / m2v_sdram_framebuffer | 349 | 508 | 407 | 4 | 0 | 2.29% |
| decoder / bmp_read | 281 | 281 | 269 | 0 | 0 | 1.85% |
| u_hdmi_island_data_assemble / hdmi_island_data_assemble | 277 | 277 | 418 | 0 | 0 | 1.82% |
| formal_media$audio / m2v_demo_audio | 258 | 258 | 305 | 2 | 0 | 1.70% |
| scene / m2v_game_scene | 245 | 10219 | 3288 | 27 | 5 | 1.61% |
| u_hdmi_video_source / hdmi_video_source | 224 | 224 | 38 | 0 | 0 | 1.47% |
| core / m2v_system_top | 199 | 14894 | 7660 | 64 | 5 | 1.31% |
| u_lifecycle / rhythm_m2_ui_controller | 170 | 170 | 8 | 0 | 0 | 1.12% |
| u0_hdmi_tmds_encode / hdmi_tmds_encode | 162 | 162 | 160 | 0 | 0 | 1.07% |
| u1_hdmi_tmds_encode / hdmi_tmds_encode | 159 | 159 | 108 | 0 | 0 | 1.05% |
| u_hdmi_island_data_gen / hdmi_island_data_gen | 159 | 298 | 376 | 11 | 0 | 1.05% |
| u2_hdmi_tmds_encode / hdmi_tmds_encode | 157 | 157 | 108 | 0 | 0 | 1.03% |

## 3. Top 20 LUT growth compared with baseline

起点就是冻结22号，因此初始增长全部为0，不拿19号当新补丁基线。每组综合完成后用同一 hierarchy 口径更新；路由总量独立记录。

| 模块实例 | 基线独占 LUT | 当前独占 LUT | 增长 |
|---|---:|---:|---:|
| song_game$engine | 4067 | 4067 | 0 |
| baked_display$renderer | 2246 | 2246 | 0 |
| custom_chart$store | 1341 | 1341 | 0 |
| reader | 854 | 854 | 0 |
| bands | 794 | 794 | 0 |
| music | 538 | 538 | 0 |
| u_snapshot | 483 | 483 | 0 |
| hybrid_visual$local_layer | 391 | 391 | 0 |
| framebuffer | 349 | 349 | 0 |
| decoder | 281 | 281 | 0 |
| u_hdmi_island_data_assemble | 277 | 277 | 0 |
| formal_media$audio | 258 | 258 | 0 |
| scene | 245 | 245 | 0 |
| u_hdmi_video_source | 224 | 224 | 0 |
| core | 199 | 199 | 0 |
| u_lifecycle | 170 | 170 | 0 |
| u0_hdmi_tmds_encode | 162 | 162 | 0 |
| u1_hdmi_tmds_encode | 159 | 159 | 0 |
| u_hdmi_island_data_gen | 159 | 159 | 0 |
| u2_hdmi_tmds_encode | 157 | 157 | 0 |

## 4. 全工程 RTL 审查

范围：生产构建87项输入中的全部可读RTL、官方SD/SPI与FIFO、板级按键/时钟、上位机资源生成器；官方加密SDRAM/HDMI核只审查接口、实例参数和报告，不声称检查加密内部代码。历史Piano支线与旧显示oracle只用于复用/等价参照，不混入生产资源。

| 检查项 | 发现／处理 |
|---|---|
| 大型静态case/字形/标题 | 生产走PC生成asset compositor；旧compositor保留作测试oracle，已compile-time裁剪。禁止重新引入逐曲字符串RTL。 |
| 逐曲重复路径 | 20曲一套library/parser/game/display；01/02静态ROM为冻结内置谱。未来曲包元数据统一描述模式。 |
| 重复比较器 | game四lane各16级cue比较；阈值来源是两种固定preview长度，却在mux之后运行时乘法，可先常量折叠。 |
| 位宽 | sample23/count11/index5符合范围；TF读取32bit LBA和sequence有实际协议用途。ms_divider32bit按参数常量计数综合会裁；后续仍看实际映射。debug未连输出已剪。 |
| 乘除模 | 首先处理cue的preview_samples*n/16；音频M4 DSP4及上传路径DSP1暂不动；PC像素排版计算不算FPGA成本。 |
| 动态几何 | music/M3由PC列/行/材质表寻址；实时只选频段/亮度/预读位置。 |
| 大mux | 统一UI行最多12条命令；只译码获胜指令。CUSTOM四lane共享单读端缓存。capability不复制20套播放器。 |
| ROM映射 | 资产17BRAM、CUSTOM6BRAM、local16BRAM、SFX4BRAM等已对照报告；无数百note REG展开。y-band/row-list小ROM可研究打包释放BRAM。 |
| BRAM | 64/64已满，新事件缓存前必须释放至少1块；不能假设还有空间。优先ROM打包，暂不搬动local双buffer。 |
| DSP | M4为真正实时PCM分析，已4DSP；不为凑利用率改音频。固定阈值应直接常量化。 |
| FSM | library扫描、TFCRC双bank、SD仲裁已有失败/timeout/drain路径，先保持；BG事件复用现有BMP双buffer装载器。 |
| 高扇出 | song/custom选择在game寄存；snapshot/SD地址保持握手；新增状态沿现有CDC路径。 |
| 跨模块组合 | 现有最差game路径+.211ns；保持builtin ROM输出缓存，事件时间比较后寄存，不从SD直达像素。 |
| 废弃逻辑 | 旧显示分支作为参数化测试oracle保留，生产已裁；旧钢琴matrix与新HC165不能混用；不删除被回归引用代码。 |

## 5. 优先级与预估（不是实测）

| 类别／候选 | 当前代价 | 预计节省 | 难度 | 功能风险 | 时序风险 | 验证 |
|---|---|---|---|---|---|---|
| A1 cue阈值常量折叠 | song_game独占4067 LUT，含ROM/判定/预读 | 300～1500 LUT，待测 | 低 | 低，数学等价 | 低 | 冻结差分＋16局game＋独立synth/routed |
| A2 小只读资产合并寻址 | renderer11块独占BRAM | 1～2 BRAM，LUT可能小增 | 中 | 中，像素延迟 | 低 | 249帧冻结RGB差分 |
| B1 内置谱同步ROM共享 | 已折入game，不能独立给准确LUT | 待测，需BRAM | 中 | 中，读缓存tag | 中 | 所有判定边界及Auto/第二局 |
| B2 计分BCD跨帧串行转换 | renderer2246 LUT中一部分 | 待独立综合归因 | 中 | 中，快照一致性 | 低 | Result1024和像素差分 |
| C1 local动画搬SDRAM | 16BRAM/391LUT | BRAM可大幅降低，带宽增加 | 高 | 高，冻结画面和SPI竞争 | 高 | 实时媒体＋实板，不作为第一步 |
| C2 改官方HDMI FIFO深度 | audio11BRAM/video3BRAM | 未证明安全，不执行 | 高 | 高，音频/时钟域 | 高 | 官方核加密且满速整机验证成本高 |

## 6. 每组 Before / After（2026-10-05 实测）

每个目录保留构建时源码、输入SHA、gate/physical面积及routed报告。未把不同阶段的LUT混为一项。A1/A4已撤回，当前保留A2+A3+A5；A5已通过修复后的routed STA；新功能尚待完整回归和实板，不能作正式版本。

| 组 | gate LUT（前→后） | routed LUT | FF | BRAM | setup / hold ns | TNS | 结论 |
|---|---:|---:|---:|---:|---|---|---|
| 冻结22 | — / 15211 | 16015 | 8150 | 64 | +0.211 / +0.024 | 0 | 正式基线 |
| A1 阈值常量化 | 15211→15223 | 15905 | 8111 | 64 | +0.688 / +0.022 | 0 | 无综合收益，撤回 |
| A2 UI目录打包 | 15211→15199 | 15927 | 8147 | 63 | +0.141 / +0.024 | 0 | 保留，释放1 BRAM |
| A3 无损SFX差分ROM | 15199→15278 | 16044 | 8180 | 61 | +1.230 / +0.021 | 0 | 保留，代价79 gate LUT换2 BRAM；PCM逐样本完全一致 |
| A4 串行BCD | 15278→15339 | 见sta04原报告 | 见原报告 | 61 | +0.441 / +0.024 | 0 | 收益不足，撤回 |
| A5 内置谱同步ROM | 15278→15038 | 15649（79.84%） | 8130 | 62 | +0.327 / +0.024 | 0 | 功能、资源映射、routed STA通过，保留 |

A5的84+226点按sample/16无损存512×18 ROM（所有原时间戳都整除16），四lane共享读取/tag cache。整个gate净降240，不能把game局部减少的全部数值当整机收益：其他模块受TD全局打包影响而增减。TD的自动`final_timing.rpt`是在独立`fix_hold`之前生成，不能当最终报告。权威为脚本修复后生成的`s4_pr.timing`及`s4_phy.ts`，并与输出数据库匹配；A5的最终hold +0.024 ns、TNS0。未删除路径或放宽时序。

证据：`E:/FPGA_Sim/event_audit_sta_01`至`_05`。A3精确音频核对18190项，真实菜单/intro/音效测试2136256PCM样本；A2/A4各249帧76492800像素一致。A5的TF15局、library16局、game16局（含84/226/1024、Manual/Auto/边界/Pause/Result/Replay）通过。

## 7. 当前资源地图与 Top20 增长（A5资源实验）

以下仍是**gate阶段**，对照冻结22的gate；不借用新功能尚未完成的STA。FF/BRAM/DSP为模块含子层级值，LUT独占值用于排名避免重复相加。完整路径和全部层级在 `E:/FPGA_Sim/event_audit_sta_05/lut-analysis.json`。

| 模块/实例 | 独占LUT | 含子层LUT | FF | BRAM | DSP | 占器件LUT |
|---|---:|---:|---:|---:|---:|---:|
| m2v_song_game / song_game$engine | 3429 | 3457 | 368 | 1 | 0 | 17.49% |
| m2v_asset_compositor / baked_display$renderer | 2469 | 3003 | 1024 | 16 | 0 | 12.60% |
| m2v_custom_chart / custom_chart$store | 1488 | 1488 | 860 | 6 | 1 | 7.59% |
| m2v_chart_tf / reader | 850 | 926 | 556 | 1 | 0 | 4.34% |
| pcm_spectrum_4band / bands | 794 | 794 | 405 | 0 | 4 | 4.05% |
| m2v_music_assets / music | 534 | 534 | 105 | 6 | 0 | 2.72% |
| m2v_ui_snapshot / u_snapshot | 485 | 485 | 448 | 0 | 0 | 2.47% |
| m2v_local_animation / hybrid_visual$local_layer | 394 | 394 | 249 | 16 | 0 | 2.01% |
| m2v_sdram_framebuffer / framebuffer | 345 | 504 | 407 | 4 | 0 | 1.76% |
| hdmi_island_data_assemble / u_hdmi_island_data_assemble | 277 | 277 | 418 | 0 | 0 | 1.41% |
| bmp_read / decoder | 274 | 274 | 269 | 0 | 0 | 1.40% |
| m2v_demo_audio / formal_media$audio | 255 | 255 | 305 | 2 | 0 | 1.30% |
| m2v_game_scene / scene | 244 | 10017 | 3341 | 25 | 5 | 1.24% |
| hdmi_video_source / u_hdmi_video_source | 228 | 228 | 38 | 0 | 0 | 1.16% |
| m2v_system_top / core | 199 | 14727 | 7713 | 62 | 5 | 1.02% |
| rhythm_m2_ui_controller / u_lifecycle | 181 | 181 | 8 | 0 | 0 | 0.92% |
| hdmi_island_data_gen / u_hdmi_island_data_gen | 172 | 312 | 376 | 11 | 0 | 0.88% |
| hdmi_tmds_encode / u0_hdmi_tmds_encode | 161 | 161 | 160 | 0 | 0 | 0.82% |
| hdmi_tmds_encode / u2_hdmi_tmds_encode | 160 | 160 | 108 | 0 | 0 | 0.82% |
| hdmi_tmds_encode / u1_hdmi_tmds_encode | 156 | 156 | 108 | 0 | 0 | 0.80% |

| 实例完整路径 | Before | After | ΔLUT |
|---|---:|---:|---:|
| top/core/scene/baked_display$renderer | 2246 | 2469 | +223 |
| top/core/scene/custom_chart$store | 1341 | 1488 | +147 |
| top/core/scene/formal_audio$feedback_mix$effect_rom | 0 | 36 | +36 |
| top/core/scene/song_game$engine/shared_builtin_rom$rom | 0 | 28 | +28 |
| top/core/hybrid_sectors$arbiter | 111 | 125 | +14 |
| top/core/hdmi/tx/u_hdmi_tx_controller_wrapper/u_hdmi_island_data_gen | 159 | 172 | +13 |
| top/core/scene/u_lifecycle | 170 | 181 | +11 |
| top/core/sd/sd_card_cmd_m0 | 150 | 156 | +6 |
| top/core/song_library$loader | 114 | 119 | +5 |
| top/core/hdmi/tx/u_hdmi_tx_controller_wrapper/u_hdmi_video_source | 224 | 228 | +4 |
| top/core/animated_background$u_sequence | 20 | 23 | +3 |
| top/core/hdmi/tx/u_hdmi_tx_controller_wrapper/u2_hdmi_tmds_encode | 157 | 160 | +3 |
| top/core/hybrid_visual$local_layer | 391 | 394 | +3 |
| top/core/hdmi/tx/u_hdmi_tx_controller_wrapper/u_hdmi_island_data_gen/U_audio_sample_packet_2_channel | 88 | 90 | +2 |
| top/core/scene/u_snapshot | 483 | 485 | +2 |
| top/core/timing | 42 | 44 | +2 |
| top/core/sd/sd_card_sec_read_write_m0 | 96 | 97 | +1 |
| top/core/controller/u2_wrrd | 71 | 72 | +1 |
| top/core/sd/spi_master_m0 | 67 | 68 | +1 |
| top/core/framebuffer/u_write_fifo/rd_to_wr_cross_inst | 16 | 16 | +0 |

## 8. 演出功能与剩余预算

EVENT初次集成（visual_event_sta_01）：gate 15764 LUT / 8479 FF；routed 16392 LUT（83.63%）/8704 FF/63 BRAM/5 DSP；setup +0.254 ns、hold +0.024 ns、TNS0，RAM护栏确认事件缓存1BRAM。后续对无事件歌曲保持原audio-ready门控的小修订在sta02重跑；最终还必须通过真实SPI/BMP/SDRAM/HDMI媒体回归与实板。

现阶段只剩1块BRAM，Piano不能假设有大量片内谱面/帧缓存空间。优先复用SDRAM页资源和现有共享显示路径；Piano新判定/统计先独立估算，再决定是否需要B/C类重构。尚未执行local动画搬SDRAM或裁剪官方HDMI FIFO，避免为腾空间破坏冻结媒体行为。当前不承诺M6.5已具备足够资源。


## 9. 布线审计与撤回的A6实验

- `visual_event_sta_02`：只对无EVENT曲目恢复原audio-ready门控；gate15764，routed16372（83.53%），FF8704/BRAM63/DSP5；最终setup −0.025 ns、hold +0.024 ns，TNS −0.025。路径从custom选择寄存器经目标时间减法和命中计数到Max Combo，布线占约71%。不放宽约束。
- `visual_event_sta_03`：相同RTL、seed4；TD在post-route ECO报显示commands缓存reset物理pin非法与routing violation，未完成，不产生bit。该错误不是“资源足够所以忽略”的警告。
- 依照全工程地图重新检查显示缓存：12×48-bit行命令每行清零，数据本身并不需要复位，只需保证未加载条目不可见。A6候选用4-bit有效条目数屏蔽未加载数据，移除576位每行清零/全局reset连接；不改变命令内容、读取顺序或4拍像素延迟。这一组只修改资产合成器。
- 风险/验证：未初始化数据必须被有效计数严格遮蔽；需要冷启动、短行接长行、状态切换和全部冻结RGB差分。A6新增效果31帧/9523200像素、249帧/76492800像素冻结差分均通过。
- A6首测 `visual_event_sta_04` gate LUT **15764→16621（+857）**，FF8479→7907，BRAM63、DSP5。显示模块独占3138 LUT、含子树459 FF；动态写地址的无复位数组没有保留预期576个寄存器，产生了不适合12路并行读取的综合结构。该结果不能作为有效资源优化。
- A6首测最终在route ECO出现preview比较器物理pin和routing overlap错误，没有生成bit。
- A6b仍只改同一缓存：每个48-bit字使用独立寄存器和常量索引写使能。31帧新增效果、249帧冻结差分均通过；`visual_event_sta_05` gate16237 LUT、8483 FF、63 BRAM、5 DSP，寄存器恢复正常但仍比15764基准高473 LUT。最终routed16802 LUT（85.72%）/8744 FF，setup +0.148/hold +0.023 ns、TNS0。时序通过仍不能抵消面积增大：A6/A6b均撤回，显示源码恢复到sta02的SHA256 `5a64602e4fd6c11d4ba69789e921cdd97bbeabdde0fbecaf9ba843370fcaaa68`。

## 10. A7：四轨预读位置共享计算（已保留，最终结果见第11节）

只改song_game的视觉预读计算；Manual/Auto四轨同时判定、窗口、head、计分全部保留原逐拍路径。生产参数下四轨轮流使用一个预读距离/16阈值计算器，mux后先寄存目标/当前位置/有效位，再计算并更新对应lane。最迟5个game clock（100ns）更新，属于已有帧快照前的视觉流水延迟；不改变Audio Master Timeline或玩家判定。

- 当前game独占约3400 LUT，先前常量折叠A1无收益，因此这次直接消除四份重复计算，预计节省数百LUT，以实测为准。
- 风险：异步缓存refill与head更新可能暂时让视觉值陈旧；保持有效位并检查稳定后与旧表达式完全一致。旧参数路径保留用于差分，生产固定共享路径，不复制多套硬件。
- `visual_event_preview_A7`：249组双预读窗口阈值/高时间戳/无效缓存/复位对比，4984拍全部计分、head、judge、Auto/timer输出完全相同。
- `visual_event_game_A7`：16局46项，含Manual/LiveAuto/Pause/Result/Replay/226/1024/P/G/M/MAX/CDC/内置双曲通过。
- 完整PCM双曲/Listen回归 `visual_event_pcm_A7` 与独立综合/P&R `visual_event_sta_06` 后续均已通过，最终数据见第11节。
- A7初步综合：gate **15764→15014（−750）**，8550 FF、63 BRAM、5 DSP；song_game独占降到2116 LUT。这是整机综合实测，尚不能替代routed面积与STA；层级完整数据在该目录`lut-analysis.json`。


## 11. 最新保留候选：A2+A3+A5+A7＋Visual Event（2026-10-05）

A6/A6b已撤回；当前所有生产输入与`visual_event_sta_06/sources-sha256.csv`逐项SHA256一致，0项漂移。以下为本轮最新权威资源地图，前面的表用于记录实验历史。

| 阶段 | LUT | FF | BRAM9K | DSP | setup WNS | hold WNS | setup/hold TNS |
|---|---:|---:|---:|---:|---:|---:|---:|
| 综合 | 15014 | 8550 | 63 | 5 | — | — | — |
| routed | 15781 (80.52%) | 8805 | 63/64 | 5 | +0.411 ns | +0.030 ns | 0 / 0 |
| 冻结22 routed | 16015 (81.71%) | 8150 | 64/64 | 5 | +0.211 ns | +0.024 ns | 0 / 0 |

即使加入Visual Event，routed LUT净降234、释放1BRAM。最重要的节省来自共享视觉预读计算；没有删除模式、音乐、动画或判定功能。相对未优化演出版本sta02，gate下降750、routed下降591。FF增加用于流水和事件状态。

### 当前 Top20 LUT consumers

来自同一次综合的hierarchy；LUT独占用于排名，FF/BRAM/DSP包含子层，不能把父子值重复求和。

| 实例 / 模块 | 独占LUT | 含子层LUT | FF | BRAM | DSP | 占器件LUT |
|---|---:|---:|---:|---:|---:|---:|
| baked_display$renderer / m2v_asset_compositor | 2603 | 3138 | 1031 | 16 | 0 | 13.28% |
| song_game$engine / m2v_song_game | 2116 | 2118 | 439 | 1 | 0 | 10.80% |
| custom_chart$store / m2v_custom_chart | 1480 | 1480 | 860 | 6 | 1 | 7.55% |
| reader / m2v_chart_tf | 1403 | 1479 | 782 | 1 | 0 | 7.16% |
| bands / pcm_spectrum_4band | 794 | 794 | 405 | 0 | 4 | 4.05% |
| music / m2v_music_assets | 535 | 535 | 105 | 6 | 0 | 2.73% |
| u_snapshot / m2v_ui_snapshot | 476 | 476 | 474 | 0 | 0 | 2.43% |
| hybrid_visual$local_layer / m2v_local_animation | 393 | 393 | 249 | 16 | 0 | 2.01% |
| framebuffer / m2v_sdram_framebuffer | 344 | 503 | 407 | 4 | 0 | 1.76% |
| decoder / bmp_read | 316 | 316 | 290 | 0 | 0 | 1.61% |
| visual_events$player / m2v_visual_events | 302 | 302 | 135 | 1 | 0 | 1.54% |
| formal_visual$energy / m2v_music_energy | 280 | 1074 | 476 | 0 | 4 | 1.43% |
| u_hdmi_island_data_assemble / hdmi_island_data_assemble | 277 | 277 | 418 | 0 | 0 | 1.41% |
| core / m2v_system_top | 267 | 14705 | 8366 | 63 | 5 | 1.36% |
| formal_media$audio / m2v_demo_audio | 255 | 255 | 305 | 2 | 0 | 1.30% |
| scene / m2v_game_scene | 253 | 8890 | 3480 | 25 | 5 | 1.29% |
| u_hdmi_video_source / hdmi_video_source | 227 | 227 | 38 | 0 | 0 | 1.16% |
| u_hdmi_island_data_gen / hdmi_island_data_gen | 170 | 312 | 376 | 11 | 0 | 0.87% |
| u0_hdmi_tmds_encode / hdmi_tmds_encode | 161 | 161 | 160 | 0 | 0 | 0.82% |
| u2_hdmi_tmds_encode / hdmi_tmds_encode | 160 | 160 | 108 | 0 | 0 | 0.82% |

### 当前 Top20 LUT growth versus 冻结22

使用两份gate报告相同层级口径；这张表列增长，不掩盖新增功能成本。主要下降在song_game（4067→2116，−1951）；全局打包变化会使未改模块出现少量面积浮动。

| 实例路径 | Before | After | ΔLUT |
|---|---:|---:|---:|
| top/core/song_library$loader/reader | 854 | 1403 | +549 |
| top/core/scene/baked_display$renderer | 2246 | 2603 | +357 |
| top/core/visual_events$player | 0 | 302 | +302 |
| top/core/scene/custom_chart$store | 1341 | 1480 | +139 |
| top/core/scene/formal_visual$energy | 156 | 280 | +124 |
| top/core/animated_background$u_sequence | 20 | 125 | +105 |
| top/core | 199 | 267 | +68 |
| top/core/song_library$loader | 114 | 159 | +45 |
| top/core/scene/formal_audio$feedback_mix$effect_rom | 0 | 36 | +36 |
| top/core/decoder | 281 | 316 | +35 |
| top/core/hybrid_sectors$arbiter | 111 | 131 | +20 |
| top/core/hdmi/tx/u_hdmi_tx_controller_wrapper/u_hdmi_island_data_gen | 159 | 170 | +11 |
| top/core/scene | 245 | 253 | +8 |
| top/core/hdmi/tx/u_hdmi_tx_controller_wrapper/u_hdmi_video_source | 224 | 227 | +3 |
| top/core/hdmi/tx/u_hdmi_tx_controller_wrapper/u2_hdmi_tmds_encode | 157 | 160 | +3 |
| top/core/scene/song_game$engine/shared_builtin_rom$rom | 0 | 2 | +2 |
| top/core/hybrid_visual$local_layer | 391 | 393 | +2 |
| top/core/timing | 42 | 44 | +2 |
| top/core/hdmi/tx/u_hdmi_tx_controller_wrapper/u_hdmi_island_data_gen/u_audio_clock_regeneration_packet | 27 | 29 | +2 |
| top/core/sd/spi_master_m0 | 67 | 68 | +1 |

### 时序、回归与后续预算

最终时序只认`td_project/s4_pr.timing`与`s4_phy.ts`（显式fix_hold之后，配套s4_pr.db）；脚本已自动交叉核对并拒绝负WNS或非零TNS。原SDC未放宽，没有新增false path。RAM护栏核对13个实际所有者，共63 BRAM，无展开的大数组警告。

A7再次收紧为5拍延迟核对：`visual_event_preview_A7_latency`的249组视觉阈值和2300拍全计分/判定/Auto输出对比通过；16局游戏回归通过。A7完整双曲PLAY/Listen现已分别核对12480000 PCM样本通过，包含四轮、暂停、复位、Replay和M4响应；旧03/04真实媒体也通过。最终A7源码的新演出真实SPI/BMP/SDRAM/HDMI功能断言现已全部通过，83项与STA共同输入相同。原驱动的超时常量警告已用严格单行源码等价、实际4秒期限核对及新TB零警告编译完成处置；原失败记录保留，详见补丁设计与核收。软件功能核收与负责人PLAY/LISTEN等实板反馈已补齐，现归档23号功能版；演出美术质量仍按负责人要求后期改进，Piano尚未实现。

到85%尚有879 LUT，到器件上限3819 LUT；BRAM仅余1块。Piano不能照搬第二套缓存：应优先用TF/SDRAM存谱页，只缓存当前事件，并研究互斥模式复用CUSTOM存储。未执行的高风险项仍是local动画迁SDRAM、官方FIFO调整；没有证据前不实施。当前已达到80～85%目标，Visual阶段停止继续扩大优化范围；Piano阶段按实测新增负载再判断下一组优化。

## 2026-10-07：Song02 OP 候选复核（尚未实板核收）

正式对比基线为23号（`da3dac13dab72f09e45a64401171e1aa2ba8349a`）。使用其归档 `s4_gate.area`，与本地正式构建报告 SHA256 一致；不复用上文早期22号数字。候选工作目录 `E:/FPGA_Sim/song02_op_20261007_01`。

最终控制版本 seed3 的 TD 增量布线报 `PHY-8075`（失效物理引脚）与局部布线冲突，未生成候选 bit。这不是通过的 routed 结果。当时综合15001 LUT、8590 FF、64 BRAM、7 DSP，没有容量溢出证据；同一RTL换 seed4 后 routed 通过。之后修复后台帧取消后的重写阻塞，最终 seed4 综合15624 LUT、8590 FF、64 BRAM、7 DSP；routed 16399 LUT（83.67%）、8837 FF、64 BRAM、7 DSP，setup +0.326 ns、hold +0.023 ns、TNS 均为0。当前权威目录为 `routed-back-rewrite`，未使用失败布局生成 bit。

复核范围：当前构建95项输入中的 55 个 Verilog 文件；逐文件静态结构清单见 `rtl-resource-inventory.json`。官样加密部分仅检查接口、资源与报告，不声称审阅加密实现。既有全工程审计仍适用，本节列出当前全部生产 hierarchy 的排序。

### 当前综合 Top20（独占 LUT 排序；FF/BRAM/DSP 为含子树）

| 实例 / 模块 | 独占 LUT | 含子树 LUT | FF | BRAM | DSP | 占综合总 LUT |
|---|---:|---:|---:|---:|---:|---:|
| baked_display$renderer / m2v_asset_compositor | 3033 | 3569 | 1031 | 16 | 0 | 19.41% |
| song_game$engine / m2v_song_game | 2129 | 2131 | 439 | 1 | 0 | 13.63% |
| custom_chart$store / m2v_custom_chart | 1476 | 1476 | 860 | 6 | 1 | 9.45% |
| reader / m2v_chart_tf | 1405 | 1481 | 782 | 1 | 0 | 8.99% |
| bands / pcm_spectrum_4band | 794 | 794 | 405 | 0 | 4 | 5.08% |
| music / m2v_music_assets | 536 | 536 | 105 | 6 | 0 | 3.43% |
| u_snapshot / m2v_ui_snapshot | 476 | 476 | 474 | 0 | 0 | 3.05% |
| visual_events$player / m2v_visual_events | 430 | 430 | 161 | 2 | 0 | 2.75% |
| hybrid_visual$local_layer / m2v_local_animation | 397 | 397 | 249 | 16 | 0 | 2.54% |
| framebuffer / m2v_sdram_framebuffer | 347 | 506 | 407 | 4 | 0 | 2.22% |
| decoder / bmp_read | 316 | 316 | 290 | 0 | 0 | 2.02% |
| formal_visual$energy / m2v_music_energy | 280 | 1074 | 476 | 0 | 4 | 1.79% |
| core / m2v_system_top | 279 | 15315 | 8406 | 64 | 7 | 1.79% |
| formal_media$audio / m2v_demo_audio | 278 | 278 | 305 | 2 | 0 | 1.78% |
| u_hdmi_island_data_assemble / hdmi_island_data_assemble | 277 | 277 | 418 | 0 | 0 | 1.77% |
| scene / m2v_game_scene | 253 | 9337 | 3480 | 25 | 5 | 1.62% |
| u_hdmi_video_source / hdmi_video_source | 227 | 227 | 38 | 0 | 0 | 1.45% |
| u_hdmi_island_data_gen / hdmi_island_data_gen | 168 | 306 | 376 | 11 | 0 | 1.08% |
| u0_hdmi_tmds_encode / hdmi_tmds_encode | 161 | 161 | 160 | 0 | 0 | 1.03% |
| u2_hdmi_tmds_encode / hdmi_tmds_encode | 160 | 160 | 108 | 0 | 0 | 1.02% |

### 相对23号的 Top20 LUT 增长

| 实例路径 | 基线独占 LUT | 当前独占 LUT | 增长 |
|---|---:|---:|---:|
| top/core/scene/baked_display$renderer | 2603 | 3033 | +430 |
| top/core/visual_events$player | 302 | 430 | +128 |
| top/core/formal_media$audio | 255 | 278 | +23 |
| top/core/scene/song_game$engine | 2116 | 2129 | +13 |
| top/core | 267 | 279 | +12 |
| top/core/scene/u_lifecycle | 142 | 149 | +7 |
| top/core/sd/sd_card_cmd_m0 | 151 | 157 | +6 |
| top/core/hybrid_visual$local_layer | 393 | 397 | +4 |
| top/core/framebuffer | 344 | 347 | +3 |
| top/core/song_library$loader/reader | 1403 | 1405 | +2 |
| top/core/scene/baked_display$renderer/music | 535 | 536 | +1 |
| top/core/hdmi/tx/u_hdmi_tx_controller_wrapper/u_hdmi_island_data_assemble | 277 | 277 | +0 |
| top/core/controller/u1_init_ref | 26 | 26 | +0 |
| top/core/scene/u_pcm | 63 | 63 | +0 |
| top/core/framebuffer/u_write_fifo | 52 | 52 | +0 |
| top/core/hdmi/phy/u2_lane_lvds_8_1 | 10 | 10 | +0 |
| top/core/hdmi | 0 | 0 | +0 |
| top/core/framebuffer/u_write_fifo/wr_to_rd_cross_inst | 16 | 16 | +0 |
| top/core/hdmi/tx | 0 | 0 | +0 |
| top/core/scene/u_snapshot | 476 | 476 | +0 |

### 结构检查与决策

- 静态标题、四轨底座和全部 OP 场景均由 PC 预生成 BMP；生产仍为一个 asset compositor 和一个 BMP/SDRAM 路径，没有复制第二套视频管线。旧大型 procedural compositor/music_visual 仅留作测试 oracle，未进入生产 hierarchy。
- 新切图序列为同步 BRAM ROM，原事件 RAM 保留；当前全部64 BRAM均已核对实际映射，无 SYN-5042 或数组展开失败。已有谱面 RAM、音频 FIFO、内置谱 ROM 与双bank逻辑未重构。
- 四个 M4 频段按既有4位字段读取；sample23位、count11位、song5位沿用现有范围。TF LBA/协议字段仍为32位；没有仅为本功能扩大计分位宽。
- 新图片地址使用小索引和常数跨度，DSP增2；实时乘法不进入像素逐点路径。新增HUD复用原字体端口、BCD和四时钟像素流水。
- 大户仍包括统一渲染器、判定、TF解析和CUSTOM存储。原CRC、判定窗口、音频与目录没有为节省资源而裁剪；旧实验分支由既有参数裁掉。
- 新请求采用稳定载荷握手，源域寄存完成标志后再同步；收到请求的应答延后一SD周期，避免旧完成状态跨域落到新请求。事件器同时匹配当前事件ID/时间，已用全迟到序列检出旧错误并验证修复。
- 已通过：生产48事件、全48迟到、取消预读、旧曲提交顺序；新UI五帧；旧UI249帧与其他歌曲31帧像素差分；Manual/Auto/PCM/M3/M4/CDC、上传/目录/双bank单元回归。两项媒体长测按负责人要求停止，不能标为全部通过；改用关键检查通过后先实板审阅候选的流程。

| 优先级 / 候选 | 当前代价 / 预计收益 | 难度与风险 | 当前决定 |
|---|---|---|---|
| A：同RTL更换布局种子 | 不改变逻辑数量；可能避开后优化引脚冲突 | 低；重跑完整routed检查 | seed4 已通过；最终含后台帧修复也通过 |
| B：事件ROM与现有RAM共用加载 | 新ROM占1 BRAM；潜在释放1 BRAM | 中；涉及原TF载入互斥/重开/数据完整性 | 本轮不扩展，Piano资源评估时再考虑 |
| B：原local双buffer搬到SDRAM | 当前16 BRAM；收益需另测 | 高带宽/冻结画面风险，需真实SPI与实板重验 | 暂不执行 |
| C：缩短官方HDMI FIFO | 视频3、音频11 BRAM | 高风险，加密核和音频时序约束难证明 | 不执行 |

最终报告 `s4_phy.area`、`s4_pr.timing`、`s4_phy.ts` 已核对；95 项生产输入一致。后台重写实际 SDRAM 与默认路径分别通过 3,072,000／2,457,600 像素核对。两项完整媒体按负责人要求后置，实板效果待反馈；候选 bit 已生成并完成 Flash 写入与校验，尚非正式版本。BRAM已满，M6.5不能按仍有空闲BRAM规划；本轮不因此删除曲目或既有功能。
