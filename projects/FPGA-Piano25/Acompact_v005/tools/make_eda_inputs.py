"""Generate reviewable v005 schematic/netlist and PCB placement candidates.

Only intended as input to a native EDA project. Does not create Gerbers or DRC.
KW10 terminal order and JST-XH exact footprint must be verified against parts.
"""
import csv
import json
from pathlib import Path

root = Path(__file__).resolve().parents[1]
electrical = root / 'electrical'
pcb = root / 'pcb'
pcb.mkdir(exist_ok=True)
netlist = []

def connect(ref, pin, net):
    netlist.append((ref, str(pin), net))

for ref in ('J1', 'J2'):
    for pin, net in ((1, '3V3'), (2, 'GND'), (3, 'CLK'),
                     (4, 'LOAD_N'), (6, 'GND')):
        connect(ref, pin, net)
connect('J1', 5, 'SER_OUT')
connect('J2', 5, 'SER_IN')

u1 = {1: 'LOAD_N', 2: 'CLK', 3: 'B1', 4: 'B2', 5: '3V3',
      6: '3V3', 7: 'NC', 8: 'GND', 9: 'SER_OUT', 10: 'SER_IN',
      11: 'W0', 12: 'W1', 13: 'W2', 14: 'B0', 15: 'GND', 16: '3V3'}
for pin, net in u1.items():
    connect('U1', pin, net)

for i, name in enumerate(('W0', 'W1', 'W2', 'B0', 'B1', 'B2'), start=1):
    connect(f'SW_{name}', 'COM', 'GND')
    connect(f'SW_{name}', 'NO', name)
    connect(f'SW_{name}', 'NC', 'NC')
    connect(f'R{i}', 1, name)
    connect(f'R{i}', 2, '3V3')
connect('R7', 1, 'SER_IN')
connect('R7', 2, '3V3')
for ref in ('C1', 'C2'):
    connect(ref, 1, '3V3')
    connect(ref, 2, 'GND')

with (electrical / 'module_netlist.csv').open('w', encoding='utf-8-sig', newline='') as f:
    w = csv.writer(f)
    w.writerow(['reference', 'pin', 'net'])
    w.writerows(netlist)

placements = [
    {'ref': f'SW_W{i}', 'center_mm': [10.5 + 19*i, 24],
     'body_mm': [5.8, 12.8], 'type': 'KW10-Z2P candidate'} for i in range(3)
]
placements += [
    {'ref': f'SW_B{i}', 'center_mm': [x, 54], 'body_mm': [5.8, 12.8],
     'type': 'KW10-Z2P candidate'} for i, x in enumerate((4, 20, 39))
]
placements += [
    {'ref': f'R{i}', 'center_mm': [6+9*(i-1), 38.5], 'body_mm': [4.0, 2.0],
     'type': '10k axial THT, 7.5mm lead spacing candidate'} for i in range(1, 7)
]
placements += [
    {'ref': 'R7', 'center_mm': [29.5, 44.0], 'body_mm': [4.0, 2.0],
     'type': '10k axial THT, 7.5mm lead spacing candidate'},
    {'ref': 'C1', 'center_mm': [29.5, 63.0], 'body_mm': [5.0, 3.0],
     'type': '100nF THT, 2.5mm lead spacing candidate'},
    {'ref': 'C2', 'center_mm': [29.5, 55.0], 'body_mm': [5.0, 3.0],
     'type': '100nF THT optional DNP, footprint subject to verification'},
    {'ref': 'U1', 'center_mm': [29.5, 76.0], 'body_mm': [9.4, 19.3],
     'type': 'SN74HC165N DIP-16 socket'},
    {'ref': 'J1', 'center_mm': [11.0, 76.0], 'body_mm': [17.4, 11.5],
     'type': 'JST S6B-XH-A right-angle THT'},
    {'ref': 'J2', 'center_mm': [47.0, 76.0], 'body_mm': [17.4, 11.5],
     'type': 'JST S6B-XH-A right-angle THT'},
]

board = {'width_mm': 57, 'height_mm': 90, 'thickness_mm': 1.6,
         'mount_holes_mm': [[4, 4], [53, 4], [4, 65], [53, 65]],
         'placements': placements,
         'status': 'candidate_geometry; terminal footprints and connector mated envelope unverified'}
(pcb / 'placement_candidate.json').write_text(
    json.dumps(board, ensure_ascii=False, indent=2), encoding='utf-8')

for row in placements:
    x, y = row['center_mm']
    w, h = row['body_mm']
    assert x-w/2 >= 0 and x+w/2 <= 57 and y-h/2 >= 0 and y+h/2 <= 90, row
assert len(netlist) == 16 + 12 + 18 + 14 + 4
print('PASS_EDA_INPUTS', len(netlist), 'pins', len(placements), 'components')
