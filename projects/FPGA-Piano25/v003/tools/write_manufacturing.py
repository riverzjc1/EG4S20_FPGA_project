"""Quote/print exchange assets from verified CAD; no PCB copper or sensor claims."""
import argparse,csv,hashlib,json,math,shutil,struct,zipfile
from pathlib import Path
p=argparse.ArgumentParser();p.add_argument('--cad',default='E:/FPGA_CAD/Piano25_v003');a=p.parse_args()
cad=Path(a.cad);report=json.loads((cad/'mechanism-verification.json').read_text())
assert report['status']=='PASS_CAD_AND_CALCULATION_ONLY'
source_volumes={x['part']:x['volume_mm3'] for x in report['mesh_parts']}
packet=cad/'print_packet';packet.mkdir(exist_ok=True)
counts=report['whole25_print_counts'];manifest=[]

def rotation(part,v):
    x,y,z=v
    if part.startswith('white_') or part=='keeper':return x,-y,-z
    if part=='black':return z,y,-x
    return x,y,z

for i,(part,count) in enumerate(counts.items(),1):
    raw=(cad/f'{part}.stl').read_bytes();n=struct.unpack_from('<I',raw,80)[0]
    triangles=[];vertices=[]
    for j in range(n):
        t=struct.unpack_from('<12fH',raw,84+50*j)
        normal=rotation(part,t[:3]);pts=[rotation(part,t[k:k+3]) for k in (3,6,9)]
        triangles.append((normal,pts));vertices.extend(pts)
    low=[min(v[k] for v in vertices) for k in range(3)]
    high=[max(v[k] for v in vertices) for k in range(3)]
    binary=bytearray(b'Print orientation only; verified assembly STL remains separate'.ljust(80,b' '))
    binary+=struct.pack('<I',n)
    for normal,pts in triangles:
        coords=list(normal)
        for v in pts:coords.extend(v[k]-low[k] for k in range(3))
        binary+=struct.pack('<12fH',*coords,0)
    filename=f'{i:02d}_{part}_QTY{count}.stl';(packet/filename).write_bytes(binary)
    # Validate the actual float32 print copy, not only the intended transform.
    volume=0.;edges={}
    for j in range(n):
        t=struct.unpack_from('<12fH',binary,84+50*j)
        v=[tuple(round(q,5) for q in t[k:k+3]) for k in (3,6,9)]
        p0,p1,p2=v
        volume+=sum(p0[k]*(p1[(k+1)%3]*p2[(k+2)%3]-p1[(k+2)%3]*p2[(k+1)%3]) for k in range(3))/6
        for left,right in ((p0,p1),(p1,p2),(p2,p0)):
            edge=tuple(sorted((left,right)));edges[edge]=edges.get(edge,0)+1
    assert all(count==2 for count in edges.values()),filename
    assert abs(abs(volume)-source_volumes[part])<max(.01,source_volumes[part]*.0001),(part,volume)
    direction='flat playing/top face on bed' if part.startswith('white_') or part=='keeper' else 'cap side on bed; bed-only support under raised lever' if part=='black' else 'frame feet on bed, upright'
    manifest.append({'file':filename,'quantity':count,'part':part,'size_mm':[round(high[k]-low[k],3) for k in range(3)],
                     'orientation':direction,'closed_mesh':True,'volume_matches_assembly_STL':True,
                     'material':'PETG' if part.startswith('frame_') or part=='keeper' else 'PLA',
                     'wall_loops':4,'top_bottom_layers':5,
                     'infill_percent':25 if part.startswith('frame_') or part=='keeper' else 20,
                     'sha256':hashlib.sha256(binary).hexdigest()})
assert sum(x['quantity'] for x in manifest)==35
(packet/'print_manifest.json').write_text(json.dumps(manifest,indent=2),encoding='utf-8')
with (packet/'print_quantities.csv').open('w',newline='',encoding='utf-8-sig') as f:
    w=csv.writer(f);w.writerow(['文件','数量','备注']);w.writerows((x['file'],x['quantity'],x['orientation']) for x in manifest)

holes=[(43+66*i,y) for i in range(5) for y in (8,202)]
svg=['<svg xmlns="http://www.w3.org/2000/svg" width="420mm" height="297mm" viewBox="0 0 420 297">',
     '<style>text{font-family:Arial,"Microsoft YaHei",sans-serif;font-size:4px} .line{fill:none;stroke:#222;stroke-width:.25}</style>',
     '<text x="20" y="13">Piano25 v003 - WOOD ONLY - 350 x 212 x 6 mm - print at 100%, NO fit to page</text>',
     '<g transform="translate(20,25)"><rect class="line" width="350" height="212"/>',
     '<text x="140" y="7">FRONT / white key noses</text><text x="145" y="208">REAR / keeper</text>']
