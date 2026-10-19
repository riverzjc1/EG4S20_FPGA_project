"""Deliver one existing, sliced, colour-separated Bambu project; no geometry edits."""
from pathlib import Path
from xml.etree import ElementTree as ET
import collections
import hashlib
import json
import shutil
import sys
import zipfile

R = Path(__file__).resolve().parents[1]
TRIAL = '--trial' in sys.argv
COMPLETE = '--complete-module' in sys.argv
FULL = '--full-repair' in sys.argv
if TRIAL or COMPLETE == FULL:
    raise SystemExit('Choose --complete-module (M0 v05) or --full-repair (remaining v06); legacy packages are retired.')
SOURCE = R / ('print_packet/01_Trial_Module_X1C_PETG.3mf' if TRIAL else
              'print_packet/02_Full25_Remaining_X1C_PETG.3mf')
DEST = R.parent / ('delivery/Piano25_Trial_5Keys_20261019' if TRIAL else
                   'delivery/Piano25_Print_20261019')
PROJECT = DEST / ('Piano25_五键试装_一盘黑色.3mf' if TRIAL else
                  'Piano25_整套打印_黑白分盘.3mf')
NAMES = [('Trial_1_Module_4_Parts', '01 黑色 五键试装 底座1 支架2 后挡1')] if TRIAL else [
    ('A_Bases_3', '01 黑色 底座3件'),
    ('B_Bases_2', '02 黑色 底座2件'),
    ('C_Stops5_Bearings10_Joins8', '03 黑色 后挡5 支架10 连接片8'),
    ('D_White_Remaining_1', '04 白色 琴键8件'),
    ('D_White_Remaining_2', '05 白色 琴键4件'),
    ('E_Black_Remaining_8', '06 黑色 琴键8件'),
]
if COMPLETE:
    SOURCE = R / 'print_packet/03_Complete_5Key_Module_X1C_PETG.3mf'
    DEST = R.parent / 'delivery/Piano25_Complete_Module_20261019'
    PROJECT = DEST / 'Piano25_M0_v05_已修复悬空_复用琴键.3mf'
    NAMES = [('Trial_1_Module_4_Parts', '01 M0 v05 黑色 底座1 支架2 后挡1 复用琴键')]
if FULL:
    SOURCE = R / 'print_packet/04_Full_Remaining_v06_X1C_PETG.3mf'
    DEST = R.parent / 'delivery/Piano25_Full_Remaining_v06_20261019'
    PROJECT = DEST / 'Piano25_整琴补打_v06_已扣除已有件.3mf'
    NAMES = [('A_Bases_3', '01 黑色 底座3件'), ('B_Bases_1', '02 黑色 底座1件'),
             ('C_Stops4_Bearings8_Joins8', '03 黑色 v06后挡4 支架8 连接片8'),
             ('D_White_Remaining_1', '04 白色 补打琴键8件'),
             ('D_White_Remaining_2', '05 白色 补打琴键4件'),
             ('E_Black_Remaining_8', '06 黑色 补打琴键8件')]
DEST.mkdir(exist_ok=True)
if COMPLETE:
    layer_audit = json.loads((R / 'evidence/m0_layer_audit_20261019.json').read_text())['fixed']
    assert not layer_audit['unsupported_new_components']
    assert layer_audit['source_sha256'] == hashlib.sha256(SOURCE.read_bytes()).hexdigest(), 'Re-run layer audit after changing the sliced project'
if FULL:
    digest = hashlib.sha256(SOURCE.read_bytes()).hexdigest()
    checks = json.loads((R / 'evidence/full_v06_layer_audit.json').read_text())
    assert len(checks) == 6 and all(not c['unsupported_new_components'] and c['source_sha256'] == digest for c in checks)
    access = json.loads((R / 'evidence/full_v06_support_access.json').read_text())
    assert access['project_sha256'] == digest

with zipfile.ZipFile(SOURCE) as z:
    assert z.testzip() is None
    payload = {n: z.read(n) for n in z.namelist()}
original = payload.copy()
metadata = payload['Metadata/model_settings.config'].decode('utf-8')
for old, new in NAMES:
    token = f'key="plater_name" value="{old}"'
    assert metadata.count(token) == 1, old
    metadata = metadata.replace(token, f'key="plater_name" value="{new}"')
