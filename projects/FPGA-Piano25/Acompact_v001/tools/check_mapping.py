"""Architecture model, not RTL or electrical validation."""
import json,csv,itertools,random
from pathlib import Path
R=Path(__file__).resolve().parents[1];O=R/'electrical';O.mkdir(exist_ok=True)
place=json.loads((R/'cad/switch_placement.json').read_text())
mapping=[dict(x,serial_index=16*x['module']+15-x['slot']) for x in place if x['populated']]
assert len(mapping)==25 and sorted(x['midi'] for x in mapping)==list(range(48,73))
assert len(set(x['serial_index'] for x in mapping))==25
def simulate(pressed):
 # Registers nearest to FPGA first; each is D0..D7. Model shifts toward D7.
 regs=[[1]*8 for _ in range(6)]
 for p in mapping:
  m,s=p['module'],p['slot'];chip=2*m+(1 if s<8 else 0)
  regs[chip][s if s<8 else s-8]=int(p['midi'] not in pressed)
 out=[]
 for _ in range(48):
  out.append(regs[0][7]);old=[x[:] for x in regs]
  regs=[[old[j+1][7] if j<5 else 1]+old[j][:7] for j in range(6)]
 return out
def decode(stream):return {x['midi'] for x in mapping if stream[x['serial_index']]==0}
cases=[set(),set(range(48,73))]+[{x} for x in range(48,73)]
cases.extend(map(set,itertools.combinations(range(48,73),2)))
rng=random.Random(20260929)
cases.extend({x for x in range(48,73) if rng.getrandbits(1)} for _ in range(200))
for c in cases:assert decode(simulate(c))==c
assert decode(simulate({48})[1:]+[1])!={48} # reject wrong first-clock convention
assert decode([1-x for x in simulate({48})])!={48} # reject wrong polarity
with (O/'key_map.csv').open('w',newline='',encoding='utf-8-sig') as f:
 w=csv.DictWriter(f,fieldnames=list(mapping[0]));w.writeheader();w.writerows(sorted(mapping,key=lambda x:x['midi']))
arch={'status':'DESIGN_CONNECTION_TABLE_NOT_ERC_NETLIST','vcc':3.3,'module_count':3,'boards_mm':[94.5,72],
 'register_mpn':'Nexperia 74HC165D,653','registers_per_module':2,'gpio_count':3,
 'connector_proposal':{'1':'3V3','2':'GND','3':'CLK','4':'LOAD_N','5':'DATA','6':'GND'},
 'pins':{'1':'PL','2':'CP','3':'D4','4':'D5','5':'D6','6':'D7','7':'Q7_N_UNUSED',
         '8':'GND','9':'Q7','10':'DS','11':'D0','12':'D1','13':'D2','14':'D3','15':'CE_TO_GND','16':'VCC'},
 'module_connections':['U1.Q7 -> U2.DS','U2.Q7 -> NEAR.DATA','FAR.DATA -> U1.DS',
 'U1.PL=U2.PL=LOAD_N','U1.CP=U2.CP=CLK','U1.CE=U2.CE=GND',
 'S0..S7 -> U1.D0..D7','S8..S9 -> U2.D0..D1','U2.D2..D7 -> VCC',
 'Each S input -> 10k pullup -> 3V3; populated switch -> GND',
 'Each U -> local 100nF VCC-GND; each board -> 1uF VCC-GND'],
 'chain':'M2_U1 -> M2_U2 -> M1_U1 -> M1_U2 -> M0_U1 -> M0_U2 -> FPGA',
 'end_condition':'M2 FAR.DATA pulled up 10k, FAR connector not required',
 'clock_hz_plan':100000,'frame_ms_plan':1,'debounce_frames_plan':8,
 'new_rtl_validated':False,'electrical_margins_validated':False,'pin_assignment_frozen':False}
(O/'architecture.json').write_text(json.dumps(arch,ensure_ascii=False,indent=2),encoding='utf8')
(O/'mapping_audit.json').write_text(json.dumps({'status':'PASS_ARCHITECTURE_MODEL_ONLY','cases':len(cases),
 'single_key_cases':25,'all_pairs':300,'random_cases':200,'negative_controls':2,
 'unused_slots_high':True,'not_rtl_simulation':True},indent=2),encoding='utf8')
print('PASS_SERIAL_ARCHITECTURE_MAPPING',len(cases),'cases; 2 negative controls')
