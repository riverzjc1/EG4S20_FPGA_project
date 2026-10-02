"""Project-scoped SolidWorks MCP command line; no mouse/keyboard automation.

Usage: native_mcp_cli.py get_status '{}'
Each process owns only its stdio adapter, never kills the running CAD application.
"""
import argparse
import asyncio
import json
import sys
from pathlib import Path
from datetime import timedelta
from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

p=argparse.ArgumentParser()
p.add_argument('tool')
p.add_argument('arguments',nargs='?',default='{}')
p.add_argument('--timeout',type=int,default=25)
p.add_argument('--output',help='Save generated native readback JSON, not source code')
p.add_argument('--open-saved-assembly',action='store_true',help='Open only isolated v2 assembly before a read-only query')
a=p.parse_args()

async def main():
    adapter=Path(__file__).with_name('solidworks_isolated_server.py')
    async with stdio_client(StdioServerParameters(command=sys.executable,args=[str(adapter)])) as (r,w):
        async with ClientSession(r,w,read_timeout_seconds=timedelta(seconds=a.timeout)) as s:
            await s.initialize()
            if a.open_saved_assembly:
                if a.tool not in ('list_components','check_interference','get_status'):
                    raise RuntimeError('Assembly setup allowed only for scoped read-only queries')
                opened=await s.call_tool('open_assembly',{'path':'E:/FPGA_CAD/Piano25_system_v2/piano25_system_v2.sldasm'})
                state=json.loads(next(c.text for c in opened.content if c.type=='text'))
                if opened.isError or state.get('ok') is False: raise RuntimeError(state)
            reply=await s.call_tool(a.tool,json.loads(a.arguments))
            data=json.loads(next(c.text for c in reply.content if c.type=='text'))
            if a.output:
                target=Path(a.output).resolve()
                roots=[Path('E:/FPGA_CAD/Piano25_system_v2').resolve(),Path(__file__).resolve().parents[1]]
                if not any(target.is_relative_to(root) for root in roots):
                    raise RuntimeError('Readback output must remain within isolated v2')
                target.write_text(json.dumps(data,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
                print(json.dumps({'ok':data.get('ok'),'tool':a.tool,'output':str(target)},ensure_ascii=False),flush=True)
            else:
                print(json.dumps(data,ensure_ascii=False,indent=2),flush=True)
            if reply.isError or data.get('ok') is False: raise RuntimeError(data)

if __name__=='__main__': asyncio.run(main())
