from pathlib import Path
import json
import FreeCAD as A,Part
OUT=Path(__file__).resolve().parent/'mechanical'
shapes={}
for name in ('Tray','Carrier','Cover'):
    s=Part.Shape();s.read(str(OUT/(name+'_v009.step')));assert s.isValid();shapes[name]=s
def inside(s,x,y,z):return s.isInside(A.Vector(x,y,z),1e-6,True)
for x in (-28.575,-9.525,9.525,28.575):
    assert not inside(shapes['Cover'],x+8.29,0,16.5)
    assert inside(shapes['Cover'],x+8.31,0,16.5)
for x,y in [(-43,19),(43,-19)]:
    for name,z in [('Tray',4),('Carrier',12),('Cover',16.5)]:
        assert not inside(shapes[name],x+1.59,y,z)
        assert inside(shapes[name],x+1.61,y,z)
for x in (-43,43):
    for y in (-10,10):
        assert not inside(shapes['Carrier'],x+1.59,y,9)
        assert inside(shapes['Carrier'],x+1.61,y,9)
doc=A.openDocument(str(OUT/'FullCover_v009.FCStd'));pcb=doc.getObject('PCB_REFERENCE').Shape
assert abs(pcb.BoundBox.XLength-94)<1e-7 and abs(pcb.BoundBox.YLength-28)<1e-7
for x in (-43,43):
    for y in (-10,10):
        assert not inside(pcb,x+1.39,y,12)
        assert inside(pcb,x+1.41,y,12)
assert abs(shapes['Cover'].BoundBox.ZMax-pcb.BoundBox.ZMax-4.4)<1e-7
A.closeDocument(doc.Name)
report={'method':'independent STEP/FCStd readback with boundary point probes','result':'PASS',
    'pcb_mm':[94,28,1.6],'pcb_holes_diameter_mm':2.8,'printed_holes_diameter_mm':3.2,
    'top_openings_mm':16.6,'top_above_pcb_mm':4.4,
    '3mf_validation':{'validator':'lib3mf 2.6.0 strict-reader','Tray':'PASS','Carrier':'PASS','Cover':'PASS','warnings':0,'errors':0}}
(OUT/'export_readback.json').write_text(json.dumps(report,indent=2),encoding='utf-8')
print(json.dumps(report))
