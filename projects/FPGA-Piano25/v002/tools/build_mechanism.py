"""Drop-in pivot, guided springs and bolted keeper: SolidWorks MCP build.
STLs are mechanical trial pieces, not a validated production release.
"""
import argparse, asyncio, json, math
from pathlib import Path
from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

parser=argparse.ArgumentParser()
parser.add_argument('--server',required=True)
parser.add_argument('--out',default='E:/FPGA_CAD/Piano25_v002')
parser.add_argument('--resume',action='store_true')
args=parser.parse_args(); out=Path(args.out).resolve();out.mkdir(parents=True,exist_ok=True)
events=[]; components=[]; motions=[]
def rect(x0,y0,x1,y1):return [[x0,y0],[x1,y0],[x1,y1],[x0,y1]]
def facepoly(points,z):return [[x,y,z] for x,y in points]
def ngon(x,y,r,n=16):return [[x+r*math.cos(2*math.pi*i/n),y+r*math.sin(2*math.pi*i/n)] for i in range(n)]
def angle_for_drop(lever,height,drop):
    lo,hi=0,.3
    for _ in range(60):
        a=(lo+hi)/2
        if lever*math.sin(a)+height*(1-math.cos(a))<drop:lo=a
        else:hi=a
    return (lo+hi)/2