payload['Metadata/model_settings.config'] = metadata.encode('utf-8')
with zipfile.ZipFile(PROJECT, 'w', zipfile.ZIP_DEFLATED, compresslevel=6) as z:
    for name, content in payload.items():
        z.writestr(name, content)

# Read back the delivered project, including every embedded slice, instead of
# claiming a fresh slice or a physical assembly test for a display-name change.
with zipfile.ZipFile(PROJECT) as z:
    assert z.testzip() is None
    changed = [n for n in original if z.read(n) != original[n]]
    assert changed == ['Metadata/model_settings.config'], changed
    settings = json.loads(z.read('Metadata/project_settings.config'))
    assert settings['filament_colour'] == ['#FFFFFF', '#000000']
    model = ET.fromstring(z.read('Metadata/model_settings.config'))
    sliced = ET.fromstring(z.read('Metadata/slice_info.config'))
    def md(node):
        return {m.get('key'): m.get('value') for m in node.findall('metadata')}
    objects = {o.get('id'): md(o) for o in model.findall('object')}
    plates = model.findall('plate')
    assert len(plates) == len(sliced.findall('plate')) == len(NAMES)
    counts, totals, report = [], collections.Counter(), []
    for index, (plate, slice_plate) in enumerate(zip(plates, sliced.findall('plate')), 1):
        rows = [objects[md(inst)['object_id']] for inst in plate.findall('model_instance')]
        extruder = '1' if not COMPLETE and not TRIAL and index in (4, 5) else '2'
        assert {r['extruder'] for r in rows} == {extruder}
        assert {f.get('id') for f in slice_plate.findall('filament')} == {extruder}
        counts.append(len(rows))
        for row in rows:
            totals[row['name'].rsplit('_', 1)[0]] += 1
        code = z.read(f'Metadata/plate_{index}.gcode')
        digest = z.read(f'Metadata/plate_{index}.gcode.md5').decode().strip().lower()
        assert hashlib.md5(code).hexdigest() == digest
        report.append({'plate': index, 'name': md(plate)['plater_name'],
                       'objects': len(rows), 'filament': extruder,
                       'grams': float(md(slice_plate)['weight']),
                       'seconds': int(md(slice_plate)['prediction'])})
    assert counts == ([3, 1, 20, 8, 4, 8] if FULL else [4] if COMPLETE or TRIAL else [3, 2, 23, 8, 4, 8])
    manifest = json.loads((R / 'print_packet/print_manifest.json').read_text(encoding='utf-8'))
    expected = ({'open_base_v04': 1, 'guided_rear_stop_v03': 1, 'removable_bearing_v04': 2}
                if TRIAL else {r['part']: r['print_quantity'] for r in manifest})
    if COMPLETE:
        expected = {'open_base_v04': 1, 'guided_rear_stop_M0_v05': 1, 'removable_bearing_v04': 2}
        assert not any(n.startswith(('white_', 'black_')) for n in totals)
    if FULL:
        expected.update(open_base_v04=4, removable_bearing_v04=8)
        expected.pop('guided_rear_stop_v03')
        expected['guided_rear_stop_v06'] = 4
    assert totals == collections.Counter(expected)

