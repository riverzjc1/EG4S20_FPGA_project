"""Two representative 3 mm presses in SolidWorks; restore after each check."""
import asyncio
import json
from pathlib import Path
from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

root = Path('E:/FPGA_CAD/Piano25_Acompact_v005c')
server = 'E:/FPGA_CAD/tools/SolidWorks-MCP-hjbaard/.venv/Scripts/solidworks-mcp.exe'

async def main():
    output = []
    async with stdio_client(StdioServerParameters(command=server, args=[])) as (r, w):
        async with ClientSession(r, w) as client:
            await client.initialize()

            async def call(tool, **kwargs):
                reply = await client.call_tool(tool, kwargs)
                data = json.loads(next(c.text for c in reply.content if c.type == 'text'))
                if reply.isError or data.get('ok') is False:
                    raise RuntimeError(f'{tool}: {data}')
                return data

            await call('open_assembly', path=str(root / 'piano25_v005c_layout.sldasm'))
            output.append({'stage': 'rest', 'result': await call('check_interference')})
            components = (await call('list_components'))['components']
            cases = [('B0_module2', 114, 0), ('W0_module2', 123.5, 0)]
            for label, x, y in cases:
                matches = [c for c in components if c['position_mm'][:2] == [x, y]
                           and ('black_key' in c['name'] if label.startswith('B') else 'white_' in c['name'])]
                if len(matches) != 1:
                    raise RuntimeError(f'Could not resolve {label}: {matches}')
                name = matches[0]['name']
                try:
                    await call('set_component_transform', name=name, x_mm=x, y_mm=y, z_mm=15)
                    output.append({'stage': label + '_3mm',
                                   'result': await call('check_interference')})
                finally:
                    await call('set_component_transform', name=name, x_mm=x, y_mm=y, z_mm=18)
            output.append({'stage': 'restored', 'result': await call('check_interference')})
            await call('save_assembly', path=str(root / 'piano25_v005c_layout.sldasm'))

    (root / 'press_interference_audit.json').write_text(
        json.dumps(output, ensure_ascii=False, indent=2), encoding='utf-8')
    print(json.dumps(output, ensure_ascii=False, indent=2))

asyncio.run(main())

