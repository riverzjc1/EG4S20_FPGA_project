# 640×480 UI 资源接口

**M2当前正式入口**：`fullscreen_640x480_m2/ui_play_bg.bmp`（同目录common/title/select/result为同图入口）。用户已实板确认640×480会全屏拉伸到16:9，因此保留M1 v02完整1280×720母版，非等比压入640×480，不裁切；实际M2显示比例仍待人工核收。旧M1中央裁切版`current_640x480/`原样保留。TF仍LBA4096、单背景；格式/大小/加载器不变，详见`m2-resource-manifest.json`。

M2 PLAY安全区：底部暗板y≥276，四键中心128/256/384/512、66×88、y384..472；预读y284..368、8档125ms；Combo左上、AUTO右上、判定短时居中。正式上部不再画旧长轨或四条频谱，原renderer测试保留。RESULT数字仍x400，BIG cell改24×32；NORMAL16×24，固定字模增粗一列。`fixed_m2/`是`export_m2_font.py`从RTL字模导出的参考PNG，运行权威仍是compositor常量，不是动态TF sprite。图中中文优先静态烘焙，动态判定/数字/AUTO保留固定英文。

下方布局为M1及更早测试接口的历史说明，不能套用到M2正式PLAY。

M1正式板级改从TF **裸LBA4096**加载`current_640x480/ui_common_bg.bmp`，五个状态共用；`master/`保留原始生成及v01/v02高清母版，`legacy_test/`归档旧卡实际测试图。根目录下方旧BMP是上一轮兼容测试夹具/布局参考，正式打包不使用它们。当前正式四页命名入口在`current_640x480/`，暂时图像相同；不做运行时多图加载。详见`m1-resource-manifest.json`、`master/generation.json`、`qc.json`与`docs/M1_正式视听基线_2026-10-03.md`。

| 文件 | 本轮用途 |
|---|---|
| `ui_common_bg.bmp` | 旧单图测试夹具，暗色装饰和右下角静态中文 |
| `ui_title_bg.bmp` | TITLE 布局参考，尚未按状态加载 |
| `ui_select_bg.bmp` | SELECT 布局参考，保留原两项选曲结构 |
| `ui_play_bg.bmp` | PLAY 安全区参考；图中的“安全区”等说明不是正式画面文字 |
| `ui_result_bg.bmp` | RESULT 布局参考，数字框必须留空 |
| `layout_reference.png` | 四页静态参考合图，不是 RTL 实测截图 |
| `fixed/*.png` | 从实际 RTL 字模导出的固定单色字图参考，不是 TF 运行时 sprite |

## 文件与颜色规范

- 背景严格 640×480、24-bit BGR 像素排列、RGB888 颜色、BI_RGB 无压缩、正高度 bottom-up、54 字节头、像素起点 54、总长 **921654 字节**。不接受 PNG、调色板、alpha、RLE 或 top-down BMP 作为现有解码器输入。
- 图片外部修改后仍沿用文件名，不改变 RTL。正式修订可另外留版本目录，不把版本号写入 FPGA 接口。
- 默认底色 `#091120`，动态面板 `#101A2D`；装饰建议不超过 `#294763`。音符与反馈安全区不要放高对比边缘、亮白文字、饱和红黄青紫块或类似音符的横条。
- 判断色：PERFECT `#6EF5FF`、GOOD `#FFD055`、MISS `#FF728B`。保留这些亮色用于动态反馈；不要铺满背景。
- `fixed` 是 L 模式单色 mask：白色为字形、黑色为透明参考。当前英文 glyph 常量是唯一字模来源，`generate_ui_resources.py` 从 compositor 导出，不创建第二套 ROM 权威。

## 安全区（物理像素，右/下边界不含）

坐标唯一来源：`src/hdl/m2v_ui_compositor.v` 的 layout localparam 区。资源脚本读取该区。

| 页面 | 预留区 |
|---|---|
| TITLE | 大面板 `[80,560)×[112,360)`；开始按钮 `[176,464)×[272,320)`，左侧箭头留空 |
| SELECT | A `[56,304)×[136,344)`；B `[336,584)×[136,344)`；箭头 y=256；页头 `(64,64)`；操作提示 y=384 |
| PLAY | 音符/轨道 `[112,500)×[48,432)`；HUD `[508,632)×[48,416)`；判定线 y=396；频谱 `[120,488)×[440,472)` |
| PLAY HUD | COMBO 标签 `(528,64)`；三位数字 `(528,88)` 占 96×32；反馈 `(512,160)` 占至多 112×16；计数 y=240/288/336 |
| PAUSE | 仅覆盖 `[192,432)×[176,256)`；判定线、下半轨道及 HUD 保持可见 |
| RESULT | 面板 `[80,560)×[112,416)`；标签 x=128；数字 x=400、96×32；行 y=144/200/256/312；重开提示 y=376 |

## 中文与正式美术替换

中文标题、曲名、静态说明、装饰、结算标签可烘焙到 BMP。当前单背景只能放跨页面共享的中文，如右下角“四键节奏”；四页参考里的中文不能自动随状态切换。

当前 compositor 默认 `BAKED_LABELS=0`：提供英文 fallback 标签和暗面板。将来有真正按页匹配的静态图片时，可在 compositor 实例启用 `BAKED_LABELS=1`，让 TITLE/SELECT/RESULT 内部图片和 PLAY 页头透出，继续叠加光标/边框/数字/音符/判定/暂停。**不能直接在当前公共背景上开启此参数**，否则静态菜单标签缺失。PLAY 轨道/HUD/暂停仍由 FPGA 提供稳定的暗色底板。

PERFECT、GOOD、MISS、COMBO、PAUSE 与动态数字保留固定英文/字模更省资源。未实现中文编码、字符串排版、字库加载或 Unicode/GBK ROM。

生成占位与固定字图：

```powershell
python projects/rhythm_game_m2_virtual/scripts/generate_ui_resources.py
# 只生成本地裸扇区镜像；不会访问实物 TF 卡
& projects/rhythm_game_m2_virtual/scripts/prepare_board_bmp_image.ps1 `
  -BmpPath projects/rhythm_game_m2_virtual/assets/ui/ui_common_bg.bmp `
  -OutputDir E:\FPGA_Sim\ui_media_<新名字>
```

正式美术 AI 可按此尺寸、暗色约束和空白安全区替换公共背景；独立四页的正式美术先按参考生产，页切换接入另行验收。