notes = '''五键模块：最小完整装配验证（2026-10-19）

打印：用拓竹打开“Piano25_五键试装_一盘黑色.3mf”，选择打开为工程。
一盘黑色PETG，只有4件：底座1、承轴支架2、后挡1。约40.63克、1小时45分。
X1 Carbon / 0.4mm喷嘴 / 纹理PEI / 0.2mm层高 / 4层墙 / 25%陀螺填充。
保留摆向和局部支撑设置。工程耗材2是黑色；耗材1白色未使用。核对实际机器、材料和料槽，不同则修改并重新切片。

另外拿这些现有实物，不用重打琴键：
三白两黑、已焊PCB1块；M3×10螺钉6颗、M3×20螺钉2颗、M3螺母8颗、M3×6×0.5垫圈8片。
Ø3×300mm钢轴1根、轴环2只及其配套螺钉、Ø20×8脚垫2只、匹配的内六角扳手。
验证接头空间时，两只板座都插入实际带线插头；线的远端不用接其他PCB。本轮先断电做机械试装。
这是最左侧M0模块：白键从左到右为white_L0_R1、white_L1_R1、white_L1_R0，黑键为black_offset0两只；完整键序是白、黑、白、黑、白。

装配顺序：
1. 去除支撑和毛刺，8颗螺母从底座顶部预放。不要硬塞PCB侧面狭窄的螺母入口。
2. 放PCB，先用2颗M3×10和垫圈定位前排；从后方插好带线插头，再补后排2颗M3×10和垫圈、理线。
3. 闲置SW4按已确认方案剪短外伸金属柄，保留开关壳体，确认残柄没有持续压住按钮；SW1、2、3、5、6保留。
4. 两只承轴支架用M3×20及垫圈松装，先不拧死。放五键，轻推钢轴穿过两支架和琴键；不顺就查毛刺和孔位，不硬敲。
5. 从后方轻装后挡，键尾进入对应槽，用2颗M3×10和垫圈轻带螺钉。对齐后逐颗紧支架并复查琴键，再固定后挡。
6. 两个轴环放在这个模块最外侧支架旁，留少量活动间隙，不能夹死琴键。300mm钢轴保持整根、不要切短；长段会伸出模块，放稳并避开手臂。底面贴2只脚垫。

看成色时检查这5项：
□ 支撑容易清除，底座能平放，螺母能放入且不随螺钉空转。
□ PCB能贴合支座，插头能插到底，后排螺钉有工具空间。
□ 钢轴能顺利穿入，锁紧支架后没有明显歪斜；必要时先实测再清孔。
□ 五键逐一轻按，能触发微动、松手能释放回位，不蹭邻键、不夹线、不持续压住闲置SW4。
□ 后挡能限制行程；不要越过限位硬压，观察按到底是否仍能正常回弹。
没有接电测量时，只能确认机械动作和开关反馈，不能据此宣称电气扫描通过。

这套可验证单模块的外观、孔槽、PCB/插头安装、五键手感和回弹；不验证模块连接片、跨模块黑键、整琴钢轴同轴性及五板串链。
沿用现有已切片试装模型，孔槽仍有打印误差风险；本次核对了4件数量、黑色分配、切片及压缩包完整性，没有修改几何或发送打印。
试装件合格后可用于整琴，后续整套少打1底座、2支架、1后挡，避免重复。
''' if TRIAL else '''25键钢琴：整套打印与装配要点（2026-10-19）

只打开 Piano25_整套打印_黑白分盘.3mf，选择“打开为工程”。所有待打印零件都在这一个文件里，按盘打印即可。
01 黑色：底座3件
02 黑色：底座2件
03 黑色：后挡5件、承轴支架10件、连接片8件
04 白色：白键8件
05 白色：白键4件
06 黑色：黑键8件
合计48件，约373克、14小时6分。每盘只有一种颜色；工程耗材1为白色、2为黑色，打印时对应实际料槽或外置料卷。
复用手上已有的三白两黑，本文件补打印12白＋8黑，装起来是25键。

当前参数：X1 Carbon、0.4mm喷嘴、PETG、纹理PEI板、0.2mm层高、4层墙、25%陀螺填充。
机器或材料不同，请在拓竹中改成实际配置并重新切片。保留工程中的摆向和支撑涂色；支撑、裙边打印后去除，不是装配零件。

装配不要一开始就把所有螺钉拧紧：
1. 清理毛刺与支撑，所有螺母优先从顶部预放。PCB侧槽只作备用入口，避免硬塞。
2. 五块底座在平面上并齐，连接片螺钉先松带。PCB先装前排螺钉，从后方插好线，再装后排螺钉、理线。
3. 承轴支架先松装，暂不放琴键，穿入整根钢轴帮助对齐；锁紧底座连接片后抽出钢轴。
4. 放琴键并重新穿轴，轻装后挡对齐键尾；逐颗紧支架并复查琴键转动，再固定后挡。轴环最后锁，不能夹紧琴键。
5. 断电逐键检查：不蹭邻键、不夹线、松手能回位。孔塞住先清理、实测，必要时修孔，不靠强拧螺钉拉正错位件。

连接片负责连接五块底座，支架托住钢轴；本包保留二者。支架拆开是为了让PCB后排螺钉能装进去，直接并回底座会重新挡住工具。
名义配合：M3孔3.4mm、钢轴孔3.6mm、M3螺母槽对边5.9mm。余量有限，不能保证实际打印后完全不用清孔。现有检查验证了理想尺寸的装配路径，尚未实装验证打印收缩和孔变形。
已焊的五个闲置微动为M0/SW4、M1/SW4、M2/SW5、M3/SW5、M4/SW6；按已确认方案剪短闲置钢柄，保留开关本体且保持释放，不能把所有板的SW4都剪掉。

这次只整理单工程、盘名和说明，未改变零件几何；沿用已通过的六盘切片，未发送打印任务。
'''
if COMPLETE:
    minutes = round(sum(p['seconds'] for p in report) / 60)
    grams = sum(p['grams'] for p in report)
    notes = f'''M0五键试装v05：已去掉后挡悬空孤块，复用已有三白两黑（2026-10-19）

琴键复用已有三白两黑，不重新打印。新打印结构＋现有琴键、PCB和五金组成完整M0五键模块。
打开“Piano25_M0_v05_已修复悬空_复用琴键.3mf”，选择打开为工程；已有旧窗口请关闭旧工程，重新打开此文件。
只有一盘黑色4件：底座1、承轴支架2、后挡1，约{grams:.1f}克、{minutes//60}小时{minutes%60}分。
已去掉误加的五个琴键和白色盘，本工程中没有琴键打印对象。
后挡改为单个连通实体，删除了避让切口留下的两块独立跨模块托台；五键下托面和上限位均保留。本版后挡只用于最左M0五键试装，不替代整琴跨模块黑键后挡。
单模块没有相邻底座，所以不用模块连接片；两只承轴支架和后挡都要装。

打印设置：X1 Carbon、0.4mm喷嘴、PETG、纹理PEI、0.2mm层高、4层墙、25%陀螺填充。
工程耗材2为黑色，耗材1白色未使用；对应实际黑色耗材。机器或材料不同需修改后重新切片。保留摆向及局部支撑。图中的蓝绿色仅用于区分结构件，实际结构件打黑色。

支撑怎么拆：
本工程是普通贴合支撑，不是树状支撑；顶部间隙0.3mm、侧面间隙0.5mm。
后挡仅在外脚下支撑，实际出料未进入键尾导槽；沿远离导槽的外侧开口方向分段取出。
承轴支架仅在悬臂下支撑，可向悬臂前端或左右侧退出。冷却后夹住支撑本体分段拆，不用薄轴臂当撬杆。
已检查支撑出口没有被实体封闭；实际PETG粘连及拆除手感需首件确认。

另外准备这些实物：
已有三白两黑琴键；已焊PCB1块；M3×10螺钉6颗；M3×20螺钉2颗；普通M3螺母8颗；M3×6×0.5平垫圈8片。
Ø3×300mm钢轴1根；轴环2只及紧定螺钉；Ø20×8脚垫2只；匹配的内六角扳手。
检查插头空间时，两只板座装上实际带线插头；另一端先悬空。先断电做机械装配。

支架怎么固定（看“支架怎么装.png”）：
两只装在PCB后方、底座左右两孔，长臂朝琴键前方伸，每只用1颗M3×20＋1片垫圈，拧入底座预放的螺母。
支架脚厚13mm，M3×10不够长，不要拿错。先松装，钢轴穿入对齐后再拧紧。
后挡怎么固定（看“后挡怎么装.png”）：从后方向前推入，键尾进入槽，用2颗M3×10＋2片垫圈固定在底座中间两孔。

装配顺序：
1. 清除支撑和毛刺，把8颗螺母从底座顶部预放，再贴上两只脚垫。支架螺钉伸出底座约3mm，8mm脚垫要先垫起底座。
2. 处理本次M0闲置SW4的外伸钢柄，方法见下段。
3. 放PCB，先装前排2颗M3×10和垫圈，插好带线插头，再装后排2颗M3×10和垫圈、理线。
4. 松装两只承轴支架。钢轴先穿左支架，按从左到右“放一键、穿过这一键，再放下一键”，最后穿右支架；不要同时扶五键找孔。顺序白、黑、白、黑、白，三白依次是white_L0_R1、white_L1_R1、white_L1_R0，两黑都是black_offset0。
5. 把松散线束拨开，再从后方轻装后挡；后挡到位后理线、对齐键尾，逐颗紧支架并复查琴键转动，再固定后挡。
6. 钢轴保持300mm不切，大致居中放，左右各伸出模块约120mm。两个轴环分别放在两只支架外侧，留少量间隙再锁紧，不夹死琴键；避免长轴只伸向一侧使模块歪倒。

可以剪哪个小钢柄：本次M0模块只处理SW4。
元件面朝上、两只白色插座在远端：靠插座一排从左至右为SW4、SW5、SW6；以PCB丝印SW4再次确认。
只剪短SW4干涉琴键的外伸金属自由端，保留开关壳体、铰接和按钮，不拆焊。SW1、SW2、SW3、SW5、SW6保留。
断电操作并清除金属碎屑；残柄不能持续压住按钮，剪后必须保持释放。模型中的残柄长度只是示意，没有验证可照抄的实物剪切毫米数。
这一结论只用于本次M0；后续其他模块不能都剪SW4。

试装看这几项：
螺母放得进去且不空转；PCB与插头能装到底、工具能拧后排螺钉；钢轴不用硬敲能穿入；后挡不夹键尾。
五键逐一轻按能触发微动并在松手后释放回位，不蹭邻键、不夹线；按到限位后不要继续硬压。
孔紧先去毛刺、实测，必要时清孔；不靠强拧螺钉拉正错位件。
本次核对了后挡单体、逐键装入顺序、五键0–4°行程及限位，并实际重新切片一盘；逐层出料路径检查检出旧版2处悬空岛、修复版0处，外脚与支架悬臂下方的支撑保留。实物装配、回弹与电气扫描仍待验证。
这个模块不验证相邻底座连接片、跨模块黑键、整琴同轴性和五板串链。
'''
if FULL:
    grams = sum(p['grams'] for p in report)
    minutes = round(sum(p['seconds'] for p in report) / 60)
    notes = f'''整琴v06：补打工程与装配（2026-10-19）

打开“Piano25_整琴补打_v06_已扣除已有件.3mf”，选择打开为工程。全部补打件在一个3MF，按颜色分6盘。
01 黑：底座3件；02 黑：底座1件；03 黑：v06后挡4、承轴支架8、连接片8。
04 白键8件；05 白键4件；06 黑键8件。共44件，约{grams:.1f}克、{minutes//60}小时{minutes%60}分。
已扣掉已有三白两黑，以及最小包M0的1底座、2支架、1后挡。这4个试装件合格后继续用于整琴；不是重打它们。
最小包v05后挡用于M0，本包v06后挡用于M1–M4；两版可以在本套装配中配合使用。

这轮修正：v06增加两处一体连接柱，把跨模块黑键托台连回后挡主体；每个后挡是一个实体，不再有独立小块。
25键下托、0–4°运动和上限位、后挡推入硬件路径及承轴螺钉工具通道已做数字检查。
已把五板实焊的30只微动壳体都纳入检查。闲置柄仍要按下文处理，不能让其按钮一直被压住。

打印与拆支撑：
X1 Carbon / 0.4mm / PETG / 纹理PEI / 0.2mm层高 / 4层墙 / 25%陀螺填充。白耗材1、黑耗材2，对应实际料槽。
保存工程内的摆向、局部普通支撑涂色和对象参数。顶部/底部支撑间隙0.3mm、侧距0.5mm；这份不是树状支撑。
后挡中间五个导槽无支撑；左右外侧托台下有可拆支撑，分别从左、右外侧取出。大脚下支撑向远离导槽的一侧退出。
支架支撑可从悬臂前端或左右侧分段取出。冷却后夹支撑本体，不用薄轴臂当撬杆。
v06边缘托台支撑会落在零件外侧表面，已检查有向外开口；实际PETG粘连和拆除手感仍待首件。
黑键沿用原STL和普通支撑，分清black_offset0、black_offset3，清完支撑后分开放。

五金总量：M3×10共46颗，M3×20共10颗，M3螺母56颗、M3×6×0.5垫圈56片、Ø20×8脚垫10只；Ø3×300钢轴1根、轴环2只。
扣除M0已装量，另外拿M3×10四十颗、M3×20八颗、螺母和垫圈各48个、脚垫8只；钢轴和轴环继续复用。
M3×20用于承轴支架；M3×10用于PCB、后挡和连接片。连接片共8块，每条模块接缝前后各1块，每块2颗螺钉。

整琴装配顺序：
1. 取下M0轴环、钢轴、琴键和后挡，保留其底座和PCB，按整琴顺序重新穿轴；这些件继续使用。
2. 新底座先从顶部放入螺母、贴脚垫。五块底座在平面并齐，8块连接片先松带，不一开始锁死。看“连接片位置.png”。
3. 各PCB先装前排螺钉，再插带线插头、补后排螺钉。线束暂松放，插壳朝键尾，不靠拉电线拔插。
4. 十只承轴支架松装，先用空钢轴穿过十支架作对齐参考，再逐步固定底座连接片；不要靠强拧螺钉拉正歪斜。抽出钢轴，检查螺钉不顶桌面。
5. 钢轴先穿最左支架，按K01到K25从左至右“放一键、穿过这一键”，经过每只支架时轻推，不硬敲。
6. 拨开松线，从后方推入五个后挡，对齐键尾；逐步紧支架、后挡，每紧一处复查邻键是否自由。最后整理线束，避免夹在后挡下。
7. 300mm钢轴整琴时左右各略露出，轴环靠最外两支架外侧锁紧，不夹琴键。逐键断电试按，再进行电气核验。

琴键顺序（每行左到右，先按3MF对象名称分拣）：
白A=white_L0_R1；白B=white_L1_R1；白C=white_L1_R0；白D=white_L0_R0。
黑a=black_offset0；黑b=black_offset3。
M0/K01–K05：白A、黑a、白B、黑a、白C（复用已有五键）。
M1/K06–K10：白A、黑a、白B、黑a、白B。
M2/K11–K15：黑b、白C、白A、黑a、白B。
M3/K16–K20：黑b、白C、白A、黑a、白B。
M4/K21–K25：黑b、白B、黑a、白C、白D。

闲置小钢柄：M0/SW4、M1/SW4、M2/SW5、M3/SW5、M4/SW6。只剪短干涉的外伸金属自由端，保留开关本体且保持按钮释放；不能把全部板的SW4都剪掉。
板间连接：M0.J2→M1.J1、M1.J2→M2.J1、M2.J2→M3.J1、M3.J2→M4.J1，每条线1对1到6对6；M0.J1到开发板沿用已有针号说明。电气正确仍须实板确认。

这份是数字检查通过的整琴试制包；当前M0试装手感、v06外侧支撑拆除与整琴实装尚未实物验收。
'''
(DEST / '打印与装配要点.txt').write_text(notes, encoding='utf-8-sig')
files = [PROJECT, DEST / '打印与装配要点.txt']
if COMPLETE:
    for source, target in [('m0_bearing_install_v05.png', '支架怎么装.png'), ('m0_rear_install_v05.png', '后挡怎么装.png')]:
        shutil.copy2(R / 'review/images' / source, DEST / target)
        files.append(DEST / target)
