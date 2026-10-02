"""Four nominal whole-keyboard poses; save/restore rest even after a failure.

Includes any fixed terminal/peg/harness proxies present in components.json;
these remain nominal envelopes, not vendor STEP or tolerance/physical proof.
"""
import asyncio
import json
import math
import sys
from pathlib import Path
from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client


async def main():
    folder = Path(__file__).resolve().parents[1]
    cad = Path('E:/FPGA_CAD/Piano25_system_v2')
    comps = json.loads((cad/'components.json').read_text())
    keys = sorted((c for c in comps if c['role']=='key'), key=lambda c:c['pitch'])
    stems = {c['pitch']:c for c in comps if c['role']=='actuator_envelope'}
    assert len(keys)==len(stems)==25
    events, cases = [], []
    async with stdio_client(StdioServerParameters(command=sys.executable,
        args=[str(Path(__file__).with_name('solidworks_isolated_server.py'))])) as (r,w):
      async with ClientSession(r,w) as session:
        await session.initialize()
        async def call(name, **args):
            reply = await session.call_tool(name,args)
            data = json.loads(next(c.text for c in reply.content if c.type=='text'))
            events.append({'tool':name,'arguments':args,'result':data})
            (cad/'motion-screening-log.json').write_text(json.dumps(events,indent=2),encoding='utf-8')
            if reply.isError or data.get('ok') is False:
                raise RuntimeError(data)
            return data
        async def transforms(items):
            for i in range(0,len(items),10):
                await call('set_component_transforms',transforms=items[i:i+10])
        await call('open_assembly',path=str(cad/'piano25_system_v2.sldasm'))
        try:
            for label, mode in [('all_half','half'),('all_down','full'),('white_down','white'),('black_down','black')]:
                changes = []
                for key in keys:
                    black = key['black']
                    f = .5 if mode=='half' else 1 if mode=='full' else int(black == (mode=='black'))
                    lever = 160-((105 if black else 25)-2.5)
                    lo,hi = 0,.1
                    for _ in range(70):
                        q = (lo+hi)/2
                        c = .2+lever*math.sin(q)-12.6*(1-math.cos(q))
                        if c<2.7:lo=q
                        else:hi=q
                    q=(lo+hi)/2*f
                    compression=.2+lever*math.sin(q)-12.6*(1-math.cos(q))
                    stem=stems[key['pitch']]
                    changes += [
                        {'name':key['name'],'x_mm':key['x'],'y_mm':160*(1-math.cos(q)),
                         'z_mm':35-160*math.sin(q),'rx_deg':math.degrees(q)},
                        {'name':stem['name'],'x_mm':stem['x'],'y_mm':stem['y'],
                         'z_mm':21.8-compression,'rx_deg':0,'rz_deg':stem.get('rz',0)},
                    ]
                await transforms(changes)
                await call('rebuild')
                result=await call('check_interference')
                cases.append({'case':label,**result})
                (cad/'motion-screening-checks.json').write_text(json.dumps(cases,indent=2),encoding='utf-8')
                print('NATIVE_POSE',label,result['count'],flush=True)
                await call('close_inactive_documents')
        finally:
            restore = [{'name':c['name'],'x_mm':c['x'],'y_mm':c['y'],'z_mm':c['z'],'rx_deg':0,'rz_deg':c.get('rz',0)}
                       for c in comps if c['role'] in ('key','actuator_envelope')]
            await transforms(restore)
            await call('rebuild')
            final=await call('check_interference')
            (cad/'final-rest-native-check.json').write_text(json.dumps(final,indent=2),encoding='utf-8')
            await call('save_assembly',path=str(cad/'piano25_system_v2.sldasm'))
            print('FINAL_REST',final['count'],flush=True)
        result={'status':'FOUR_NOMINAL_POSES_SCREENING_NOT_FULL_ACCEPTANCE',
                'cases':cases,'final_rest':final,
                'all_zero_interference':len(cases)==4 and all(c['count']==0 for c in cases) and final['count']==0,
                'nominal_terminal_connector_harness_included':
                    all(any(c['role']==role for c in comps) for role in ('electrical_fit','peg_fit','harness_clearance')),
                'native_components':len(comps),
                'exact_vendor_terminal_connector_harness_geometry_tested':False,
                'tolerance_tested':False,'physical_tested':False}
        (folder/'tests/native_motion_screening.json').write_text(json.dumps(result,indent=2),encoding='utf-8')
        print(result['status'],flush=True)


asyncio.run(main())