for i,(x,y) in enumerate(holes,1):
    svg += [f'<circle class="line" cx="{x}" cy="{y}" r="1.7"/>',
            f'<path class="line" d="M{x-3},{y} h6 M{x},{y-3} v6"/>',
            f'<text x="{x+4}" y="{y+2 if y==8 else y-3}">H{i}: ({x}, {y})</text>']
svg += ['</g><text x="20" y="249">Hole coordinates are mm from FRONT-LEFT corner; nominal diameter 3.4 mm.</text>',
        '<text x="20" y="256">Dry-align all five frames on the steel rod before tightening; use washers both sides of wood.</text>',
        '<path class="line" d="M20,270 h100 M20,267 v6 M120,267 v6"/>',
        '<text x="35" y="280">Measure this calibration bar: exactly 100 mm</text></svg>']
(packet/'wood_drilling_A3_1to1.svg').write_text('\n'.join(svg),encoding='utf-8')
with (packet/'wood_holes_mm.csv').open('w',newline='',encoding='utf-8-sig') as f:
    w=csv.writer(f);w.writerow(['孔号','前左角X_mm','前左角Y_mm','孔径_mm']);w.writerows((i,x,y,3.4) for i,(x,y) in enumerate(holes,1))

rows=[['压缩弹簧','OD6 L20 k0.49N/mm，UF6-20等效','25','另留备件；工作压缩量至少9mm，内径≥4.8mm'],
      ['钢轴','D3，长度329.5mm','1','端面去毛刺；直线度、端隙实测'],
      ['木底板','平整胶合板350×212×6mm','1','不是打印件；优先边角料，禁止翘曲'],
      ['压条螺钉','M3×16，头外径不大于5.5mm','10','配M3螺母；头部参考高3mm'],
      ['底架/木板螺钉','M3×12，同一头型','10','木板6mm版专用，换厚板须另核长度'],
      ['M3螺母','对边5.5，高2.4mm','20','压条槽内10颗，木板底部10颗'],
      ['M3平垫','内径3.2、外径7、厚0.5mm','110','弹簧端面50+白键调节30+压条10+木板两面20'],
      ['PCB固定螺钉','M3×6，轻载','20','不要沿用v002的M3×8，可能顶木板；未完成PCB'],
      ['软止挡','1mm自粘毛毡','按尺寸裁切','白键8×6mm×15，黑键6×6mm×10，尾部每段66×5mm×5'],
      ['脚垫','高度≥5mm','4~6','给下方螺母/螺钉留空间'],
      ['PCB','60×50×1.6mm，两处后缘开槽','5','仅布局包络；本包无Gerber，无触点电路'],
      ['3D打印件','琴键25+底架5+压条5','35','文件数量不是打印数量；详见print_quantities.csv']]
with (packet/'candidate_bom.csv').open('w',newline='',encoding='utf-8-sig') as f:
    w=csv.writer(f);w.writerow(['零件','规格','数量','备注']);w.writerows(rows)

mass=report['whole25_solid_PETG_upper_bound_g'];saved=report['whole25_solid_PETG_saved_vs_v002_g']
slice_text='本地切片重量尚未确认，不能用实心上限冒充代打用料。'
summaryfile=cad/'slice_reference'/'summary.json'
if summaryfile.exists():
    summary=json.loads(summaryfile.read_text(encoding='utf-8'))
    assert summary['status']=='SLICED_LOCAL_REFERENCE_ONLY' and summary['printed_pieces']==35
    sliced={x['part']:x for x in summary['parts']}
    assert set(sliced)==set(counts) and all(sliced[k]['quantity']==counts[k] for k in counts)
    groups={m:sum(x['single_piece_g']*x['quantity'] for x in sliced.values() if x['material']==m) for m in ('PLA','PETG')}
    with (packet/'local_slice_weight_reference.csv').open('w',newline='',encoding='utf-8-sig') as f:
        w=csv.writer(f);w.writerow(['零件','数量','材料','单件参考克重','小计克重','仅本地切片，不是称重'])
        w.writerows((k,x['quantity'],x['material'],round(x['single_piece_g'],3),round(x['quantity']*x['single_piece_g'],3),'A1/.4/.2/4walls/5top-bottom') for k,x in sliced.items())
    slice_text=f"本地Bambu Studio 02.08.02.61/A1参考切片合计 **{summary['total_g']:.2f}g**：琴键PLA约{groups['PLA']:.1f}g，底架/压条PETG约{groups['PETG']:.1f}g。含单件切片的支撑/裙边估算，不是商家批量拼盘或实物称重；无切片警告。按用户100元/kg口径仅重量约{summary['total_g']/10:.1f}元，未含最低起印费、材料/颜色差价、运费及其它物料。请商家以相同参数回传最终切片重量/报价。不要把本地参考G-code直接发给不同机型打印。"
