"""Check the modular boundary black key and simple M3 hardware envelopes."""
import argparse,asyncio,json,math
from pathlib import Path
from mcp import ClientSession,StdioServerParameters
from mcp.client.stdio import stdio_client
p=argparse.ArgumentParser();p.add_argument('--server',required=True);p.add_argument('--cad',default='E:/FPGA_CAD/Piano25_v002')
a=p.parse_args();out=Path(a.cad);events=[];keys=[]
def rect(x0,y0,x1,y1,z=0):return [[x0,y0,z],[x1,y0,z],[x1,y1,z],[x0,y1,z]]
async def main():
 async with stdio_client(StdioServerParameters(command=a.server,args=[])) as (r,w):
  async with ClientSession(r,w) as s:
   await s.initialize()
   async def call(tool,**kw):
    rep=await s.call_tool(tool,kw);d=json.loads(next(c.text for c in rep.content if c.type=='text'))
    events.append({'tool':tool,'arguments':kw,'result':d})
    (out/'seam-mcp-log.json').write_text(json.dumps(events,indent=2),encoding='utf-8')
    if d.get('ok') is False:raise RuntimeError(str(d))
    print(tool,'OK',flush=True);return d
   async def finish(name):
    await call('rebuild');await call('save_part',path=str(out/f'{name}.sldprt'))
    for ext in ('step','stl'):await call('export',path=str(out/f'{name}.{ext}'),file_format=ext)
    await call('close_part')
   # Smooth hardware envelopes: threads ignored, dimensions/assembly access checked.
   # Leave one assembly window, releasing the preceding verification assembly first.
   if (out/'trial5_mechanism.sldasm').exists():
    await call('open_assembly',path=str(out/'trial5_mechanism.sldasm'))
    await call('close_part')
   await call('new_part');await call('add_disc',diameter_mm=3,thickness_mm=16,name='M3x16ShankEnvelope')
   await call('add_extruded_profile_on_face',points_mm=[[2.75*math.cos(i*math.pi/8),2.75*math.sin(i*math.pi/8),16] for i in range(16)],face='+z',depth_mm=3,name='HeadEnvelope')
   await finish('bolt_m3x16_envelope')
   await call('new_part');radius=5.5/math.sqrt(3)
   await call('add_extruded_profile',points_mm=[[radius*math.cos(math.pi/6+i*math.pi/3),radius*math.sin(math.pi/6+i*math.pi/3)] for i in range(6)],depth_mm=2.4,name='NutEnvelope')
   await call('add_hole_on_face',diameter_mm=3.2,face='+z',x_mm=0,y_mm=0,z_mm=2.4,name='ThreadEnvelope')
   await finish('nut_m3_envelope')
   await call('new_part');await call('add_extruded_profile',points_mm=[v[:2] for v in rect(-10,-8,142,204)],depth_mm=6,name='Backing')
   for x in (33,99):
    for y in (0,194):await call('add_hole_on_face',diameter_mm=3.4,face='+z',x_mm=x,y_mm=y,z_mm=6,name='Mount')
   await finish('backing_seam')
   async def ins(part,x=0,y=0,z=0):
    d=await call('insert_component',path=str(out/f'{part}.sldprt'),x_mm=x,y_mm=y,z_mm=z,fixed=True)
    return d['component']['name']
   await call('new_assembly');await ins('backing_seam',z=-6)
   for start in (0,66):
    await ins('frame_common',x=start);await ins('keeper',x=start,z=48)
    await ins('rod66',x=start,y=160,z=35);await ins('pcb_envelope',x=start+3,y=56,z=10)
    await ins('tail_felt',x=start,z=34)
    for x in (start+8,start+58):
     await ins('washer',x=x,y=194,z=52)
     await ins('bolt_m3x16_envelope',x=x,y=194,z=36.5)
     await ins('nut_m3_envelope',x=x,y=194,z=40.6)
    for y in (0,194):
     await ins('washer',x=start+33,y=y,z=6)
     await ins('bolt_m3x16_envelope',x=start+33,y=y,z=-9.5)
     await ins('washer',x=start+33,y=y,z=-6.5)
     await ins('nut_m3_envelope',x=start+33,y=y,z=-8.9)
   for part,x,black in [('white_LR',55,False),('black',66,True),('white_L',77,False)]:
    name=await ins(part,x=x,z=35);keys.append((name,x,black))
    await ins('black_felt' if black else 'white_felt',x=x,z=27.1 if black else 25)
   cases=[]
   def classify_interferences(result):
    expected=[];unexpected=[]
    for item in result.get('interferences',[]):
     names=item.get('components',[])
     key_felt=(len(names)==2 and
               ((names[0].startswith('black-') and names[1].startswith('black_felt-')) or
                (names[1].startswith('black-') and names[0].startswith('black_felt-')) or
                (names[0].startswith('white_') and names[1].startswith('white_felt-')) or
                (names[1].startswith('white_') and names[0].startswith('white_felt-'))))
     if key_felt and item.get('volume_mm3',1e9)<=0.05:expected.append(item)
     else:unexpected.append(item)
    return expected,unexpected
   async def pose(fracs,hard=False):
    for (name,x,black),f in zip(keys,fracs):
     if hard:theta=math.asin((7.9 if black else 10)/ (65 if black else 145))*f
     else:
      lo,hi=0,.3;rf=65 if black else 145;zf=20 if black else 8;drop=7 if black else 9
      for _ in range(50):
       q=(lo+hi)/2
       if rf*math.sin(q)+zf*(1-math.cos(q))<drop:lo=q
       else:hi=q
      theta=(lo+hi)/2*f
     await call('set_component_transform',name=name,x_mm=x,y_mm=160*(1-math.cos(theta)),z_mm=35-160*math.sin(theta),rx_deg=math.degrees(theta))
   for label,fracs in [('rest',[0,0,0]),('boundary_black_only',[0,1,0]),('white_neighbors',[1,0,1]),('all_down',[1,1,1]),('all_half',[.5,.5,.5])]:
    await pose(fracs);await call('rebuild');d=await call('check_interference')
    expected,unexpected=classify_interferences(d)
    cases.append({'case':label,'native_count':d.get('count',len(expected)+len(unexpected)),
                  'expected_compliant_contacts':expected,'unexpected_count':len(unexpected),
                  'unexpected_interferences':unexpected})
    await call('close_inactive_documents')
   await pose([0,0,0]);await call('rebuild')
   await call('save_assembly',path=str(out/'seam3_validation.sldasm'))
   await call('export',path=str(out/'seam3_validation.step'),file_format='step')
   await call('close_inactive_documents')
   (out/'seam-native-checks.json').write_text(json.dumps(cases,indent=2))
   if any(c['unexpected_count'] for c in cases):raise RuntimeError('Native seam/hardware interference')
   print('PASS: 5 modular seam cases with M3 hardware envelopes',flush=True)
asyncio.run(main())
