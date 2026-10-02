"""Re-export final STL parts preserving origins and compare against native CAD."""
import argparse
import asyncio
import json
import os
import struct
from pathlib import Path

from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

parser = argparse.ArgumentParser()
parser.add_argument('--server', required=True)
parser.add_argument('--cad', default='E:/FPGA_CAD/Piano25_v002')
args = parser.parse_args()
out = Path(args.cad)
results = []


async def main():
    async with stdio_client(StdioServerParameters(command=args.server, args=[])) as (r, w):
        async with ClientSession(r, w) as session:
            await session.initialize()

            async def call(tool, **kwargs):
                rep = await session.call_tool(tool, kwargs)
                data = json.loads(next(c.text for c in rep.content if c.type == 'text'))
                if data.get('ok') is False:
                    raise RuntimeError(str(data))
                return data

            # Component parts referenced by an open assembly cannot always be
            # exported through SaveAs3. Close the verification assembly and its
            # separately loaded component documents before serial part export.
            for assembly in ('seam3_validation.sldasm', 'trial5_mechanism.sldasm'):
                path = out / assembly
                if path.exists():
                    await call('open_assembly', path=str(path))
                    await call('close_inactive_documents')
                    await call('close_part')
                    break

            for part in out.glob('*.sldprt'):
                if part.stem == 'frame_wip' or part.name.startswith('~$'):
                    continue
                await call('open_part', path=str(part))
                native = (await call('get_bounding_box'))['bounding_box_mm']
                stl = out / f'{part.stem}.stl'
                # A fresh path proves that an export was written. This avoids
                # the MCP same-name mtime guard rejecting an unchanged STL.
                staged = out / f'origincheck_{part.stem}_{os.getpid()}.stl'
                await call('export', path=str(staged), file_format='stl')
                await call('close_part')
                staged.replace(stl)

                raw = stl.read_bytes()
                count = struct.unpack_from('<I', raw, 80)[0]
                points = [
                    struct.unpack_from('<3f', raw, 84 + 50 * i + 12 + 12 * j)
                    for i in range(count)
                    for j in range(3)
                ]
                low = [min(v[j] for v in points) for j in range(3)]
                high = [max(v[j] for v in points) for j in range(3)]
                assert all(abs(x-y) < .025 for x, y in zip(low, native['min_mm'])), (
                    part.name, low, native)
                assert all(abs(x-y) < .025 for x, y in zip(high, native['max_mm'])), (
                    part.name, high, native)
                results.append({
                    'part': part.stem,
                    'native': native,
                    'stl_min_mm': low,
                    'stl_max_mm': high,
                    'pass': True,
                })
                print('PASS native/STL origin:', part.stem, flush=True)
                (out / 'stl-origin-checks.json').write_text(
                    json.dumps(results, indent=2), encoding='utf-8')


asyncio.run(main())
