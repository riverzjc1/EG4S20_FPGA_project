"""Reopen native assembly and check actual rotation about the steel axle.

Rigid spring and switch actuator envelopes overlap during intended compression;
these contacts are classified explicitly, all other pairs must stay clear.
"""
import asyncio,json,math
from pathlib import Path
from mcp import ClientSession,StdioServerParameters
from mcp.client.stdio import stdio_client
ROOT=Path('E:/FPGA_CAD/Piano25_Acompact_v006')
SERVER='E:/FPGA_CAD/tools/SolidWorks-MCP-hjbaard/.venv/Scripts/solidworks-mcp.exe'
async def main():
  meta=json.loads((ROOT/'assembly_components.json').read_text(encoding='utf-8'))
  keys=meta['keys'];kinds={r['result']['component']['name']:r['stem'] for r in meta['inserted']}
  results={}
  async with stdio_client(StdioServerParameters(command=SERVER,args=[])) as (r,w):
    async with ClientSession(r,w) as client:
      await client.initialize()
      async def call(name,**kw):
        rep=await client.call_tool(name,kw);d=json.loads(next(c.text for c in rep.content if c.type=='text'))
        if rep.isError or d.get('ok') is False:raise RuntimeError((name,d))
        print(name,d.get('count',''),flush=True);return d
      await call('open_assembly',path=str(ROOT/'piano25_functional_v006.SLDASM'))
      results['components']=await call('list_components')
      results['bbox']=await call('get_assembly_bounding_box')
      def pose(key,fraction):
        theta=key['theta_rad']*fraction
        # Global origin = pivot + Rx(theta)*(0,-122,-3.5).
        return {'name':key['result']['component']['name'],'x_mm':key['x'],
          'y_mm':122-122*math.cos(theta)+3.5*math.sin(theta),
          'z_mm':21.5-122*math.sin(theta)-3.5*math.cos(theta),
          'rx_deg':math.degrees(theta)}
      try:
        for label,fraction,select in [('rest',0,lambda k:True),('half_all',.5,lambda k:True),
          ('down_all',1,lambda k:True),('white_only',1,lambda k:k['kind']=='white'),
          ('black_only',1,lambda k:k['kind']=='black')]:
          await call('set_component_transforms',transforms=[pose(k,fraction if select(k) else 0) for k in keys])
          await call('rebuild')
          raw=await call('check_interference');expected=[];unexpected=[]
          for p in raw['interferences']:
            types=[kinds[n] for n in p['components']]
            keytypes=[t for t in types if t.startswith(('white_','black_'))]
            if fraction and len(keytypes)==1 and any(t in ('switch','spring_envelope') for t in types):
              p['classification']='INTENDED_RIGID_ACTUATOR_OR_SPRING_COMPRESSION';expected.append(p)
            else:unexpected.append(p)
          results[label]={'raw':raw,'expected':expected,'unexpected':unexpected}
          if label=='down_all':
              await call('save_assembly',path=str(ROOT/'piano25_pressed_v006.SLDASM'))
              await call('export',path=str(ROOT/'piano25_pressed_v006.step'),file_format='step')
          (ROOT/'motion_audit.json').write_text(json.dumps(results,ensure_ascii=False,indent=2),encoding='utf-8')
          print('POSE',label,'unexpected',len(unexpected),'expected',len(expected),flush=True)
      finally:
        await call('set_component_transforms',transforms=[pose(k,0) for k in keys])
        await call('rebuild')
        await call('save_assembly',path=str(ROOT/'piano25_functional_v006.SLDASM'))
        await call('screenshot',path=str(ROOT/'piano25_functional_v006.png'))
      results['status']='PASS_NOMINAL_ONLY' if all(not results[k]['unexpected'] for k in ['rest','half_all','down_all','white_only','black_only']) else 'FAIL'
      (ROOT/'motion_audit.json').write_text(json.dumps(results,ensure_ascii=False,indent=2),encoding='utf-8')
      print('RESULT',results['status'],flush=True)
asyncio.run(main())
