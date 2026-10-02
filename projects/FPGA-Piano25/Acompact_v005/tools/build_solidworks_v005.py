"""Build a v005 piano envelope in native SolidWorks through the connected MCP.

This is an envelope/appearance and nominal-clearance study, not a print release.
KW10 body includes its actuation envelope, not manufacturer STEP terminals/lever.
"""
import argparse
import asyncio
import json
from pathlib import Path

from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

parser = argparse.ArgumentParser()
parser.add_argument('--server', required=True)
parser.add_argument('--out', default='E:/FPGA_CAD/Piano25_Acompact_v005d')
parser.add_argument('--no-assembly', action='store_true')
args = parser.parse_args()
out = Path(args.out)
out.mkdir(parents=True, exist_ok=True)
events = []
tag = out.name.rsplit('_', 1)[-1]

def part_path(stem):
    return out / f'{stem}_{tag}.sldprt'


async def main():
    async with stdio_client(StdioServerParameters(command=args.server, args=[])) as (reader, writer):
        async with ClientSession(reader, writer) as client:
            await client.initialize()

            async def call(tool_name, **kw):
                result = await client.call_tool(tool_name, kw)
                texts = [item.text for item in result.content if item.type == 'text']
                data = json.loads(texts[0]) if texts else {}
                events.append({'tool': tool_name, 'arguments': kw, 'result': data})
                (out / 'mcp_build_log.json').write_text(json.dumps(events, ensure_ascii=False, indent=2), encoding='utf-8')
                if result.isError or data.get('ok') is False:
                    raise RuntimeError(f'{tool_name} failed: {data}')
                print(tool_name, data.get('title', data.get('path', 'OK')), flush=True)
                return data

            async def finish(stem):
                await call('rebuild')
                await call('get_bounding_box')
                await call('save_part', path=str(part_path(stem)))
                await call('export', path=str(out / f'{stem}_{tag}.step'), file_format='step')
                await call('close_part')

            await call('get_status')

            # The printed key uses a full front and a slim rear stem wherever
            # a black key occupies either adjacent gap. All geometry in mm.
            for left_black in (False, True):
                for right_black in (False, True):
                    left_rear = -3.0 if left_black else -9.25
                    right_rear = 4.0 if right_black else 9.25
                    profile = [[-9.25, 0], [9.25, 0], [9.25, 45],
                               [right_rear, 45], [right_rear, 108],
                               [left_rear, 108], [left_rear, 45], [-9.25, 45]]
                    clean = []
                    for xy in profile:
                        if not clean or xy != clean[-1]:
                            clean.append(xy)
                    stem = f'white_L{int(left_black)}_R{int(right_black)}'
                    await call('new_part')
                    await call('add_extruded_profile', points_mm=clean, depth_mm=7, name='WhiteKeyCap')
                    await finish(stem)

            # Black keys have a narrow 8 mm stem and a raised 7 mm cap.
            await call('new_part')
            await call('add_extruded_profile', points_mm=[[-5, 45], [5, 45],
                       [5, 106], [-5, 106]], depth_mm=8, name='BlackKeyStem')
            await call('add_extruded_profile_on_face', points_mm=[[-5, 45, 8], [5, 45, 8],
                       [5, 100, 8], [-5, 100, 8]], face='+z', depth_mm=7,
                       name='RaisedBlackCap')
            await finish('black_key')

            # Nominal 57 x 90 board. Four mounting holes are shown, but the
            # switch terminal drill pattern awaits the actual purchased part.
            await call('new_part')
            await call('add_extruded_profile', points_mm=[[0, 0], [57, 0],
                       [57, 90], [0, 90]], depth_mm=1.6, name='PCB57x90')
            for x, y in ((4, 4), (53, 4), (4, 65), (53, 65)):
                await call('add_hole', diameter_mm=3.2, x_mm=x, y_mm=y,
                           name=f'Mount_{x}_{y}')
            await finish('pcb_envelope')

            # Body and a narrow actuator envelope use the catalog's 5.8 mm
            # case width and 3.6 mm lever width. Does not certify lever stroke.
            await call('new_part')
            await call('add_extruded_profile', points_mm=[[-2.9, -6.4], [2.9, -6.4],
                       [2.9, 6.4], [-2.9, 6.4]], depth_mm=6.5, name='KW10Body')
            await call('add_extruded_profile_on_face', points_mm=[[-1.8, -6.4, 6.5],
                       [1.8, -6.4, 6.5], [1.8, 6.4, 6.5], [-1.8, 6.4, 6.5]],
                       face='+z', depth_mm=3.4, name='LeverTravelEnvelope')
            await finish('kw10_envelope')

            await call('new_part')
            await call('add_extruded_profile', points_mm=[[-8.7, -5.75], [8.7, -5.75],
                       [8.7, 5.75], [-8.7, 5.75]], depth_mm=6.1,
                       name='JSTXH6HousingEnvelope')
            await finish('jst_xh6_envelope')

            await call('new_part')
            await call('add_extruded_profile', points_mm=[[-4.7, -9.65], [4.7, -9.65],
                       [4.7, 9.65], [-4.7, 9.65]], depth_mm=4,
                       name='DIP16SocketEnvelope')
            await finish('dip16_socket_envelope')

            await call('new_part')
            await call('add_disc', diameter_mm=6, thickness_mm=1.5,
                       name='M3HeadClearanceEnvelope')
            await finish('m3_head_envelope')

            # Side and rear border in one printed base model. The rear bar is
            # intentionally clear of the 108 mm white-key end.
            await call('new_part')
            await call('add_extruded_profile', points_mm=[[-5, -4], [290, -4],
                       [290, 118], [-5, 118]], depth_mm=3, name='PianoBase')
            for name, polygon, depth in (
                ('LeftCheek', [[-5, -4, 3], [-1, -4, 3], [-1, 110, 3], [-5, 110, 3]], 18),
                ('RightCheek', [[286, -4, 3], [290, -4, 3], [290, 110, 3], [286, 110, 3]], 18),
                ('RearPanel', [[-5, 110, 3], [290, 110, 3], [290, 118, 3], [-5, 118, 3]], 23),
                ('FrontLip', [[-1, -4, 3], [286, -4, 3], [286, 0, 3], [-1, 0, 3]], 5),
            ):
                await call('add_extruded_profile_on_face', points_mm=polygon,
                           face='+z', depth_mm=depth, name=name)
            await finish('piano_base')

            if args.no_assembly:
                return

            await call('new_assembly')
            await call('insert_component', path=str(part_path('piano_base')), fixed=True)
            active_switches = []
            for module in range(5):
                x0 = 57 * module
                await call('insert_component', path=str(part_path('pcb_envelope')),
                           x_mm=x0 - 1, y_mm=20, z_mm=4, fixed=True)
                # White switches, relative to board: y=24.
                for x in (9.5, 28.5, 47.5):
                    active_switches.append((x0 + x, 44))
                # B0 is near the seam; the body lies wholly inside its PCB.
                black_positions = {0: (19, 38), 1: (19, 38),
                                   2: (3.0, 38), 3: (3.0, 38), 4: (3.0, 19)}
                for x in black_positions[module]:
                    active_switches.append((x0 + x, 74))
                for x in (10, 46):
                    await call('insert_component', path=str(part_path('jst_xh6_envelope')),
                               x_mm=x0 + x, y_mm=96, z_mm=5.6, fixed=True)
                await call('insert_component', path=str(part_path('dip16_socket_envelope')),
                           x_mm=x0 + 28.5, y_mm=96, z_mm=5.6, fixed=True)
                for x, y in ((3, 24), (52, 24), (3, 85), (52, 85)):
                    await call('insert_component', path=str(part_path('m3_head_envelope')),
                               x_mm=x0 + x, y_mm=y, z_mm=5.6, fixed=True)

            black_after = {0, 1, 3, 4, 5, 7, 8, 10, 11, 12}
            for i in range(15):
                stem = f'white_L{int(i - 1 in black_after)}_R{int(i in black_after)}'
                await call('insert_component', path=str(part_path(stem)),
                           x_mm=9.5 + 19 * i, y_mm=0, z_mm=18, fixed=True)
            for i in sorted(black_after):
                await call('insert_component', path=str(part_path('black_key')),
                           x_mm=19 * (i + 1), y_mm=0, z_mm=18, fixed=True)
            for x, y in active_switches:
                await call('insert_component', path=str(part_path('kw10_envelope')),
                           x_mm=x, y_mm=y, z_mm=5.6, fixed=True)
            await call('rebuild')
            await call('get_assembly_bounding_box')
            await call('save_assembly', path=str(out / f'piano25_{tag}_layout.sldasm'))
            await call('export', path=str(out / f'piano25_{tag}_layout.step'), file_format='step')
            await call('screenshot', path=str(out / f'piano25_{tag}_layout.png'))
            # Large interference checks are run separately so a timeout does
            # not prevent saving the layout.
            (out / 'layout_contract.json').write_text(json.dumps({
                'status': 'NOMINAL_LAYOUT_ONLY', 'module_count': 5,
                'board_mm': [57, 90, 1.6], 'white_pitch_mm': 19,
                'white_keys': 15, 'black_keys': 10, 'switch_envelopes': len(active_switches),
                'base_size_mm': [295, 122, 33], 'switch_envelope_centres': active_switches,
            }, ensure_ascii=False, indent=2), encoding='utf-8')


asyncio.run(main())
