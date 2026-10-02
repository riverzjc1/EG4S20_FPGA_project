"""Isolated native SolidWorks system-v2 modifications; no baseline overwrite.

Switch housing is a conservative envelope, not an exact manufacturer STEP.
Datum from Han drawing: PCB seating face to free actuator top = 11.00 mm.
Bottom shoe chamfers permit sliding contact; front flat edge drives actuator.
"""
import argparse
import asyncio
import hashlib
import json
import math
import shutil
import struct
import sys
from pathlib import Path
from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

p = argparse.ArgumentParser()
p.add_argument('--server', required=True)
p.add_argument('--out', default='E:/FPGA_CAD/Piano25_system_v2')
p.add_argument('--source', default='E:/FPGA_CAD/Piano25_v003')
p.add_argument('--stage', choices=['keys', 'frame', 'board', 'assembly'], required=True)
p.add_argument('--rest-only', action='store_true', help='Save a static screening assembly; do not claim motion acceptance.')
a = p.parse_args()
out, source = Path(a.out).resolve(), Path(a.source).resolve()
assert out != source and out.name == 'Piano25_system_v2'
out.mkdir(parents=True, exist_ok=True)
events = []
foot_depth = 12.6
preload = .2

def xy(x0,y0,x1,y1):
    return [[x0,y0],[x1,y0],[x1,y1],[x0,y1]]

def xyz(x0,y0,x1,y1,z):
    return [[x,y,z] for x,y in xy(x0,y0,x1,y1)]

def yz(y0,z0,y1,z1):
    return [[0,y0,z0],[0,y1,z0],[0,y1,z1],[0,y0,z1]]

def q_down(black):
    r = 160 - ((105 if black else 25) - 2.5)
    lo,hi = 0,.1
    for _ in range(70):
        q=(lo+hi)/2
        c=preload+r*math.sin(q)-foot_depth*(1-math.cos(q))
        if c<2.7:lo=q
        else:hi=q
    return (lo+hi)/2

def compression(black,q):
    return preload+(160-((105 if black else 25)-2.5))*math.sin(q)-foot_depth*(1-math.cos(q))

def real_part_hashes(directory):
    # SolidWorks creates/deletes ~$*.sldprt lock files as documents open/close.
    # They are session state, not baseline CAD assets. Windows names are case-insensitive.
    return {f.name.lower():hashlib.sha256(f.read_bytes()).hexdigest()
            for f in directory.glob('*.sldprt') if not f.name.startswith('~$')}

