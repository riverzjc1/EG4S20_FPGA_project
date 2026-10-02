"""Small, serialized MCP probes; do not change Windows/.NET settings."""
import argparse
import asyncio
import json
from pathlib import Path
from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

p = argparse.ArgumentParser()
p.add_argument('mode', choices=['status', 'disc', 'box', 'assembly'])
p.add_argument('--server', required=True)
p.add_argument('--cad', default='E:/FPGA_CAD/Piano25_v003')
a = p.parse_args()

async def main():
    async with stdio_client(StdioServerParameters(command=a.server,args=[])) as (r,w):
        async with ClientSession(r,w) as session:
            await session.initialize()
            calls = [('get_status', {})]
            if a.mode == 'disc':
                calls += [('new_part', {}), ('add_disc', {'diameter_mm':3,
                          'thickness_mm':12,'name':'ProbeM3x12Shank'}),
                          ('rebuild', {}), ('get_bounding_box', {})]
            elif a.mode == 'box':
                calls += [('new_part', {}), ('add_box', {'width_mm':10,
                          'height_mm':10,'depth_mm':1,'name':'ProbeRectangle'}),
                          ('rebuild', {}), ('get_bounding_box', {})]
            elif a.mode == 'assembly':
                calls += [('open_assembly', {'path':str(Path(a.cad)/'piano25_wood.sldasm')}),
                          ('check_interference', {}), ('close_inactive_documents', {}),
                          ('save_assembly', {'path':str(Path(a.cad)/'piano25_wood.sldasm')}),
                          ('get_status', {})]
            for name, arguments in calls:
                reply=await session.call_tool(name,arguments)
                data=json.loads(next(c.text for c in reply.content if c.type=='text'))
                print(json.dumps({'tool':name,'result':data}),flush=True)
                if reply.isError or data.get('ok') is False:
                    raise RuntimeError(data)
                if a.mode=='assembly' and name=='check_interference':
                    assert data['count']==0,data
                    (Path(a.cad)/'final-rest-native-check.json').write_text(json.dumps(data,indent=2),encoding='utf-8')

asyncio.run(main())
