# M5.3 当前水晶与尖头羽片证据

compositor为当前正式纹理/完整尖条，405帧124416000像素；select_spi_sdram为当前M53源码真实SPI/BMP/官样SDRAM/HDMI/local与PCM，连续21次选曲不加载背景，Song02进入后先等新背景再消费sample0。该整机测试的短intro/menu是协议fixture；正式声音另由audio逐样本核对。audio/manual/capacity/local是本轮前期已跑过、仍适用于未改的音频/判定/局部加载底层；不把旧美术预览当成当前通过。

routed是最终14号工程（12号全局时钟缓冲综合网表＋高时序布局参数），setup+0.179/hold+0.011ns、TNS0、coverage99.93%，54输入SHA全部匹配。按s4_phy.area报告15421LUT/5078REG/40BRAM/4DSP；s4_gate.area仅为综合口径。新游戏时钟仍为板载50MHz，增加一只官方BUFG；SDC与18完全一致，没有新增例外。失败10/11的hold、12的setup、13的TD ECO崩溃都未交付。

19号bit仅生成，未自动下载/写Flash。TF沿用18七区，当前零写卡，历史实卡完整回读见M52证据；没有新的实板SPI吞吐测量。预览为仿真真实像素/PCM控制，检查了静帧和顺序联系表，连续观感、显示器比例与新19实板仍由负责人核收。
