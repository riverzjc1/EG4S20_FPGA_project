"""Build layout-study parts through the SolidWorks MCP stdio protocol.

Requires the locally reviewed hjbaard/SolidWorks-MCP server (see README).
Output is a layout study, NOT a mechanically accepted print release.
"""
import argparse
import asyncio
import json
from pathlib import Path
from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

parser = argparse.ArgumentParser()
parser.add_argument('--server', required=True)
parser.add_argument('--out', default='E:/FPGA_CAD/Piano25_v001')
args = parser.parse_args()
out = Path(args.out).resolve()
out.mkdir(parents=True, exist_ok=True)
events = []

async def main():
    async with stdio_client(StdioServerParameters(command=args.server, args=[])) as (r, w):
        async with ClientSession(r, w) as client:
            await client.initialize()
            async def call(tool_name, **kw):
                reply = await client.call_tool(tool_name, kw)
                texts = [x.text for x in reply.content if x.type == 'text']
                data = json.loads(texts[0]) if texts else {}
                events.append({'tool': tool_name, 'arguments': kw, 'result': data})
                (out / 'mcp-build-log.json').write_text(json.dumps(events, indent=2), encoding='utf-8')
                if reply.isError or data.get('ok') is False:
                    raise RuntimeError(f'{tool_name}: {data}')
                print(tool_name, data.get('title', data.get('path', 'OK')), flush=True)
                return data
            await call('get_status')
            async def finish(name):
                await call('rebuild')
                await call('save_part', path=str(out / f'{name}.sldprt'))
                await call('export', path=str(out / f'{name}.step'), file_format='step')
                await call('export', path=str(out / f'{name}.stl'), file_format='stl')
                await call('get_bounding_box')
                await call('close_part')

            # X local to white centre; Y back from key front; Z bottom at zero.
            # Rear stems clear 11.5 mm black caps with >=0.5 mm at rest.
            for name, left, right in [('white_L', True, False), ('white_R', False, True),
                                       ('white_LR', True, True), ('white_end', False, False)]:
                rear_l = -4.75 if left else -10.75
                rear_r = 4.75 if right else 10.75
                points = [[-10.75, 0], [10.75, 0], [10.75, 82], [rear_r, 82],
                          [rear_r, 185], [rear_l, 185], [rear_l, 82], [-10.75, 82]]
                # Remove coincident points for non-notched sides.
                clean = []
                for p in points:
                    if not clean or p != clean[-1]: clean.append(p)
                await call('new_part')
                await call('add_extruded_profile', points_mm=clean, depth_mm=8, name='KeyLever')
                await call('add_hole_on_face', diameter_mm=3.3, face='+x',
                           x_mm=rear_r, y_mm=160, z_mm=4, name='PivotTrialClearance')
                await finish(name)
            await call('new_part')
            await call('add_extruded_profile', points_mm=[[-3.75,85],[3.75,85],[3.75,185],[-3.75,185]],
                       depth_mm=8, name='BlackLever')
            await call('add_extruded_profile_on_face',
                       points_mm=[[-5.75,85,8],[5.75,85,8],[5.75,145,8],[-5.75,145,8]],
                       face='+z', depth_mm=12, name='RaisedBlackCap')
            await call('add_hole_on_face', diameter_mm=3.3, face='+x',
                       x_mm=3.75, y_mm=160, z_mm=4, name='PivotTrialClearance')
            await finish('black')

            await call('new_part')
            await call('add_extruded_profile', points_mm=[[0,0],[60,0],[60,80],[0,80]],
                       depth_mm=1.6, name='PCBEnvelopeNotCopper')
            for i, (x,y) in enumerate([(4,4),(56,4),(4,76),(56,76)]):
                await call('add_hole_on_face', diameter_mm=3.2, face='+z', x_mm=x, y_mm=y,
                           z_mm=1.6, name=f'Mount_{i+1}')
            await finish('pcb_envelope')

            await call('new_part')
            await call('add_extruded_profile', points_mm=[[0,-8],[66,-8],[66,196],[0,196]],
                       depth_mm=4, name='BedEnvelopeNoBearingSupports')
            await finish('bed_envelope')

            await call('new_assembly')
            for i in range(5):
                await call('insert_component', path=str(out/'bed_envelope.sldprt'), x_mm=66*i,
                           y_mm=0, z_mm=0, fixed=True)
                await call('insert_component', path=str(out/'pcb_envelope.sldprt'), x_mm=3+66*i,
                           y_mm=82, z_mm=8, fixed=True)
            black_after = {0,1,3,4,5,7,8,10,11,12}
            white_info = []
            for i in range(15):
                left = i-1 in black_after
                right = i in black_after
                kind = 'white_LR' if left and right else 'white_L' if left else 'white_R' if right else 'white_end'
                await call('insert_component', path=str(out/f'{kind}.sldprt'),
                           x_mm=11+22*i, y_mm=0, z_mm=35, fixed=True)
                white_info.append({'index':i,'part':kind,'x_mm':11+22*i})
                if i in black_after:
                    await call('insert_component', path=str(out/'black.sldprt'),
                               x_mm=22*(i+1), y_mm=0, z_mm=35, fixed=True)
            await call('rebuild')
            await call('check_interference')
            await call('get_assembly_bounding_box')
            await call('save_assembly', path=str(out/'piano25_layout.sldasm'))
            await call('export', path=str(out/'piano25_layout.step'), file_format='step')
            await call('screenshot', path=str(out/'solidworks_layout.png'))
            (out/'layout.json').write_text(json.dumps({'white_keys':white_info,
                'black_x_mm':[22*(i+1) for i in sorted(black_after)],
                'status':'LAYOUT STUDY: no guides, springs, bearing supports or sensor mounts'},indent=2),encoding='utf-8')

asyncio.run(main())
