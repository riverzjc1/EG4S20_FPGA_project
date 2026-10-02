"""Measured native v3 assembly and poses. Proxies are not vendor CAD models."""
import asyncio,json,math,sys
from pathlib import Path
from datetime import timedelta
from mcp import ClientSession,StdioServerParameters
from mcp.client.stdio import stdio_client

ROOT=Path('E:/FPGA_CAD/Piano25_system_v3')
FULL='full' in sys.argv
CENTERS=[(11,22),(33,22),(55,22),(11,48),(33,48)]
BLACKS=[[22,44],[22,44],[0,44],[0,44],[0,22]]

async def main():
 log=[]; instances=[]; stems=[]
 async with stdio_client(StdioServerParameters(command=sys.executable,args=[str(Path(__file__).with_name('solidworks_v3_server.py'))])) as (r,w):
  async with ClientSession(r,w,read_timeout_seconds=timedelta(seconds=55)) as s:
   await s.initialize()
   async def call(tool,**args):
    reply=await s.call_tool(tool,args)
    data=json.loads(next(x.text for x in reply.content if x.type=='text'))
    log.append({'tool':tool,'args':args,'result':data})
    (ROOT/('full-assembly-log.json' if FULL else 'module-assembly-log.json')).write_text(json.dumps(log,indent=2),encoding='utf-8')
    if reply.isError or data.get('ok') is False:raise RuntimeError((tool,data))
    return data
   async def add(part,x,y,z,key=None):
    data=await call('insert_component',path=str(ROOT/(part+'.sldprt')),x_mm=x,y_mm=y,z_mm=z,fixed=True)
    if key is not None:instances.append(dict(name=data['component']['name'],x=x,z=z,kind=key))
    if part=='stem_proxy':stems.append(dict(name=data['component']['name'],x=x,y=y,z=z))
   await call('new_assembly')
   if FULL and (ROOT/'base_reference.sldprt').exists():await add('base_reference',0,0,-3)
   for m in range(5 if FULL else 1):
    dx=66*m
    await add('module_frame_r2',dx,0,10.1)
    await add('pcb_proxy',dx,0,5)
    if (ROOT/'header_proxy.sldprt').exists():
     await add('header_proxy',dx+55.00116,61.00064,6.6)
     await add('plug_proxy',dx+55.00116,61.00064,15.1)
     for x in (8,20,32,44,56):await add('resistor_proxy',dx+x,8,6.8)
     for x,y in ((11,35),(33,35),(55,35),(11,59),(33,59)):await add('diode_proxy',dx+x,y,7.1)
     for x,y in ((3.5,3.5),(62.5,3.5),(3.5,66.5),(62.5,66.5)):await add('lower_spacer',dx+x,y,0)
    if (ROOT/'white_keeper.sldprt').exists():await add('white_keeper',dx,0,31.4)
    if (ROOT/'black_keeper.sldprt').exists():await add('black_keeper',dx,0,37.4)
    for k,(x,y) in enumerate(CENTERS):
     await add('switch_housing_proxy',dx+x,y,6.6)
     await add('stem_proxy',dx+x,y,17.8)
     if k<3:await add('white_short',dx+x,0,26.6,'white')
     else:await add('black_right' if BLACKS[m][k-3]-x>0 else 'black_left',dx+x,0,32.6,'black')
   result={'physical_tested':False,'switch_models':'dimension-envelope proxies, not vendor STEP','poses':{}}
   for pose in ['rest','pressed','white_only','black_only','alternating']:
    press=pose!='rest'
    transforms=[]
    for key_index,key in enumerate(instances):
     pivot=42 if key['kind']=='white' else 70
     b=20 if key['kind']=='white' else 22
     d=6.5 if key['kind']=='white' else 12.5
     q=0
     key_pressed=press and (pose=='pressed' or pose=='white_only' and key['kind']=='white' or pose=='black_only' and key['kind']=='black' or pose=='alternating' and key_index%2==0)
     if key_pressed:
      lo,hi=0,.3
      for _ in range(50):
       mid=(lo+hi)/2
       # First contact at the front edge of each positive stop; keep 0.01 mm
       # before contact to distinguish mesh/COM tolerance from penetration.
       stop_arm,stop_gap=(40,4.99) if key['kind']=='white' else (13.5,1.49)
       if stop_arm*math.tan(mid)+1.5*(1/math.cos(mid)-1)<stop_gap:lo=mid
       else:hi=mid
      q=(lo+hi)/2
     transforms.append(dict(name=key['name'],x_mm=key['x'],y_mm=pivot*(1-math.cos(q))+1.5*math.sin(q),z_mm=key['z']-pivot*math.sin(q)+1.5*(1-math.cos(q)),rx_deg=math.degrees(q)))
    # Flat stem top first touches the front edge of the tilted shoe.
    # Do not count the unsprung rest stem as a solid obstacle in pressed poses.
    for i,stem in enumerate(stems):
     q=math.radians(transforms[i]['rx_deg'])
     b=20 if instances[i]['kind']=='white' else 22
     d=6.5 if instances[i]['kind']=='white' else 12.5
     compression=b*math.sin(q)-d*(1-math.cos(q))+(b*(1-math.cos(q))+d*math.sin(q)+2)*math.tan(q)
     assert compression < 3.3
     transforms.append(dict(name=stem['name'],x_mm=stem['x'],y_mm=stem['y'],z_mm=stem['z']-compression))
    await call('set_component_transforms',transforms=transforms)
    await call('rebuild')
    result['poses'][pose]=await call('check_interference')
    result.setdefault('travel',{})[pose]=[{'kind':k['kind'],'angle_deg':t['rx_deg'],'stem_compression_mm':st['z']-tr['z_mm']} for k,t,st,tr in zip(instances,transforms[:len(instances)],stems,transforms[len(instances):])]
    print(pose,json.dumps(result['poses'][pose]),flush=True)
    if not press:
     await call('save_assembly',path=str(ROOT/('piano25_rest.sldasm' if FULL else 'module_rest.sldasm')))
     await call('export',path=str(ROOT/('piano25_rest.step' if FULL else 'module_rest.step')),file_format='step')
   result['bounding_box']=await call('get_assembly_bounding_box')
   (ROOT/('full-assembly-audit.json' if FULL else 'module-assembly-audit.json')).write_text(json.dumps(result,indent=2),encoding='utf-8')
   # Restore the saved rest pose; close only our own assembly.
   await call('set_component_transforms',transforms=[dict(name=k['name'],x_mm=k['x'],y_mm=0,z_mm=k['z']) for k in instances]+[dict(name=k['name'],x_mm=k['x'],y_mm=k['y'],z_mm=k['z']) for k in stems])
   await call('rebuild')
   await call('close_part')

if __name__=='__main__':asyncio.run(main())
