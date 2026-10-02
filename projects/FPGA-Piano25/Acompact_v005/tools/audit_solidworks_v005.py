"""Reopen saved v005 native assembly and record nominal SolidWorks interference."""
import asyncio
import json
from pathlib import Path
from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

root = Path('E:/FPGA_CAD/Piano25_Acompact_v005c')
server = 'E:/FPGA_CAD/tools/SolidWorks-MCP-hjbaard/.venv/Scripts/solidworks-mcp.exe'

async def main():
    result = {}
    async with stdio_client(StdioServerParameters(command=server, args=[])) as (r, w):
        async with ClientSession(r, w) as client:
            await client.initialize()
            for name, params in [('get_status', {}),
                                 ('open_assembly', {'path': str(root / 'piano25_v005c_layout.sldasm')}),
                                 ('get_assembly_bounding_box', {}),
                                 ('check_interference', {})]:
                reply = await client.call_tool(name, params)
                data = json.loads(next(c.text for c in reply.content if c.type == 'text'))
                result[name] = data
                print(json.dumps({'tool': name, 'result': data}, ensure_ascii=False), flush=True)
                if reply.isError or data.get('ok') is False:
                    break
    (root / 'nominal_interference_audit.json').write_text(
        json.dumps(result, ensure_ascii=False, indent=2), encoding='utf-8')

asyncio.run(main())