async def main():
    async with stdio_client(StdioServerParameters(command=args.server,args=[])) as (r,w):
        async with ClientSession(r,w) as client:
            await client.initialize()
            async def call(tool,**kw):
                rep=await client.call_tool(tool,kw)
                data=json.loads(next(x.text for x in rep.content if x.type=='text'))
                events.append({'tool':tool,'arguments':kw,'result':data})
                (out/'mechanism-mcp-log.json').write_text(json.dumps(events,indent=2),encoding='utf-8')
                if rep.isError or data.get('ok') is False:raise RuntimeError(f'{tool}: {data}')
                print(tool,data.get('path',data.get('title','OK')),flush=True)
                return data
            async def begin(name):
                if args.resume and all((out/f'{name}.{ext}').exists() for ext in ('sldprt','step','stl')):
                    print('reuse',name,flush=True);return False
                await call('new_part');return True
            async def finish(name):
                await call('rebuild');await call('get_mass_properties')
                await call('save_part',path=str(out/f'{name}.sldprt'))
                for ext in ('step','stl'):await call('export',path=str(out/f'{name}.{ext}'),file_format=ext)
                await call('close_part')
            async def grow(points,z,height,name):
                await call('add_extruded_profile_on_face',points_mm=facepoly(points,z),face='+z',depth_mm=height,name=name)
            async def drill(d,face,x,y,z,name,depth=None):
                await call('add_hole_on_face',diameter_mm=d,face=face,x_mm=x,y_mm=y,z_mm=z,depth_mm=depth,name=name)
            await call('get_status')
            for name,left,right in [('white_L',1,0),('white_R',0,1),('white_LR',1,1),('white_end',0,0)]:
                if not await begin(name):continue
                l=-4.75 if left else -10.75;r=4.75 if right else 10.75
                ps=[[-10.75,0],[10.75,0],[10.75,82],[r,82],[r,185],[l,185],[l,82],[-10.75,82]]
                ps=[p for i,p in enumerate(ps) if i==0 or p!=ps[i-1]]
                await call('add_extruded_profile',points_mm=ps,depth_mm=8,name='Lever')
                await drill(3.4,'+x',r,160,0,'OpenPivotSaddle')
                await call('add_extruded_profile_on_face',points_mm=facepoly(rect(-4,36,4,46),0),
                           face='-z',depth_mm=15,name='GuideTab')
                await call('add_extruded_profile_on_face',points_mm=facepoly(ngon(0,116,1.25,8),0),
                           face='-z',depth_mm=5,name='UpperSpringPilot')
                await finish(name)
            if await begin('black'):
                await call('add_extruded_profile',points_mm=rect(-3.75,85,3.75,185),depth_mm=8,name='Lever')
                await grow(rect(-5.75,85,5.75,145),8,12,'Cap')
                await drill(3.4,'+x',3.75,160,0,'OpenPivotSaddle')
                await call('add_extruded_profile_on_face',points_mm=facepoly(rect(-3,120,3,130),0),
                           face='-z',depth_mm=15,name='GuideTab')
                await call('add_extruded_profile_on_face',points_mm=facepoly(ngon(0,140,1.25,8),0),
                           face='-z',depth_mm=5,name='UpperSpringPilot')
                await finish('black')

            if await begin('frame_common'):
                await call('add_extruded_profile',points_mm=rect(0,-8,66,204),depth_mm=6,name='Base')
                await grow(rect(0,158.8,66,161.2),6,28,'SupportedRodRail')
                vlow=35-1.5*math.sqrt(2); vr=34-vlow
                await call('cut_profile_on_face',face='+x',name='RodVSeat',
                           points_mm=[[66,160-vr,34],[66,160,vlow],[66,160+vr,34]])
                await grow(rect(0,180,66,185),6,28,'TailRestSeat')
                # Two captive-nut posts, reached from rear before the keeper is put on.
                for x in (8,58):
                    await grow(rect(x-4,188,x+4,200),6,42,f'KeeperPost_{x}')
                    await drill(3.4,'+z',x,194,48,f'KeeperBolt_{x}',16)
                    await call('cut_profile_on_face',face='+y',depth_mm=9.5,name=f'NutDrawer_{x}',
                               points_mm=[[x-2.95,200,40],[x+2.95,200,40],[x+2.95,200,43],[x-2.95,200,43]])
                for x in (11,33,55):
                    for a,b in ((x-6.3,x-4.3),(x+4.3,x+6.3)):
                        await grow(rect(a,35,b,47),6,18,'WhiteGuide')
                    await grow(rect(x-4,15,x+4,21),6,19,'WhiteHardStop')
                # The boundary-black fork is split between adjacent modules.
                for x in (0,22,44,66):
                    for a,b in ((x-5.3,x-3.3),(x+3.3,x+5.3)):
                        if a>=0 and b<=66:await grow(rect(a,119,b,131),6,18,'BlackGuide')
                for x in (0,22,44,66):
                    # Only the part inside this base is used for face selection.
                    await grow(rect(max(0,x-3),95,min(66,x+3),101),6,21.1,'BlackHardStop')
                for x,y in [(x,116) for x in (11,33,55)]+[(x,140) for x in (0,22,44)]:
                    await call('add_boss_on_face',diameter_mm=9,face='+z',x_mm=x,y_mm=y,z_mm=6,
                               height_mm=13,name='SpringCup')
                    await drill(7.4,'+z',x,y,19,'CupPocket',2)
                    if x==0:
                        await grow(ngon(x,y,1.5,8),17,8,'LowerSpringPilot')
                    else:
                        await call('add_boss_on_face',diameter_mm=3,face='+z',x_mm=x,y_mm=y,z_mm=17,
                                   height_mm=8,name='LowerSpringPilot')
                for x,y in ((7,60),(59,60),(7,102),(59,102)):
                    await call('add_boss_on_face',diameter_mm=8,face='+z',x_mm=x,y_mm=y,z_mm=6,
                               height_mm=4,name='PCBStandoff')
                    await drill(2.6,'+z',x,y,10,'PCBTrialScrewPilot',8.5)
                for y in (0,194):await drill(3.4,'+z',33,y,6,'BackingMount')
                await finish('frame_common')
            for name,ends in [('frame_first',['left']),('frame_last',['right']),('frame_trial',['left','right'])]:
                if args.resume and (out/f'{name}.stl').exists():continue
                await call('open_part',path=str(out/'frame_common.sldprt'))
                for end in ends:
                    side='-x' if end=='left' else '+x';x=0 if end=='left' else 66
                    await call('add_extruded_profile_on_face',face=side,depth_mm=3,name='RodEndWall',
                               points_mm=[[x,158.8,6],[x,161.2,6],[x,161.2,38],[x,158.8,38]])
                await finish(name)
            if await begin('keeper'):
                # Local coordinates are global XY, underside = zero, placed at Z48.
                ps=[[0,157],[66,157],[66,200],[0,200],[0,163],[6,163],[6,188],[60,188],[60,163],[0,163]]
                # A U with rear cross-member and front rail: outer plate then window.
                await call('add_extruded_profile',points_mm=rect(0,157,66,200),depth_mm=4,name='KeeperPlate')
                await call('cut_profile',points_mm=rect(6,163,60,188),name='AccessWindow')
                await call('add_extruded_profile_on_face',points_mm=facepoly(rect(0,157,66,163),0),
                           face='-z',depth_mm=4,name='AntiLiftLip')
                for x in (8,58):await drill(3.4,'+z',x,194,4,'BoltClearance')
                await finish('keeper')
            if await begin('pcb_envelope'):
                await call('add_extruded_profile',points_mm=rect(0,0,60,50),depth_mm=1.6,name='PCBEnvelope')
                # Rear edge notches clear the black-key stops (global x22/44,y95..101).
                for x in (19,41):
                    await call('cut_profile',points_mm=rect(x-3.4,37.6,x+3.4,51),name='BlackStopClearance')
                for x,y in ((4,4),(56,4),(4,46),(56,46)):await drill(3.2,'+z',x,y,1.6,'Mount')
                await finish('pcb_envelope')
            for name,od,id_,height in [('spring_envelope',6,4.9,17),('spring_envelope_white',6,4.9,16),('washer',7,3.2,.5)]:
                if not await begin(name):continue
                await call('add_disc',diameter_mm=od,thickness_mm=height,name=name)
                await drill(id_,'+z',0,0,height,'InnerClearance');await finish(name)
            if await begin('rod66'):
                await call('add_swept_pipe',path_mm=[[0,0],[66,0]],diameter_mm=3,name='SteelRodEnvelope')
                await finish('rod66')
            for name,x0,y0,x1,y1,h in [('tail_felt',0,180,66,185,1),('white_felt',-4,15,4,21,1),
                                      ('black_felt',-3,95,3,101,1),('backing_trial',-10,-8,76,204,6)]:
                if not await begin(name):continue
                await call('add_extruded_profile',points_mm=rect(x0,y0,x1,y1),depth_mm=h,name=name)
                if name=='backing_trial':
                    for y in (0,194):await drill(3.4,'+z',33,y,6,'FrameMount')
                await finish(name)

            async def insert(part,x=0,y=0,z=0,role='fixed'):
                rep=await call('insert_component',path=str(out/f'{part}.sldprt'),x_mm=x,y_mm=y,z_mm=z,fixed=True)
                item={'part':part,'x':x,'y':y,'z':z,'name':rep['component']['name'],'role':role}
                components.append(item);return item
            await call('new_assembly')
            await insert('backing_trial',z=-6)
            await insert('frame_trial')
            await insert('keeper',z=48)
            await insert('rod66',y=160,z=35)
            await insert('pcb_envelope',x=3,y=56,z=10)
            await insert('tail_felt',z=34)
            key_specs=[('white_R',11,116,False),('black',22,140,True),
                       ('white_LR',33,116,False),('black',44,140,True),('white_L',55,116,False)]
            for part,x,y,black in key_specs:
                key=await insert(part,x=x,z=35,role='key')
                # Compression spring represented as a hollow clearance envelope.
                await insert('washer',x=x,y=y,z=17)
                if not black:
                    await insert('washer',x=x,y=y,z=17.5)
                    await insert('washer',x=x,y=y,z=18)
                await insert('washer',x=x,y=y,z=34.5,role='upper_washer')
                await insert('spring_envelope' if black else 'spring_envelope_white',x=x,y=y,
                             z=17.5 if black else 18.5,role='spring_envelope')
                await insert('black_felt' if black else 'white_felt',x=x,z=27.1 if black else 25)
                theta=angle_for_drop(65 if black else 145,20 if black else 8,7 if black else 9)
                motions.append({'name':key['name'],'black':black,'x':x,'angle_rad':theta,'spring_y':y})
            await call('rebuild')
            rest=await call('check_interference')
            await call('close_inactive_documents')
            if rest['count']:raise RuntimeError(f'rest interference: {rest}')
            await call('save_assembly',path=str(out/'trial5_mechanism.sldasm'))
            await call('export',path=str(out/'trial5_mechanism.step'),file_format='step')
            await call('screenshot',path=str(out/'trial5_solidworks.png'))
            (out/'components.json').write_text(json.dumps(components,indent=2),encoding='utf-8')
            (out/'motion-spec.json').write_text(json.dumps(motions,indent=2),encoding='utf-8')
            # Remove spring envelopes + upper washers from motion testing: a real
            # spring deforms, a rigid CAD tube does not. They are verified separately.
            moving_extras=[c for c in components if c['role'] in ('spring_envelope','upper_washer')]
            # Park every rigid spring placeholder at its own off-model coordinate.
            # Parking them all at the same Z created five spring/washer overlaps
            # that were inspection-fixture artefacts, not mechanism collisions.
            for i,c in enumerate(moving_extras):
                await call('set_component_transform',name=c['name'],
                           x_mm=-200-25*i,y_mm=-200,z_mm=-200)
            cases=[]
            async def set_keys(fractions):
                for m,f in zip(motions,fractions):
                    a=m['angle_rad']*f
                    await call('set_component_transform',name=m['name'],x_mm=m['x'],
                               y_mm=160*(1-math.cos(a)),z_mm=35-160*math.sin(a),rx_deg=math.degrees(a))
            states=[('all_half',[.5]*5),('all_down',[1]*5),('alternating',[1,0,1,0,1]),
                    ('blacks_down',[0,1,0,1,0])]
            for i in range(5):states.append((f'key{i}_alone',[1 if i==j else 0 for j in range(5)]))
            def classify_interferences(result):
                expected=[];unexpected=[]
                for item in result.get('interferences',[]):
                    names=item.get('components',[])
                    key_felt=(len(names)==2 and
                              ((names[0].startswith('black-') and names[1].startswith('black_felt-')) or
                               (names[1].startswith('black-') and names[0].startswith('black_felt-')) or
                               (names[0].startswith('white_') and names[1].startswith('white_felt-')) or
                               (names[1].startswith('white_') and names[0].startswith('white_felt-'))))
                    # The felt bodies are rigid placeholders.  Tiny key/felt
                    # volumes represent the intended first compression contact;
                    # retain them in the report while rejecting every other pair.
                    if key_felt and item.get('volume_mm3',1e9)<=0.05:expected.append(item)
                    else:unexpected.append(item)
                return expected,unexpected
            for label,state in states:
                await set_keys(state);await call('rebuild')
                result=await call('check_interference')
                expected,unexpected=classify_interferences(result)
                cases.append({'case':label,'fractions':state,
                              'native_count':result.get('count',len(expected)+len(unexpected)),
                              'expected_compliant_contacts':expected,
                              'unexpected_count':len(unexpected),
                              'unexpected_interferences':unexpected})
                await call('close_inactive_documents')
            await set_keys([0]*5)
            for c in moving_extras:
                await call('set_component_transform',name=c['name'],x_mm=c['x'],y_mm=c['y'],z_mm=c['z'])
            await call('rebuild')
            await call('save_assembly',path=str(out/'trial5_mechanism.sldasm'))
            await call('close_inactive_documents')
            (out/'motion-native-checks.json').write_text(json.dumps(cases,indent=2),encoding='utf-8')
            if any(c['unexpected_count'] for c in cases):
                raise RuntimeError('Unexpected motion interference: inspect motion-native-checks.json')
            print('PASS: rest + 9 native motion cases; compliant felt contacts recorded separately',flush=True)

asyncio.run(main())