readme=f'''# Piano25 v003｜给代打商家的机械制造候选包

这不是一块成品电子键盘。完整25键机械CAD已通过静止和30个运动姿态检查；未做实物打印、寿命、摩擦、木板平整度或触点验证。没有3D打印机的用户可一次询整套报价，但CAD检查不能保证首件零返工。本包不含PCB电路/Gerber，也不含FPGA固件。

## 打印清单

九种STL、共35件：15白键、10黑键、5底架、5压条。每个STL只含一个零件，**按文件名QTY/CSV数量复制**，不要每文件只打一件，也不要把整个总装当成一个打印件。STL单位毫米，已摆到建议打印方向并移到床面；这是打印副本，不能用于总装坐标复核。

木底板、轴、螺钉、弹簧、垫片、毛毡、PCB都不是打印件，所以不在STL清单中。木板采用平整350×212×6mm胶合板；木工钻孔用SVG/CSV，A3 100%打印，禁止自动缩放，先实测100mm校准线。手钻孔须准确定位，整体在轴上对齐后再紧固。

## 建议询价条件（不要直接按实心重量收费）

FDM/FFF，0.4mm喷嘴、0.2mm层高。白/黑键普通PLA，4道外壁、5层顶底、20%填充；键体同类保持同一参数。底架与压条可用PETG，4道外壁、5层顶底、25%填充；预算紧且仅室内轻载时可询同参数PLA价。不要树脂、木粉耗材或金属填充耗材。黑键已侧放，杠杆距床约2mm，需要床面支撑；其它件尽量不加支撑，压条倒放。支撑不许留在轴槽/导向接触面，取下后清毛刺，不得擅自改比例或放大孔槽。

底架最长212mm；3mm窄裙边后占约218mm，适用打印区至少220×220mm。商家如需更宽裙边，换更大打印床，不要缩小模型。主轴槽名义D3.4配D3钢轴，关键导向/螺母槽须保证尺寸；请商家说明实际尺寸能力（目标±0.15~0.2mm）、支撑去除方案及翘曲控制。无法承诺时先报价并反馈，不要擅自“修模型”。

全部打印件闭合实心体积按PETG 1.27g/cm³为 **{mass:.1f}g实心等效**，比v002少 **{saved:.1f}g**。这不是切片克重。生产前必须让商家回传材料分组克重、支撑/裙边克重、工时、最低起印费、运费。用户提供的100元/kg只是一家报价参照，不是全国通用价格。

{slice_text}

## 装配

1. 检查全部孔槽/支撑残留。先不用弹簧，把五块底架松装到木板，在D3钢轴上对齐后再紧固；接缝不能挤住跨缝黑键导向。
2. 放入后部十颗M3螺母，贴底部止挡和键尾毛毡。1mm毛毡只是候选，实际压缩量决定行程。
3. 每个下弹簧座放一片0.5mm平垫，15个白键各再叠两片调节垫。放同款OD6/L20弹簧，键底导向柱套一片上端平垫，键从上方落入轴槽和侧导向。
4. 每段盖压条，两颗M3×16固定。压条靠固定柱定位，禁止通过拧紧挤压琴键来调手感。
5. 底部贴≥5mm脚垫。逐键慢压/快压、相邻同时按、全键按下并检查回弹。卡键先查毛刺、轴线与间隙，不要加硬弹簧掩盖卡阻。
6. 弹簧向卖家确认刚度和工作压缩量；收到后测长/刚度/一致性。正常白键约9mm、黑键约7mm行程。此包无重锤机构，也不保证钢琴触感。

PCB仅预留五块带槽的60×50mm包络，柱顶Z=10，板厚1.6，元件暂按最高10mm。固定螺钉改为M3×6，不能沿用旧M3×8。板电路、双触点安装和测速仍待完成，不能把本机械包宣传为通电即用。
'''
(packet/'README_给代打商家.md').write_text(readme,encoding='utf-8')
with zipfile.ZipFile(cad/'Piano25_v003_制造询价包.zip','w',zipfile.ZIP_DEFLATED) as z:
    for file in sorted(packet.iterdir()):z.write(file,arcname=file.name)
print(json.dumps({'status':'PASS_MANUFACTURING_EXCHANGE_ONLY','unique_STLs':len(manifest),
                  'printed_piece_count':35,'solid_PETG_g':mass,'saved_g':saved,'zip':str(cad/'Piano25_v003_制造询价包.zip')},ensure_ascii=False))
