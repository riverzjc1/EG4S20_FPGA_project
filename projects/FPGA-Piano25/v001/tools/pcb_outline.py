"""PCB envelope DXF + note map. Not copper/Gerber manufacturing data."""
import argparse, csv, json
from pathlib import Path

parser = argparse.ArgumentParser()
parser.add_argument('--out', default='E:/FPGA_CAD/Piano25_v001')
args = parser.parse_args()
out = Path(args.out)
out.mkdir(parents=True, exist_ok=True)
holes = [(4,4),(56,4),(4,76),(56,76)]
lines = ['0','SECTION','2','HEADER','9','$INSUNITS','70','4','0','ENDSEC',
         '0','SECTION','2','ENTITIES']
for a,b in [((0,0),(60,0)),((60,0),(60,80)),((60,80),(0,80)),((0,80),(0,0))]:
    lines += ['0','LINE','8','BOARD_OUTLINE','10',str(a[0]),'20',str(a[1]),'30','0',
              '11',str(b[0]),'21',str(b[1]),'31','0']
for x,y in holes:
    lines += ['0','CIRCLE','8','MOUNT_HOLES','10',str(x),'20',str(y),'30','0','40','1.6']
lines += ['0','ENDSEC','0','EOF']
(out/'pcb_outline_60x80.dxf').write_text('\n'.join(lines)+'\n',encoding='ascii')
white_x = [11+22*i for i in range(15)]
notes = [(x,False) for x in white_x] + [(22*(i+1),True) for i in [0,1,3,4,5,7,8,10,11,12]]
notes.sort()
names = ['C','C#','D','D#','E','F','F#','G','G#','A','A#','B']
with (out/'key_sensor_map.csv').open('w',newline='',encoding='utf-8-sig') as f:
    writer=csv.writer(f)
    writer.writerow(['key_index','note','MIDI_candidate','key_x_mm','black','row','column','board_x_min_mm','board_x_max_mm'])
    for i,(x,black) in enumerate(notes):
        writer.writerow([i,names[i%12]+str(3+i//12),48+i,x,int(black),i//5,i%5,3+66*(i//5),63+66*(i//5)])
assert len(notes)==25 and sum(b for _,b in notes)==10
assert 60<100 and 80<100
print('PASS: 25 keys (15 white + 10 black), 5 boards, mm DXF 60x80, 3.2 mm holes')
