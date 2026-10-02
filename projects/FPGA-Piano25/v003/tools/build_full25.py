"""Full 25-key wood-supported mechanism; reuse the verified v002 key geometry."""
import argparse
import asyncio
import json
import math
import shutil
import struct
from pathlib import Path

from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

parser = argparse.ArgumentParser()
parser.add_argument('--server', required=True)
parser.add_argument('--out', default='E:/FPGA_CAD/Piano25_v003')
parser.add_argument('--source', default='E:/FPGA_CAD/Piano25_v002')
parser.add_argument('--resume', action='store_true')
args = parser.parse_args()
out = Path(args.out).resolve()
source = Path(args.source).resolve()
out.mkdir(parents=True, exist_ok=True)
events, components, keys, origin_checks = [], [], [], []
if args.resume and (out/'new-part-origin-checks.json').exists():
    origin_checks = json.loads((out/'new-part-origin-checks.json').read_text(encoding='utf-8'))

def rect(x0, y0, x1, y1, z):
    return [[x0, y0, z], [x1, y0, z], [x1, y1, z], [x0, y1, z]]

def angle(black, hard=False):
    lever, height, drop = (65, 20, 7) if black else (145, 8, 9)
    if hard:
        return math.asin((7.9 if black else 10) / lever)
    lo, hi = 0, .3
    for _ in range(60):
        q = (lo + hi) / 2
        if lever * math.sin(q) + height * (1-math.cos(q)) < drop:
            lo = q
        else:
            hi = q
    return (lo + hi) / 2