if FULL:
    for source, target in [('full_v06_join_detail.png', '连接片位置.png'),
                           ('full_v06_stop_support.png', 'v06后挡与支撑出口.png')]:
        shutil.copy2(R / 'review/images' / source, DEST / target)
        files.append(DEST / target)
archive = DEST.with_suffix('.zip')
with zipfile.ZipFile(archive, 'w', zipfile.ZIP_DEFLATED, compresslevel=6) as z:
    for p in files:
        z.write(p, p.name)
with zipfile.ZipFile(archive) as z:
    assert z.testzip() is None
    assert len(z.namelist()) == len(files)
    assert z.read(PROJECT.name) == PROJECT.read_bytes()
audit = {'project': str(PROJECT), 'archive': str(archive), 'plates': report,
         'source_sha256': hashlib.sha256(SOURCE.read_bytes()).hexdigest(),
         'project_sha256': hashlib.sha256(PROJECT.read_bytes()).hexdigest(),
         'archive_sha256': hashlib.sha256(archive.read_bytes()).hexdigest(),
         'only_changed_3mf_entry': changed, 'geometry_settings_supports_and_gcode_unchanged': True,
         'zip_crc': 'PASS', 'gcode_md5': 'PASS', 'physical_assembly': 'NOT_EXECUTED'}
(R / ('evidence/full_v06_package.json' if FULL else 'evidence/complete_module_package_20261019.json' if COMPLETE else 'evidence/trial_package_20261019.json' if TRIAL else
      'evidence/print_only_package_20261019.json')).write_text(
    json.dumps(audit, ensure_ascii=False, indent=2), encoding='utf-8')
print(json.dumps(audit, ensure_ascii=False, indent=2))