async def main():
    before=real_part_hashes(source)
    adapter=Path(__file__).with_name('solidworks_isolated_server.py').resolve()
    async with stdio_client(StdioServerParameters(command=sys.executable,args=[str(adapter)])) as (r,w):
      async with ClientSession(r,w) as s:
        await s.initialize()
        async def call(tool_name,**kw):
            reply=await s.call_tool(tool_name,kw)
            data=json.loads(next(c.text for c in reply.content if c.type=='text'))
            events.append({'tool':tool_name,'arguments':kw,'result':data})
            (out/f'{a.stage}-native-log.json').write_text(json.dumps(events,indent=2),encoding='utf-8')
            if reply.isError or data.get('ok') is False:raise RuntimeError(f'{tool_name}: {data}')
            return data
        async def finish(name):
            await call('rebuild')
            native=(await call('get_bounding_box'))['bounding_box_mm']
            await call('save_part',path=str(out/f'{name}.sldprt'))
            for ext in ('step','stl'):
                await call('export',path=str(out/f'{name}.{ext}'),file_format=ext)
            raw=(out/f'{name}.stl').read_bytes(); n=struct.unpack_from('<I',raw,80)[0]
            pts=[struct.unpack_from('<3f',raw,84+50*i+12+12*j) for i in range(n) for j in range(3)]
            low=[min(v[j] for v in pts) for j in range(3)]
            high=[max(v[j] for v in pts) for j in range(3)]
            assert all(abs(u-v)<.025 for u,v in zip(low,native['min_mm'])),name
            assert all(abs(u-v)<.025 for u,v in zip(high,native['max_mm'])),name
            check={'native':native,'stl_min':low,'stl_max':high,'origin_pass':True}
            (out/f'{name}-origin.json').write_text(json.dumps(check,indent=2),encoding='utf-8')
            await call('close_part')
            print('NATIVE_PART_AND_EXPORT',name,flush=True)
        async def grow(points,z,height,name,face='+z'):
            await call('add_extruded_profile_on_face',points_mm=[[x,y,z] for x,y in points],face=face,depth_mm=height,name=name)
        async def cut_side(y0,z0,y1,z1,name,xface=66):
            await call('cut_profile_on_face',points_mm=[[xface,y0,z0],[xface,y1,z0],[xface,y1,z1],[xface,y0,z1]],face='+x',name=name)
        if a.stage=='keys':
            status=await call('get_status')
            # get_status does not bind an active part to this fresh MCP session.
            # Leave unrelated/probe documents alone; open_part binds our copy.
            for name in ('white_L','white_R','white_LR','white_end','black'):
                target=name+'_v2'
                if (out/f'{target}-origin.json').exists():continue
                if (out/f'{target}.sldprt').exists():
                    await call('open_part',path=str(out/f'{target}.sldprt'))
                    await call('close_part')
                await call('new_part')
                black=name=='black'; y=105 if black else 25
                if black:
                    r=3.75
                    await call('add_extruded_profile',points_mm=xy(-3.75,85,3.75,185),depth_mm=8,name='Lever')
                    await grow(xy(-5.75,85,5.75,145),8,12,'PianoLookingBlackCap')
                else:
                    left=name in ('white_L','white_LR'); right=name in ('white_R','white_LR')
                    l=-4.75 if left else -10.75; r=4.75 if right else 10.75
                    ps=[[-10.75,0],[10.75,0],[10.75,82],[r,82],[r,185],[l,185],[l,82],[-10.75,82]]
                    ps=[v for i,v in enumerate(ps) if i==0 or v!=ps[i-1]]
                    await call('add_extruded_profile',points_mm=ps,depth_mm=8,name='PianoLookingWhiteLever')
                await call('add_hole_on_face',diameter_mm=3.4,face='+x',x_mm=r,y_mm=160,z_mm=0,name='OpenPivotSaddle')
                await grow(xy(-3,120,3,130) if black else xy(-4,36,4,46),0,15,'GuideTab',face='-z')
                await grow(xy(-3,y-3,3,y+3),0,foot_depth,'SwitchSlidingShoe',face='-z')
                for side in (-1,1):
                    e=y+side*3; inner=e-side*.5
                    tri=[[3,e,-foot_depth],[3,inner,-foot_depth],[3,e,-foot_depth+.5]]
                    await call('cut_profile_on_face',points_mm=tri,face='+x',name='ShoeEdgeRelief')
                await finish(target)
        elif a.stage=='frame':
            name='frame_common_v2'
            if not (out/f'{name}-origin.json').exists():
                if (out/f'{name}.sldprt').exists():
                    await call('open_part',path=str(out/f'{name}.sldprt'))
                    await call('close_part')
                await call('open_part',path=str(source/'frame_common_wood.sldprt'))
                await call('save_part',path=str(out/f'{name}.sldprt'))
                await cut_side(14,6,33,30,'RemoveLongTravelWhiteStops')
                await cut_side(50,6,110,30,'RemoveOldPCBPostsAndBlackStops')
                # This deliberately shortens black guides to Y121..131 (10 mm).
                await cut_side(111,6,121,26,'RemoveWhiteSpringCups')
                await cut_side(135,6,145,26,'RemoveBlackSpringCups')
                # Each rail bears directly on the Z4 wood face. First connect at
                # an existing edge, then fill the open-bottom window down to wood.
                for i,(y0,y1) in enumerate(((16,20),(31.6,34),(96,100),(111.6,114),(53,57))):
                    await grow(xy(0,y0,66,y1),6,4,f'PCBSupportRail_{i}')
                    # Only two rails bridge an old open-bottom window. Else
                    # the existing Z4..6 floor already bears on the wood.
                    if i in (1,4):
                        xmin,xmax=(10,56) if i==1 else (13,53)
                        await grow(xy(xmin,y0,xmax,y1),6,2,f'RailWoodFoot_{i}',face='-z')
                for x in (11,33,55):
                    top=35-(160-53)*math.tan(q_down(False))
                    await grow(xy(x-4,53,x+4,57),10,top-10,'V2WhiteHardStop')
                # Boundary stops are divided at the module seam, as in v003.
                for x in (0,22,44,66):
                    top=35-(160-138)*math.tan(q_down(True))
                    await grow(xy(max(0,x-3),138,min(66,x+3),142),6,top-6,'V2BlackHardStop')
                for x in (8,58):
                    await grow(xy(x-4,74,x+4,82),6,4,'PCBCaptiveNutPost')
                    await call('add_hole_on_face',diameter_mm=3.2,face='+z',x_mm=x,y_mm=78,z_mm=10,name='PCBScrewClearance')
                    radius=3.55
                    hexagon=[[x+radius*math.cos(math.pi/6+i*math.pi/3),78+radius*math.sin(math.pi/6+i*math.pi/3),10] for i in range(6)]
                    await call('cut_profile_on_face',points_mm=hexagon,face='+z',depth_mm=2.8,name='CaptiveM3NutPocket')
                await finish(name)
            for suffix,side,x in (('first','-x',0),('last','+x',66)):
                target=f'frame_{suffix}_v2'
                if (out/f'{target}-origin.json').exists():continue
                await call('open_part',path=str(out/f'{name}.sldprt'))
                await call('save_part',path=str(out/f'{target}.sldprt'))
                await call('add_extruded_profile_on_face',face=side,depth_mm=3,name='RodEndWall',points_mm=[[x,158.8,6],[x,161.2,6],[x,161.2,38],[x,158.8,38]])
                await finish(target)
        elif a.stage=='board':
            name='pcb_system_v2_envelope'
            if not (out/f'{name}-origin.json').exists():
                await call('new_part')
                await call('add_extruded_profile',points_mm=xy(0,15,330,115),depth_mm=1.6,name='Piano25SingleContactPCB')
                for x in range(11,330,22):
                    for y0,y1,hx in ((34.5,47.5,7),(52.5,57.5,4.5)):
                        await call('cut_profile',points_mm=xy(x-hx,y0,x+hx,y1),name='GuideOrStopClearance')
                for start in range(0,330,66):
                    for x in (start+8,start+58):
                        await call('add_hole_on_face',diameter_mm=3.2,face='+z',x_mm=x,y_mm=78,z_mm=1.6,name='Mount')
                await finish(name)
            for name,points,depth in (
                ('han_switch_housing_envelope',xy(-7.9,-7.9,7.9,7.9),7),
                ('han_switch_actuator_envelope',xy(-3.6,-2.75,3.6,2.75),.8)):
                if (out/f'{name}-origin.json').exists():continue
                await call('new_part');await call('add_extruded_profile',points_mm=points,depth_mm=depth,name='EnvelopeNotManufacturerSTEP')
                await finish(name)
            name='bolt_m3x6_envelope'
            if not (out/f'{name}-origin.json').exists():
                await call('new_part')
                await call('add_disc',diameter_mm=3,thickness_mm=6,name='M3x6ShankEnvelope')
                await call('add_boss_on_face',diameter_mm=5.5,face='+z',x_mm=0,y_mm=0,z_mm=6,height_mm=3,name='HeadEnvelope')
                await finish(name)
        else:
            comps=[];keys=json.loads((source/'keys.json').read_text())
            # Retained items have no edited geometry; copies isolate assembly refs.
            names={c['part'] for c in json.loads((source/'components.json').read_text()) if c['role'] in ('wood','metal') or c['part'] in ('keeper','tail_felt')}
            for name in names:
                for ext in ('sldprt','step','stl'):
                    shutil.copy2(source/f'{name}.{ext}',out/f'{name}.{ext}')
            await call('new_assembly')
            async def insert(part,x=0,y=0,z=0,role='fixed',**meta):
                rep=await call('insert_component',path=str(out/f'{part}.sldprt'),x_mm=x,y_mm=y,z_mm=z,fixed=True)
                c={'part':part,'x':x,'y':y,'z':z,'role':role,'name':rep['component']['name'],**meta};comps.append(c)
                if len(comps)%10==0:print('ASSEMBLY_COMPONENTS',len(comps),flush=True)
                return c
            old=json.loads((source/'components.json').read_text())
            for c in old:
                if c['role'] in ('wood','metal') and c['part']!='washer' or c['part'] in ('keeper','tail_felt'):
                    await insert(c['part'],c['x'],c['y'],c['z'],c['role'])
                elif c['part']=='washer' and c['y'] in (0,194):
                    await insert(c['part'],c['x'],c['y'],c['z'],c['role'])
            for m,start in enumerate(range(0,330,66)):
                await insert('frame_first_v2' if m==0 else 'frame_last_v2' if m==4 else 'frame_common_v2',x=start,role='print')
            await insert('pcb_system_v2_envelope',z=10,role='pcb')
            # New board has ten fasteners, independent of baseline frame screws.
            # Washer is 0.5 mm; head underside Z=12.1. M3x6 reaches Z=6.1.
            for start in range(0,330,66):
                for x in (start+8,start+58):
                    await insert('washer',x=x,y=78,z=11.6,role='pcb_fastener')
                    await insert('bolt_m3x6_envelope',x=x,y=78,z=6.1,role='pcb_fastener')
                    await insert('nut_m3_envelope',x=x,y=78,z=7.2,role='pcb_fastener')
            moving=[]
            for k in keys:
                item=await insert(k['part']+'_v2',x=k['x'],z=35,role='key',black=k['black'],pitch=k['pitch'])
                y=105 if k['black'] else 25
                await insert('han_switch_housing_envelope',x=k['x'],y=y,z=11.6,role='switch_envelope',pitch=k['pitch'])
                stem=await insert('han_switch_actuator_envelope',x=k['x'],y=y,z=11.6+10.2-preload,role='actuator_envelope',pitch=k['pitch'])
                moving.append((item,stem,k))
            (out/'components.json').write_text(json.dumps(comps,indent=2),encoding='utf-8')
            (out/'keys.json').write_text(json.dumps([v[0] for v in moving],indent=2),encoding='utf-8')
            await call('rebuild');rest=await call('check_interference')
            (out/'rest-native-check.json').write_text(json.dumps(rest,indent=2),encoding='utf-8')
            await call('save_assembly',path=str(out/'piano25_system_v2.sldasm'))
            await call('export',path=str(out/'piano25_system_v2.step'),file_format='step')
            await call('close_inactive_documents')
            print('REST_INTERFERENCE',rest['count'],flush=True)
            if a.rest_only:
                print('STATIC_SCREENING_ONLY_NO_MOTION_OR_PHYSICAL_ACCEPTANCE',flush=True)
                after=real_part_hashes(source)
                assert before==after,'Baseline changed'
                (out/f'{a.stage}-baseline-preservation.json').write_text(json.dumps({'pass':True,'hashes':after},indent=2),encoding='utf-8')
                return
            cases=[]
            states=[('all_half',[.5]*25),('all_down',[1]*25),('white_down',[int(not k['black']) for k in keys]),('black_down',[int(k['black']) for k in keys])]
            states += [(f'key_{i}_alone',[int(i==j) for j in range(25)]) for i in range(25)]
            try:
                for label,fractions in states:
                    changes=[]
                    for (item,stem,k),f in zip(moving,fractions):
                        q=q_down(k['black'])*f
                        changes += [{'name':item['name'],'x_mm':k['x'],'y_mm':160*(1-math.cos(q)),'z_mm':35-160*math.sin(q),'rx_deg':math.degrees(q)},
                                    {'name':stem['name'],'x_mm':stem['x'],'y_mm':stem['y'],'z_mm':11.6+10.2-compression(k['black'],q)}]
                    for i in range(0,len(changes),10):await call('set_component_transforms',transforms=changes[i:i+10])
                    await call('rebuild');result=await call('check_interference')
                    cases.append({'case':label,**result})
                    (out/'motion-native-checks.json').write_text(json.dumps(cases,indent=2),encoding='utf-8')
                    await call('close_inactive_documents')
                    print('MOTION',label,result['count'],flush=True)
            finally:
                changes=[{'name':c['name'],'x_mm':c['x'],'y_mm':c['y'],'z_mm':c['z'],'rx_deg':0} for c in comps if c['role'] in ('key','actuator_envelope')]
                for i in range(0,len(changes),10):await call('set_component_transforms',transforms=changes[i:i+10])
                await call('rebuild');await call('save_assembly',path=str(out/'piano25_system_v2.sldasm'))
                await call('close_inactive_documents')
            print('NO_PHYSICAL_OR_FULL_COMPONENT_ACCEPTANCE',flush=True)
        after=real_part_hashes(source)
        assert before==after,'Baseline changed'
        (out/f'{a.stage}-baseline-preservation.json').write_text(json.dumps({'pass':True,'hashes':after},indent=2),encoding='utf-8')

asyncio.run(main())
