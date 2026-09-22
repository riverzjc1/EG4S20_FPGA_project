# S2：真实 SDRAM 帧缓存集成验证

## 结果

**功能候选通过。** 两张标准640×480、24-bit BMP经过官方解码器、厂商异步FIFO、真实加密SDRAM控制器及未修改APUG011参考模型，再从读FIFO按官方扫描时序逐像素输出。没有通过直接预装或读取模型内部数组代替这条链路。

图像按0→1→0加载/显示；3次完整写入共921600个32位字，8个显示帧共 **2457600个像素全部比较一致**。后台写图、提前手动切换、自动切换和旧缓冲重新分配均验证。仿真约184.77 ms，注入 **1837次8 μs停顿**，观察 **9103次刷新**，没有FIFO欠读/溢出或协议故障；每个刷新命令间隔均经过70 ns–31.248 μs检查。

这是帧缓存功能层完成，不是生产整机验收：输入仍使用扇区服务模型，未接物理SPI；输出检查到RGB扫描，未接TMDS/HDMI收端；生产PLL/SDC未改，原Setup WNS=-6.699 ns仍开放。

## 实现与接口

- 实现：`src/hdl/m2v_sdram_framebuffer.v`；接口/预算见 [S2接口与验收](../../../docs/S2_真实帧缓存接口与验收.md)。
- 复用官方 `bmp_read`、`color_bar`、两种异步FIFO，以及 `sdr_as_ram/sdr_init_ref/sdr_wrrd`；不复用未处理busy/refresh的旧帧调度器。
- 帧字地址0与307200，每字`{RGB,8'h00}`。写地址逐行翻转BMP的底向上布局，保留完整24位颜色。
- 两个512×32 FIFO各有511字有效容量；64字突发，低水位256字时优先显示，预留完整突发空间；实际读响应全部返回后再切换事务。
- 各域异步复位、同步释放；像素帧请求与返回数据握手，显示提交确认返回mem域后才允许复用旧显示缓冲；整帧写入完成也有往返确认，避免下一帧与完成脉冲竞态。
- 初始化前不接纳BMP整帧请求，防止SDRAM等待初始化时写FIFO堆满；像素输出与valid采用相同一拍寄存管线。
- 时钟：write 50 MHz、mem 125 MHz、pix 25 MHz，像素时钟使用不同初相位。SDRAM为S1的270°理想相位候选，不能推导生产布线时序。

## 新发现：自动刷新重复命令

扩大负载后发现S1短测试没有触发的问题：原控制器自动刷新模式在写突发结束后偶发连续两个周期输出REF。最小复现：

```text
13864114 ns  CMD=001  WR_RD_REF_BUSY=0011
13864122 ns  CMD=001  WR_RD_REF_BUSY=0011
REFRESH_GAP=8 ns，模型要求 tRC >=70 ns
```

参考模型的该项检查只比较连续REF之间的间隔，不是ACT或tRP检查。第一轮虽然全部像素一致，仍有模型ERROR，脚本正确判失败；不能仅凭画面正确或PASS字符串通过验收。

候选修复使用APUG011已有的手动接口：`self_refresh_open=0`，由仲裁器每2500个mem周期（20 μs）到期后优先申请一次`App_ref_req`，等`refresh_busy`完整起落并收尾，才允许新读写。64字突发的收尾与8 μs停顿均在刷新预算内。**没有修改加密控制器、减少模型时序值或关闭时序检查。** 原自动刷新模式保留为对照。

## 实际运行与证据

| 用例 | 完整运行目录 | 结果 |
|---|---|---|
| 受限停顿、手动刷新候选 | `E:\FPGA_Sim\sdram_framebuffer_20260922_160628` | PASS，921600写字、2457600读字/像素 |
| 原控制器自动刷新 | `E:\FPGA_Sim\sdram_framebuffer_20260922_160825` | EXPECTED_FAILURE，13.864122 ms捕获相邻REF违规 |
| 超出停顿预算 | `E:\FPGA_Sim\sdram_framebuffer_20260922_160712` | EXPECTED_FAILURE，200 μs停顿开始约17.976 μs后触发欠读 |

8个完整显示帧包括buffer0的5帧、buffer1的3帧。旧buffer等待新显示确认期间，共观察到608645个write时钟的请求等待检查；尚未切换时没有获准覆盖显示缓冲。正常输入扇区数据以最高25 MB/s提供，约8.33 Mpx/s，快于真实25 MHz单线SPI，属于加速加载压力条件。

精简日志、参数、源文件SHA256和汇总均在 [sdram-framebuffer-evidence](sdram-framebuffer-evidence/)。三个用例均与最终RTL/Testbench/官方依赖hash核对一致。保留官方1条编译和10条优化告警：5条unsized-constant相关诊断（含编译）、6条FIFO生成器省略禁用B写输入/未使用A读输出的诊断；未隐藏模型ERROR和时序检查。

## 运行

仓库根PowerShell：

```powershell
# 统一入口新增S2分组：正例 + 自动刷新缺陷对照 + 超时停顿负例
& .\projects\official_example_validation\scripts\run_all_simulations.ps1 -Suite Framebuffer

# 单跑正常候选
& .\projects\rhythm_game_m2_virtual\scripts\run_sdram_framebuffer.ps1

# 两个预期失败的单项命令会返回非零；suite会检查具体失败原因
& .\projects\rhythm_game_m2_virtual\scripts\run_sdram_framebuffer.ps1 -ControllerAutoRefresh
& .\projects\rhythm_game_m2_virtual\scripts\run_sdram_framebuffer.ps1 -Overstall
```

本次三个单项均实际运行；新聚合入口完成语法核对，未为测试包装脚本再次重复长仿真。原有10项媒体与S1的最近回归仍为上一轮结果，本轮不把它们计为重新执行。

## 后续边界

接下来做S3的`note_active/判定反馈`一致快照，并连接此缓存的RGB与游戏OSD；音频时基和频谱快照逐项验收。S4再拼接物理SPI、完整HDMI音视频收端，并在隔离TD工程验证资源/时序。新FIFO存储容量约4个ERAM9K是估算，当前未对新增RTL综合，不声称满足资源护栏或硬件时序。
