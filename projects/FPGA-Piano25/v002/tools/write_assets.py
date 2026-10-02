"""BOM and PCB envelope exchange file; no copper/production Gerbers."""
import argparse,csv
from pathlib import Path
p=argparse.ArgumentParser();p.add_argument('--out',default='E:/FPGA_CAD/Piano25_v002');a=p.parse_args()
out=Path(a.out);out.mkdir(parents=True,exist_ok=True)
entities=['0','SECTION','2','HEADER','9','$INSUNITS','70','4','0','ENDSEC','0','SECTION','2','ENTITIES']
outline=[(0,0),(60,0),(60,50),(44.4,50),(44.4,37.6),(37.6,37.6),(37.6,50),
         (22.4,50),(22.4,37.6),(15.6,37.6),(15.6,50),(0,50)]
for p,q in zip(outline,outline[1:]+outline[:1]):
 entities+=['0','LINE','8','OUTLINE','10',str(p[0]),'20',str(p[1]),'30','0','11',str(q[0]),'21',str(q[1]),'31','0']
for x,y in ((4,4),(56,4),(4,46),(56,46)):
 entities+=['0','CIRCLE','8','MOUNT_HOLES','10',str(x),'20',str(y),'30','0','40','1.6']
entities+=['0','ENDSEC','0','EOF'];(out/'pcb_outline_60x50.dxf').write_text('\n'.join(entities)+'\n',encoding='ascii')
rows=[['压缩弹簧','OD6 L20 k0.49 N/mm, UF6-20等效','5','25+备件','必须测刚度/工作行程；未采购'],
 ['钢轴','D3，去毛刺','66mm×1','330mm×1','实测直线度与挡墙间距'],
 ['压条/底座螺钉','M3×16，同一头型','4','20','配M3螺母及平垫'],
 ['M3螺母','AF5.5 高2.4','4','20','槽宽5.9 高3.0须打印试装'],
 ['PCB轻载螺钉','M3×8','4','20','导孔2.6mm，先试片，不用于承力'],
 ['弹簧端面平垫','M3 ID3.2 OD7 t0.5','10','50','上下各一片'],
 ['白键初始调节平垫','同上 t0.5','6','30','每白键额外两片，按实测调'],
 ['螺栓平垫','同上','6','30','背板连接两面各一，压条头下一片'],
 ['背板','平整厚6mm','86×212mm','350×212mm','模型未验证板材刚度'],
 ['脚垫','至少5mm高','4','4~6','给下方螺栓与螺母留空间'],
 ['软止挡','1mm毛毡/软垫','按试装键裁切','按25键裁切','实测压缩量与动作一致性']]
with (out/'candidate-bom.csv').open('w',newline='',encoding='utf-8-sig') as f:
 w=csv.writer(f);w.writerow(['零件','候选规格','五键试装','25键参考','状态/备注']);w.writerows(rows)
print('PASS: mm DXF 60x50 and candidate BOM generated (not production PCB)')
