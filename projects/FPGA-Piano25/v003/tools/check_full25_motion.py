"""Resume verification of the saved full assembly without rebuilding its parts."""
import argparse, asyncio, json, math, time
from pathlib import Path
from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

p=argparse.ArgumentParser();p.add_argument('--server',required=True)
p.add_argument('--cad',default='E:/FPGA_CAD/Piano25_v003');a=p.parse_args()
cad=Path(a.cad);components=json.loads((cad/'components.json').read_text())
keys=json.loads((cad/'keys.json').read_text());extras=[c for c in components if c['role'] in ('spring_envelope','upper_washer')]
events=[]

def angle(black):
    lever,height,drop=(65,20,7) if black else (145,8,9)
    lo,hi=0,.3
    for _ in range(60):
        q=(lo+hi)/2
        if lever*math.sin(q)+height*(1-math.cos(q))<drop:lo=q
        else:hi=q
    return (lo+hi)/2

async def main():
    async with stdio_client(StdioServerParameters(command=a.server,args=[])) as (r,w):
        async with ClientSession(r,w) as session:
            await session.initialize()
            async def call(tool,**kwargs):
                start=time.monotonic();reply=await session.call_tool(tool,kwargs)
                data=json.loads(next(c.text for c in reply.content if c.type=='text'))
                events.append({'tool':tool,'arguments':kwargs,'result':data,'elapsed_s':round(time.monotonic()-start,3)})
                (cad/'full25-motion-mcp-log.json').write_text(json.dumps(events,indent=2),encoding='utf-8')
                if reply.isError or data.get('ok') is False:raise RuntimeError(f'{tool}: {data}')
                return data
            async def transforms(items):
                for start in range(0,len(items),10):
                    await call('set_component_transforms',transforms=items[start:start+10])
            async def pose(fracs):
                items=[]
                for k,f in zip(keys,fracs):
                    q=angle(k['black'])*f
                    items.append({'name':k['name'],'x_mm':k['x'],'y_mm':160*(1-math.cos(q)),
                                  'z_mm':35-160*math.sin(q),'rx_deg':math.degrees(q)})
                await transforms(items)
            async def restore():
                await pose([0]*25)
                await transforms([{'name':c['name'],'x_mm':c['x'],'y_mm':c['y'],'z_mm':c['z']} for c in extras])
                await call('rebuild');await call('save_assembly',path=str(cad/'piano25_wood.sldasm'))
                await call('close_inactive_documents')

            await call('open_assembly',path=str(cad/'piano25_wood.sldasm'))
            await call('close_inactive_documents')
            await restore()
            rest=await call('check_interference');await call('close_inactive_documents')
            (cad/'rest-native-check.json').write_text(json.dumps(rest,indent=2),encoding='utf-8')
            assert rest['count']==0,rest
            print('RESTORED_FULL25_REST_PASS',flush=True)
            cases=[]
            try:
                await transforms([{'name':c['name'],'x_mm':-200-25*i,'y_mm':-200,'z_mm':-200} for i,c in enumerate(extras)])
                states=[('all_half',[.5]*25),('all_down',[1]*25),
                        ('white_down',[0 if k['black'] else 1 for k in keys]),
                        ('black_down',[1 if k['black'] else 0 for k in keys]),
                        ('alternating',[i%2 for i in range(25)])]
                states += [(f'pitch_{i}_alone',[int(j==i) for j in range(25)]) for i in range(25)]
                allowed={frozenset((k['name'],c['name'])) for k in keys for c in components
                         if c['part']==('black_felt' if k['black'] else 'white_felt') and c['x']==k['x']}
                for label,fracs in states:
                    await pose(fracs);await call('rebuild');result=await call('check_interference')
                    expected=[];unexpected=[]
                    for item in result.get('interferences',[]):
                        target=expected if frozenset(item['components']) in allowed and item['volume_mm3']<=.05 else unexpected
                        target.append(item)
                    case={'case':label,'fractions':fracs,'native_count':result['count'],
                          'expected_compliant_contacts':expected,'unexpected_count':len(unexpected),
                          'unexpected_interferences':unexpected}
                    cases.append(case)
                    (cad/'full25-motion-checks.json').write_text(json.dumps(cases,indent=2),encoding='utf-8')
                    await call('close_inactive_documents')
                    print('CASE',label,'raw',result['count'],'unexpected',len(unexpected),flush=True)
            finally:
                await restore()
            final_rest=await call('check_interference');await call('close_inactive_documents')
            assert final_rest['count']==0,final_rest
            (cad/'final-rest-native-check.json').write_text(json.dumps(final_rest,indent=2),encoding='utf-8')
            assert len(cases)==30 and all(c['unexpected_count']==0 for c in cases)
            print('PASS_FULL25_REST_AND_30_MOTION_CASES',flush=True)

asyncio.run(main())
