"""Native v2 refinement, isolated files only; no physical acceptance claim.

Adds real drill positions, switch pin/peg envelopes, connector/plug and cable
clearance envelopes. All dimensions are world mm; raw EasyEDA mil origins are
not copied into mechanical CAD. Existing pre-refinement files are backed up.
"""
import asyncio, hashlib, json, shutil, sys
from datetime import datetime
from pathlib import Path
from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

ROOT = Path('E:/FPGA_CAD/Piano25_system_v2')
ARCH = Path(__file__).resolve().parents[1]
PLAN = json.loads((ARCH/'scan_board_plan.json').read_text())

def rect(a,b,c,d): return [[a,b],[c,b],[c,d],[a,d]]

async def main():
    backup=ROOT/'before_electrical_fit_20260929'
    backup.mkdir(exist_ok=True)
    for p in ROOT.iterdir():
        if p.is_file() and not p.name.startswith('~$') and p.suffix.lower() in ('.sldprt','.sldasm','.step','.stl','.json'):
            if not (backup/p.name).exists(): shutil.copy2(p,backup/p.name)
    events=[]
    run_log=ROOT/f'electrical-fit-native-log-{datetime.now():%Y%m%d-%H%M%S}.json'
    async with stdio_client(StdioServerParameters(command=sys.executable,args=[str(Path(__file__).with_name('solidworks_isolated_server.py'))])) as (r,w):
      async with ClientSession(r,w) as s:
        await s.initialize()
        async def call(tool_name,**args):
            print('CALL',tool_name,args.get('name',args.get('path','')),flush=True)
            reply=await s.call_tool(tool_name,args)
            d=json.loads(next(c.text for c in reply.content if c.type=='text'))
            events.append({'tool':tool_name,'arguments':args,'result':d})
            run_log.write_text(json.dumps(events,indent=2))
            if reply.isError or d.get('ok') is False: raise RuntimeError(f'{tool_name}: {d}')
            return d
        async def finish(name):
            await call('rebuild'); await call('save_part',path=str(ROOT/f'{name}.sldprt'))
            for ext in ('step','stl'): await call('export',path=str(ROOT/f'{name}.{ext}'),file_format=ext)
            await call('close_part'); print('SAVED',name,flush=True)
        async def envelope(name,profiles):
            await call('new_part')
            for i,(points,z,depth) in enumerate(profiles):
                if i==0:
                    await call('add_extruded_profile',points_mm=points,depth_mm=depth,name='NominalEnvelopeNotExactVendorSTEP')
                else:
                    await call('add_extruded_profile_on_face',points_mm=[[x,y,z] for x,y in points],face='-z' if depth<0 else '+z',depth_mm=abs(depth),name=f'Envelope_{i}')
            await finish(name)
        # Pegs extend below the PCB seating face. Reliefs cut only v2 support rails.
        for name in ('frame_common_v2','frame_first_v2','frame_last_v2'):
            marker=ROOT/f'{name}-peg-relief.done'
            if not marker.exists():
                await call('open_part',path=str(ROOT/f'{name}.sldprt'))
                for x,y in [(x,19.92) for x in (11,33,55)]+[(x,99.92) for x in (0,22,44,66)]:
                    await call('add_hole_on_face',diameter_mm=2.4,face='+z',x_mm=x,y_mm=y,z_mm=10,name='SwitchPegClearance')
                await finish(name); marker.touch()
        # Native seating PCB, with every electrical and mechanical switch hole.
        marker=ROOT/'pcb-drills.done'
        if not marker.exists():
            await call('open_part',path=str(ROOT/'pcb_system_v2_envelope.sldprt'))
            holes=[]
            for sw in PLAN['switches']:
                x,y=sw['center_world_mm']
                holes += [(x,y,3.900018),(x,y-5.08,1.900022),(x,y+5.08,1.900022),
                          (x-2.54,y+3.81,1.5),(x-5.08,y-2.54,1.5)]
            for d in PLAN['diodes']:
                x,y=d['candidate_center_world_mm']; holes += [(x-3.5,y,.73),(x+3.5,y,.73)]
            for c in range(5): holes += [(210+12*c-5.15,65,.8),(210+12*c+5.15,65,.8)]
            holes += [(165+13.75-2.5*i,84,1.0) for i in range(12)]
            for i,(x,y,d) in enumerate(holes):
                await call('add_hole_on_face',diameter_mm=d,face='+z',x_mm=x,y_mm=y,z_mm=1.6,name=f'NativeFootprintDrill_{i}')
                if i%20==19: print('PCB_DRILLS',i+1,len(holes),flush=True)
            await finish('pcb_system_v2_envelope'); marker.touch()
        # Disconnected bosses are kept as one multi-body envelope part, never fused
        # into PCB or housing. Solder fillet reserves are under the PCB, not in it.
        async def terminals(name,positions,width,depth):
            await call('new_part')
            for i,(x,y) in enumerate(positions):
                await call('add_extruded_profile',points_mm=rect(x-width/2,y-width/2,x+width/2,y+width/2),depth_mm=depth,name=f'PinEnvelope_{i}')
            await finish(name)
        # Positive extrusion starts at Z0; insertion at board bottom - pin depth.
        if not (ROOT/'switch_underpcb_envelope.sldprt').exists():
            await terminals('switch_underpcb_envelope',[(-2.54,3.81),(-5.08,-2.54)],1.1,1.25)
        # Separate true circular proxies: a 1.7-square center peg would understate
        # the actual 3.8 mm central post, and square auxiliary corners overstate it.
        for part,diameter in [('switch_center_peg_envelope',3.8),('switch_aux_peg_envelope',1.7)]:
            if not (ROOT/f'{part}.sldprt').exists():
                await call('new_part')
                await call('add_disc',diameter_mm=diameter,thickness_mm=2.3,name='NominalPegEnvelopeNotVendorSTEP')
                await finish(part)
        if not (ROOT/'diode_fit_envelope.sldprt').exists():
            await envelope('diode_fit_envelope',[(rect(-2.05,-.9,2.05,.9),0,1.8)])
            await terminals('diode_underpcb_envelope',[(-3.5,0),(3.5,0)],.5,1.25)
        if not (ROOT/'resistor_fit_envelope.sldprt').exists():
            await envelope('resistor_fit_envelope',[(rect(-3.15,-1.2,3.15,1.2),0,2.4)])
            await terminals('resistor_underpcb_envelope',[(-5.15,0),(5.15,0)],.6,1.25)
        if not (ROOT/'jst12_fit_envelope.sldprt').exists():
            await envelope('jst12_fit_envelope',[(rect(-16.2,-9.2,16.2,2.3),0,6.1)])
            await terminals('jst12_underpcb_envelope',[(13.75-2.5*i,0) for i in range(12)],.64,1.25)
            await envelope('jst12_plug_clearance',[(rect(-16.2,-19.2,16.2,-9.2),0,6.1)])
            await envelope('harness_side_exit_clearance',[(rect(160,60,340,64),0,4)])
        comps=json.loads((ROOT/'components.json').read_text())
        await call('open_assembly',path=str(ROOT/'piano25_system_v2.sldasm'))
        # Preserve pitch/name mapping and rotate actuator proxies to real footprint.
        transforms=[{'name':c['name'],'x_mm':c['x'],'y_mm':c['y'],'z_mm':c['z'],'rz_deg':90} for c in comps if c['role']=='actuator_envelope']
        for i in range(0,len(transforms),10): await call('set_component_transforms',transforms=transforms[i:i+10])
        for c in comps:
            if c['role']=='actuator_envelope': c['rz']=90
        async def insert(part,x,y,z,role,**meta):
            rep=await call('insert_component',path=str(ROOT/f'{part}.sldprt'),x_mm=x,y_mm=y,z_mm=z,fixed=True)
            comps.append({'part':part,'x':x,'y':y,'z':z,'role':role,'name':rep['component']['name'],**meta})
        if not any(c['role']=='electrical_fit' for c in comps):
            for sw in PLAN['switches']:
                x,y=sw['center_world_mm']
                await insert('switch_underpcb_envelope',x,y,8.75,'electrical_fit',ref=sw['ref'])
                await insert('switch_center_peg_envelope',x,y,7.7,'peg_fit',ref=sw['ref'])
                for dy in (-5.08,5.08):
                    await insert('switch_aux_peg_envelope',x,y+dy,7.7,'peg_fit',ref=sw['ref'])
            for d in PLAN['diodes']:
                x,y=d['candidate_center_world_mm']
                await insert('diode_fit_envelope',x,y,11.6,'electrical_fit',ref=d['ref'])
                await insert('diode_underpcb_envelope',x,y,8.75,'electrical_fit',ref=d['ref'])
            for i in range(5):
                await insert('resistor_fit_envelope',210+12*i,65,11.6,'electrical_fit',ref=f'R{i+1}')
                await insert('resistor_underpcb_envelope',210+12*i,65,8.75,'electrical_fit',ref=f'R{i+1}')
            await insert('jst12_fit_envelope',165,84,11.6,'electrical_fit',ref='J1')
            await insert('jst12_underpcb_envelope',165,84,8.75,'electrical_fit',ref='J1')
            await insert('jst12_plug_clearance',165,84,11.6,'harness_clearance')
            await insert('harness_side_exit_clearance',0,0,18,'harness_clearance')
        (ROOT/'components.json').write_text(json.dumps(comps,indent=2))
        await call('rebuild'); check=await call('check_interference')
        (ROOT/'electrical-fit-rest.json').write_text(json.dumps(check,indent=2))
        await call('save_assembly',path=str(ROOT/'piano25_system_v2.sldasm'))
        await call('export',path=str(ROOT/'piano25_system_v2.step'),file_format='step')
        await call('close_inactive_documents')
        print('ELECTRICAL_FIT_REST',len(comps),check,flush=True)

asyncio.run(main())