async def main():
    async with stdio_client(StdioServerParameters(command=args.server, args=[])) as (r, w):
        async with ClientSession(r, w) as session:
            await session.initialize()

            async def call(tool, **kwargs):
                reply = await session.call_tool(tool, kwargs)
                data = json.loads(next(c.text for c in reply.content if c.type == 'text'))
                events.append({'tool': tool, 'arguments': kwargs, 'result': data})
                (out/'full25-mcp-log.json').write_text(json.dumps(events, indent=2), encoding='utf-8')
                if reply.isError or data.get('ok') is False:
                    raise RuntimeError(f'{tool}: {data}')
                return data

            async def finish(name):
                await call('rebuild')
                native = (await call('get_bounding_box'))['bounding_box_mm']
                await call('save_part', path=str(out/f'{name}.sldprt'))
                for ext in ('step', 'stl'):
                    await call('export', path=str(out/f'{name}.{ext}'), file_format=ext)
                await call('close_part')
                raw = (out/f'{name}.stl').read_bytes()
                n = struct.unpack_from('<I', raw, 80)[0]
                pts = [struct.unpack_from('<3f', raw, 84+50*i+12+12*j) for i in range(n) for j in range(3)]
                low = [min(v[j] for v in pts) for j in range(3)]
                high = [max(v[j] for v in pts) for j in range(3)]
                assert all(abs(a-b)<.025 for a,b in zip(low, native['min_mm'])), (name,low,native)
                assert all(abs(a-b)<.025 for a,b in zip(high,native['max_mm'])), (name,high,native)
                origin_checks.append({'part':name, 'native':native, 'stl_min_mm':low, 'stl_max_mm':high,'pass':True})
                (out/'new-part-origin-checks.json').write_text(json.dumps(origin_checks,indent=2),encoding='utf-8')
                print('PART_AND_ORIGIN_PASS', name, flush=True)

            # Close the preceding known verification document, so part SaveAs
            # cannot accidentally export an active assembly instead of its part.
            await call('get_status')
            await call('open_assembly', path=str(source/'trial5_mechanism.sldasm'))
            await call('close_inactive_documents')
            await call('close_part')

            reused = ['white_L','white_R','white_LR','white_end','black','keeper',
                      'pcb_envelope','washer','spring_envelope','spring_envelope_white',
                      'white_felt','black_felt','tail_felt','bolt_m3x16_envelope','nut_m3_envelope']
            for name in reused:
                for ext in ('sldprt','step','stl'):
                    shutil.copy2(source/f'{name}.{ext}', out/f'{name}.{ext}')

            # All functional top-face heights stay at the v002 assembly datum.
            # Remove the bottom 4 mm, then open windows through the remaining
            # 2 mm skin. The wood's top is Z=4, so the printed feet bear on wood.
            windows = [(4,4,62,14),(4,22,62,35),(12,48,54,93),(12,103,54,110),
                       (4,132,62,135),(4,146,62,158),(4,162,62,180),(4,185,62,188)]
            for name in ('frame_first','frame_common','frame_last'):
                final = f'{name}_wood'
                if args.resume and all((out/f'{final}.{e}').exists() for e in ('sldprt','step','stl')):
                    print('REUSE', final, flush=True)
                    continue
                await call('open_part', path=str(source/f'{name}.sldprt'))
                # SaveAs early prevents editing the source file on disk.
                await call('save_part', path=str(out/f'{final}.sldprt'))
                await call('cut_profile_on_face', points_mm=rect(-5,-9,71,205,0),
                           face='-z', depth_mm=4, name='WoodReplacesBottom4mm')
                for i,(x0,y0,x1,y1) in enumerate(windows):
                    await call('cut_profile_on_face',points_mm=rect(x0,y0,x1,y1,6),
                               face='+z',depth_mm=2,name=f'OpenDatumWindow_{i}')
                await finish(final)

            if not (args.resume and (out/'backing_350x212x6.sldprt').exists()):
                await call('new_part')
                await call('add_extruded_profile',points_mm=[p[:2] for p in rect(-10,-8,340,204,0)],
                           depth_mm=6,name='PlywoodBackingNotForPrinting')
                for start in range(0,330,66):
                    for y in (0,194):
                        await call('add_hole_on_face',diameter_mm=3.4,face='+z',
                                   x_mm=start+33,y_mm=y,z_mm=6,name='FrameMount')
                await finish('backing_350x212x6')
            if not (args.resume and (out/'rod329p5.sldprt').exists()):
                await call('new_part')
                await call('add_swept_pipe',path_mm=[[0,0],[329.5,0]],diameter_mm=3,name='SteelRod')
                await finish('rod329p5')
            if not (args.resume and (out/'bolt_m3x12_envelope.sldprt').exists()):
                await call('new_part')
                await call('add_disc',diameter_mm=3,thickness_mm=12,name='ShankEnvelope')
                await call('add_boss_on_face',diameter_mm=5.5,face='+z',x_mm=0,y_mm=0,z_mm=12,
                           height_mm=3,name='HeadEnvelope')
                await finish('bolt_m3x12_envelope')

            async def insert(part, x=0, y=0, z=0, role='fixed', **metadata):
                rep = await call('insert_component',path=str(out/f'{part}.sldprt'),
                                 x_mm=x,y_mm=y,z_mm=z,fixed=True)
                item={'part':part,'x':x,'y':y,'z':z,'name':rep['component']['name'],'role':role,**metadata}
                components.append(item)
                return item

            await call('new_assembly')
            await insert('backing_350x212x6',z=-2,role='wood')
            await insert('rod329p5',x=.25,y=160,z=35,role='metal')
            for module,start in enumerate(range(0,330,66)):
                frame = 'frame_first_wood' if module==0 else 'frame_last_wood' if module==4 else 'frame_common_wood'
                await insert(frame,x=start,role='print')
                await insert('keeper',x=start,z=48,role='print')
                await insert('pcb_envelope',x=start+3,y=56,z=10,role='pcb')
                await insert('tail_felt',x=start,z=34,role='felt')
                for x in (start+8,start+58):
                    await insert('washer',x=x,y=194,z=52,role='metal')
                    await insert('bolt_m3x16_envelope',x=x,y=194,z=36.5,role='metal')
                    await insert('nut_m3_envelope',x=x,y=194,z=40.6,role='metal')
                for y in (0,194):
                    x=start+33
                    await insert('washer',x=x,y=y,z=6,role='metal')
                    await insert('bolt_m3x12_envelope',x=x,y=y,z=-5.5,role='metal')
                    await insert('washer',x=x,y=y,z=-2.5,role='metal')
                    await insert('nut_m3_envelope',x=x,y=y,z=-4.9,role='metal')

            white_pitches=[0,2,4,5,7,9,11,12,14,16,17,19,21,23,24]
            blacks={1,3,6,8,10,13,15,18,20,22}
            for i,pitch in enumerate(white_pitches):
                left,right=pitch-1 in blacks,pitch+1 in blacks
                part='white_LR' if left and right else 'white_L' if left else 'white_R' if right else 'white_end'
                item=await insert(part,x=11+22*i,z=35,role='key',black=False,pitch=pitch)
                keys.append(item)
            for pitch in sorted(blacks):
                i=max(i for i,p in enumerate(white_pitches) if p<pitch)
                item=await insert('black',x=22*(i+1),z=35,role='key',black=True,pitch=pitch)
                keys.append(item)
            keys.sort(key=lambda k:k['pitch'])
            for key in keys:
                x,black=key['x'],key['black']; y=140 if black else 116
                await insert('washer',x=x,y=y,z=17,role='metal')
                if not black:
                    for z in (17.5,18):
                        await insert('washer',x=x,y=y,z=z,role='metal')
                await insert('washer',x=x,y=y,z=34.5,role='upper_washer')
                await insert('spring_envelope' if black else 'spring_envelope_white',
                             x=x,y=y,z=17.5 if black else 18.5,role='spring_envelope')
                await insert('black_felt' if black else 'white_felt',x=x,z=27.1 if black else 25,role='felt')

            (out/'components.json').write_text(json.dumps(components,indent=2),encoding='utf-8')
            (out/'keys.json').write_text(json.dumps(keys,indent=2),encoding='utf-8')
            await call('rebuild')
            rest=await call('check_interference')
            await call('close_inactive_documents')
            print('FULL25_REST_NATIVE_COUNT',rest['count'],flush=True)
            (out/'rest-native-check.json').write_text(json.dumps(rest,indent=2),encoding='utf-8')
            if rest['count']:
                raise RuntimeError(f'Full25 rest collisions: {rest}')
            await call('save_assembly',path=str(out/'piano25_wood.sldasm'))
            await call('export',path=str(out/'piano25_wood.step'),file_format='step')

            extras=[c for c in components if c['role'] in ('spring_envelope','upper_washer')]
            async def apply_group(items):
                for start in range(0,len(items),10):
                    await call('set_component_transforms',transforms=items[start:start+10])
            await apply_group([{'name':c['name'],'x_mm':-200-25*i,'y_mm':-200,'z_mm':-200}
                               for i,c in enumerate(extras)])
            cases=[]

            async def pose(fractions,hard=False):
                transforms=[]
                for k,f in zip(keys,fractions):
                    a=angle(k['black'],hard)*f
                    transforms.append({'name':k['name'],'x_mm':k['x'],
                                       'y_mm':160*(1-math.cos(a)),'z_mm':35-160*math.sin(a),
                                       'rx_deg':math.degrees(a)})
                await apply_group(transforms)

            states=[('all_half',[.5]*25,False),('all_down',[1]*25,False),
                    ('white_down',[0 if k['black'] else 1 for k in keys],False),
                    ('black_down',[1 if k['black'] else 0 for k in keys],False),
                    ('alternating',[i%2 for i in range(25)],False)]
            # Every individual key covers all styles and every module boundary.
            states += [(f'pitch_{i}_alone',[int(j==i) for j in range(25)],False) for i in range(25)]
            try:
                for label,fracs,hard in states:
                    await pose(fracs,hard)
                    await call('rebuild')
                    result=await call('check_interference')
                    allowed={frozenset((k['name'],c['name'])) for k in keys for c in components
                             if c['part']==('black_felt' if k['black'] else 'white_felt') and c['x']==k['x']}
                    expected,unexpected=[],[]
                    for item in result.get('interferences',[]):
                        if frozenset(item['components']) in allowed and item['volume_mm3']<=.05:
                            expected.append(item)
                        else:
                            unexpected.append(item)
                    case={'case':label,'fractions':fracs,'native_count':result['count'],
                          'expected_compliant_contacts':expected,'unexpected_count':len(unexpected),
                          'unexpected_interferences':unexpected}
                    cases.append(case)
                    (out/'full25-motion-checks.json').write_text(json.dumps(cases,indent=2),encoding='utf-8')
                    await call('close_inactive_documents')
                    print('CASE',label,'raw',result['count'],'unexpected',len(unexpected),flush=True)
            finally:
                await pose([0]*25)
                await apply_group([{'name':c['name'],'x_mm':c['x'],'y_mm':c['y'],'z_mm':c['z']}
                                   for c in extras])
                await call('rebuild')
                await call('save_assembly',path=str(out/'piano25_wood.sldasm'))
                await call('close_inactive_documents')
            if any(c['unexpected_count'] for c in cases):
                raise RuntimeError('Inspect full25-motion-checks.json')
            print('PASS_FULL25_REST_AND_30_MOTION_CASES',flush=True)

asyncio.run(main())
