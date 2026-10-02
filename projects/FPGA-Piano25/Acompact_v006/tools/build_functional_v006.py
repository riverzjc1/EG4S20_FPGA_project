"""Native SolidWorks mechanical revision; PCB v005 interface stays frozen.

Runs the installed SolidWorks MCP through stdio, never mouse automation.
All dimensions are millimetres. CAD is a prototype pending switch/spring trials.
"""
import asyncio, json, math, argparse, sys, subprocess, shutil
from pathlib import Path
from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

ROOT = Path('E:/FPGA_CAD/Piano25_Acompact_v006')
SERVER = 'E:/FPGA_CAD/tools/SolidWorks-MCP-hjbaard/.venv/Scripts/solidworks-mcp.exe'
parser = argparse.ArgumentParser()
parser.add_argument('--only', default='all')
args = parser.parse_args()
ROOT.mkdir(parents=True, exist_ok=True)
if args.only=='all':
    originals={'pcb_envelope_v006':'E:/FPGA_CAD/Piano25_Acompact_v005c/pcb_envelope_c.SLDPRT',
      'jst_xh6_envelope_v006':'E:/FPGA_CAD/Piano25_Acompact_v005d/jst_xh6_envelope_v005d.SLDPRT',
      'dip16_socket_envelope_v006':'E:/FPGA_CAD/Piano25_Acompact_v005d/dip16_socket_envelope_v005d.SLDPRT',
      'm3_head_envelope_v006':'E:/FPGA_CAD/Piano25_Acompact_v005d/m3_head_envelope_v005d.SLDPRT'}
    for stem,source in originals.items():
        if not (ROOT/f'{stem}.SLDPRT').exists():shutil.copy2(source,ROOT/f'{stem}.SLDPRT')
    for phase in ('keys','base','cover','assembly'):
        subprocess.run([sys.executable,__file__,'--only',phase],check=True)
    raise SystemExit(0)
events = []
parts = json.loads((ROOT/'part_audit.json').read_text(encoding='utf-8')) if (ROOT/'part_audit.json').exists() else {}
black_after = {0, 1, 3, 4, 5, 7, 8, 10, 11, 12}

def rect(x1,y1,x2,y2,z=None):
    p = [[x1,y1],[x2,y1],[x2,y2],[x1,y2]]
    return p if z is None else [v+[z] for v in p]

async def main():
    async with stdio_client(StdioServerParameters(command=SERVER,args=[])) as (r,w):
      async with ClientSession(r,w) as client:
        await client.initialize()
        async def call(tool_name, **kw):
            reply = await client.call_tool(tool_name,kw)
            data = json.loads(next(c.text for c in reply.content if c.type=='text'))
            events.append({'tool':tool_name,'args':kw,'result':data})
            (ROOT/'build_log.json').write_text(json.dumps(events,ensure_ascii=False,indent=2),encoding='utf-8')
            if reply.isError or data.get('ok') is False:
                raise RuntimeError(f'{tool_name}: {data}')
            print(tool_name,kw.get('name',kw.get('path','')),flush=True)
            return data
        async def finish(stem, printable=True):
            await call('rebuild')
            box=await call('get_bounding_box')
            mass=await call('get_mass_properties')
            await call('save_part',path=str(ROOT/f'{stem}.SLDPRT'))
            await call('export',path=str(ROOT/f'{stem}.step'),file_format='step')
            if printable:
                await call('export',path=str(ROOT/f'{stem}.stl'),file_format='stl',quality='fine')
            parts[stem]={'box':box,'mass':mass,'printable':printable}
            (ROOT/'part_audit.json').write_text(json.dumps(parts,ensure_ascii=False,indent=2),encoding='utf-8')
            await call('close_part')
        async def start(stem):
            if (ROOT/f'{stem}.SLDPRT').exists():
                print('SKIP',stem,flush=True)
                return False
            await call('new_part')
            return True
        await call('get_status')
        if args.only=='status': return
        if args.only in ('all','keys'):
          for l in (0,1):
            for rr in (0,1):
              stem=f'white_L{l}_R{rr}'
              if not await start(stem): continue
              a=-3 if l else -9.25; b=4 if rr else 9.25
              poly=[[-9.25,0],[9.25,0],[9.25,45],[b,45],[b,108],[2.75,108],[2.75,142],[-2.75,142],[-2.75,108],[a,108],[a,45],[-9.25,45]]
              clean=[]
              for p in poly:
                if not clean or p!=clean[-1]:clean.append(p)
              await call('add_extruded_profile',points_mm=clean,depth_mm=7,name='KeyAndHingeTail')
              await call('cut_profile_on_face',points_mm=rect(-7.5,2,7.5,41,0),face='-z',depth_mm=4.8,name='FrontLighteningPocket')
              await call('cut_profile_on_face',points_mm=rect(-1.2,50,1.2,104,0),face='-z',depth_mm=4.5,name='StemLighteningPocket')
              await call('add_extruded_profile_on_face',points_mm=rect(-1.8,40,1.8,54,0),face='-z',depth_mm=2.2,name='LongLeverContactRail_H2p2')
              await call('add_hole_on_face',diameter_mm=3.2,face='+x',x_mm=2.75,y_mm=122,z_mm=3.5,name='SteelAxle_D3_Clearance')
              await call('add_hole_on_face',diameter_mm=4.4,face='+z',x_mm=0,y_mm=136,z_mm=7,depth_mm=0.5,name='ReturnSpringSeat')
              await finish(stem)
          for offset in (0,3):
              stem=f'black_offset{offset}'
              if not await start(stem): continue
              await call('add_extruded_profile',points_mm=[[-5,46.5],[5,46.5],[5,106],[2.75,106],[2.75,142],[-2.75,142],[-2.75,106],[-5,106]],depth_mm=7,name='BlackKeyAndTail')
              await call('add_extruded_profile_on_face',points_mm=rect(-5,46.5,5,100,7),face='+z',depth_mm=8,name='RaisedBlackCap')
              # Hollow most of the cap; the solid bridge at y=70..78 carries the actuator.
              for n,y1,y2 in [('Front',48.5,69),('Rear',79,98)]:
                  await call('cut_profile_on_face',points_mm=rect(-3.2,y1,3.2,y2,0),face='-z',depth_mm=12.5,name=n+'LighteningPocket')
              await call('add_extruded_profile_on_face',points_mm=rect(offset-1.8,70,offset+1.8,84,0),face='-z',depth_mm=2.2,name=f'LongLeverContactRail_X{offset}_H2p2')
              await call('add_hole_on_face',diameter_mm=3.2,face='+x',x_mm=2.75,y_mm=122,z_mm=3.5,name='SteelAxle_D3_Clearance')
              await call('add_hole_on_face',diameter_mm=4.4,face='+z',x_mm=0,y_mm=136,z_mm=7,depth_mm=0.5,name='ReturnSpringSeat')
              await finish(stem)
        if args.only=='rails':
          for stem in [f'white_L{l}_R{rr}' for l in (0,1) for rr in (0,1)]+['black_offset0','black_offset3']:
              await call('open_part',path=str(ROOT/f'{stem}.SLDPRT'))
              offset=3 if stem=='black_offset3' else 0
              y1,y2=(40,54) if stem.startswith('white') else (70,84)
              await call('add_extruded_profile_on_face',points_mm=rect(offset-1.8,y1,offset+1.8,y2,0),face='-z',depth_mm=2.2,name='LongLeverContactRail_Final')
              await finish(stem)
        if args.only in ('all','base'):
          for side in ('middle','left','right'):
              stem='base_'+side
              if not await start(stem): continue
              await call('add_extruded_profile',points_mm=rect(-5 if side=='left' else 0,-4,62 if side=='right' else 57,148),depth_mm=3,name='ModularBase_57x152')
              await call('add_extruded_profile_on_face',points_mm=rect(0,-4,57,-0.5,3),face='+z',depth_mm=5,name='FrontLip')
              if side!='middle':
                  x1,x2=(-5,-1.5) if side=='left' else (57.5,62)
                  await call('add_extruded_profile_on_face',points_mm=rect(x1,-4,x2,116,3),face='+z',depth_mm=18,name='OuterCheek')
              for x,y in ((3,24),(52,24),(3,112),(52,112)):
                  await call('add_boss_on_face',diameter_mm=6,face='+z',x_mm=x,y_mm=y,z_mm=3,height_mm=1,name=f'PCBSpacer_{x}_{y}')
                  await call('add_hole_on_face',diameter_mm=4,face='+z',x_mm=x,y_mm=y,z_mm=4,name=f'PCBMount_Adjustment_{x}_{y}')
              for x in (14.25,52.25):
                  await call('add_hole_on_face',diameter_mm=3.2,face='+z',x_mm=x,y_mm=146,z_mm=3,name=f'CassetteMount_{x}')
              for x in (5,52):
                for y in (10,140):
                  await call('add_hole_on_face',diameter_mm=3.2,face='+z',x_mm=x,y_mm=y,z_mm=3,name=f'Join_{x}_{y}')
              for n,(y1,y2) in enumerate(((1,18),(32,62),(66,104))):
                  await call('cut_profile_on_face',points_mm=rect(8,y1,49,y2,3),face='+z',name=f'MaterialSavingWindow_{n}')
              await finish(stem)
          stem='rear_cassette'
          if await start(stem):
              await call('add_extruded_profile',points_mm=rect(0,0,57,30),depth_mm=3,name='CassetteFloor')
              await call('add_extruded_profile_on_face',points_mm=rect(0,26,57,30,3),face='+z',depth_mm=32.5,name='RearWall')
              await call('add_extruded_profile_on_face',points_mm=[[0,26,31],[57,26,31],[57,26,35.5],[0,26,35.5]],face='-y',depth_mm=16,name='SpringRoof')
              # Roof underside is global z=34. Both 0.5mm seats give 10mm installed length.
              await call('add_extruded_profile_on_face',points_mm=[[0,26,14],[57,26,14],[57,26,15],[0,26,15]],face='-y',depth_mm=14,name='TailRestShelf_Z18')
              for x1,x2 in ((0,1.5),(55.5,57)):
                  await call('add_extruded_profile_on_face',points_mm=rect(x1,0,x2,8,3),face='+z',depth_mm=19.5,name=f'AxleBearing_{x1}')
              await call('add_hole_on_face',diameter_mm=3.2,face='+x',x_mm=57,y_mm=4,z_mm=18.5,name='CommonAxleBore')
              for n,(x1,x2) in enumerate([(0,1.8)]+[(x-1.8,x+1.8) for x in (9.5,19,28.5,38,47.5)]+[(55.2,57)]):
                  await call('add_extruded_profile_on_face',points_mm=rect(x1,14,x2,26,3),face='+z',depth_mm=22,name=f'TailSideGuide_{n}')
              for x in (4.75,14.25,23.75,33.25,42.75,52.25):
                  await call('add_hole_on_face',diameter_mm=3.2,face='+z',x_mm=x,y_mm=18,z_mm=35.5,name=f'AdjustableStop_{x}')
                  await call('add_hole_on_face',diameter_mm=4.4,face='-z',x_mm=x,y_mm=18,z_mm=31,depth_mm=0.5,name=f'SpringRoofSeat_{x}')
                  hexagon=[[x+3.349*math.cos(math.radians(60*i+7)),18+3.349*math.sin(math.radians(60*i+7)),35.5] for i in range(6)]
                  await call('cut_profile_on_face',points_mm=hexagon,face='+z',depth_mm=2.5,name=f'CaptiveM3Nut_AF5p8_{x}')
              for x in (9.5,47.5):
                  await call('add_hole_on_face',diameter_mm=3.2,face='+z',x_mm=x,y_mm=28,z_mm=35.5,name=f'CassetteFastener_{x}')
              await finish(stem)
          stem='join_strap'
          if await start(stem):
              await call('add_extruded_profile',points_mm=rect(-10,-4,10,4),depth_mm=2,name='BaseJoinStrap')
              for x in (-5,5):await call('add_hole',diameter_mm=3.2,x_mm=x,y_mm=0,name=f'JoinScrew_{x}')
              await finish(stem)
        if args.only=='cover':
          if (ROOT/'rear_cover.SLDPRT').exists():return
          await call('open_part',path=str(ROOT/'rear_cassette.SLDPRT'))
          await call('add_hole_on_face',diameter_mm=2.6,face='+z',x_mm=28.5,y_mm=28,z_mm=35.5,depth_mm=8,name='RearCover_M3Pilot')
          await finish('rear_cassette')
          if await start('rear_cover'):
              await call('add_extruded_profile',points_mm=rect(.1,0,56.9,44),depth_mm=2,name='RearCoverRoof')
              await call('add_extruded_profile_on_face',points_mm=rect(.1,0,56.9,2,0),face='-z',depth_mm=17,name='PianoRearFascia')
              await call('add_extruded_profile_on_face',points_mm=rect(25.5,40,31.5,44,0),face='-z',depth_mm=11.5,name='CoverFastenerLeg')
              await call('add_hole_on_face',diameter_mm=3.2,face='+z',x_mm=28.5,y_mm=42,z_mm=2,name='Cover_M3x20')
              await finish('rear_cover')
        if args.only=='clearance':
          for side in ('middle','left','right'):
              await call('open_part',path=str(ROOT/f'base_{side}.SLDPRT'))
              if side=='left':
                  await call('cut_profile_on_face',points_mm=rect(-1.5,-4,-.5,116,21),face='+z',depth_mm=18,name='PCBLeftEdgeClearance')
              for x,y in ((3,24),(52,24),(3,112),(52,112)):
                  await call('add_hole_on_face',diameter_mm=4,face='+z',x_mm=x,y_mm=y,z_mm=4,name=f'PCBMountAdjustment_{x}_{y}')
              await finish('base_'+side)
        if args.only in ('all','assembly'):
          if await start('kw10_long_lever_envelope'):
              await call('add_extruded_profile',points_mm=rect(-2.9,-6.4,2.9,6.4),depth_mm=6.5,name='KW10Body_Proxy')
              await call('add_extruded_profile_on_face',points_mm=rect(-1.8,-6.4,1.8,8.6,6.5),face='+z',depth_mm=3.4,name='LongLever_FreePosition')
              await call('cut_profile_through_plane',points_mm=[[0,-6.5,6.677],[0,8.6,9.9],[0,8.6,10.1],[0,-6.5,10.1]],plane='right',name='SlopedLeverEnvelope')
              await finish('kw10_long_lever_envelope',False)
          if await start('spring_envelope'):
              await call('add_disc',diameter_mm=4,thickness_mm=10,name='CompressedSpringEnvelope')
              await call('add_hole',diameter_mm=3.4,x_mm=0,y_mm=0,name='SpringID_ForStopScrew')
              await finish('spring_envelope',False)
          if await start('stop_screw_envelope'):
              await call('add_disc',diameter_mm=3,thickness_mm=20,name='M3x20ScrewEnvelope')
              await call('add_boss_on_face',diameter_mm=5.5,face='+z',x_mm=0,y_mm=0,z_mm=20,height_mm=3,name='SocketHead')
              await finish('stop_screw_envelope',False)
          if await start('m3_nut_envelope'):
              await call('add_extruded_profile',points_mm=[[3.175426*math.cos(math.radians(60*i+7)),3.175426*math.sin(math.radians(60*i+7))] for i in range(6)],depth_mm=2.4,name='M3Nut_AF5p5')
              await call('add_hole',diameter_mm=3.2,x_mm=0,y_mm=0,name='ThreadClearanceProxy')
              await finish('m3_nut_envelope',False)
          if await start('shaft_collar_envelope'):
              await call('add_disc',diameter_mm=8,thickness_mm=5,name='PurchasedShaftCollar_D3_OD8')
              await call('add_hole',diameter_mm=3.2,x_mm=0,y_mm=0,name='ShaftBore')
              await finish('shaft_collar_envelope',False)
          # Metal rod proxy: not a printed part.
          if await start('steel_axle'):
              await call('add_disc',diameter_mm=3,thickness_mm=295,name='SteelAxle_D3_L295')
              await finish('steel_axle',False)
          await call('new_assembly')
          inserted=[]; keys=[]
          async def ins(stem,x=0,y=0,z=0,path=None):
              data=await call('insert_component',path=str(path or ROOT/f'{stem}.SLDPRT'),x_mm=x,y_mm=y,z_mm=z,fixed=True)
              inserted.append({'stem':stem,'xyz':[x,y,z],'result':data})
              return data
          for m in range(5):
              board_dx=.15*(m-2)
              await ins('base_'+('left' if m==0 else 'right' if m==4 else 'middle'),57*m)
              await ins('rear_cassette',4.75+57*m,118,3)
              await ins('rear_cover',4.75+57*m,104,50)
              await ins('pcb',57*m-1+board_dx,20,4,path=ROOT/'pcb_envelope_v006.SLDPRT')
              for x in (10,46):
                  await ins('jst',57*m+x+board_dx,96,5.6,path=ROOT/'jst_xh6_envelope_v006.SLDPRT')
              await ins('dip_socket',57*m+28.5+board_dx,96,5.6,path=ROOT/'dip16_socket_envelope_v006.SLDPRT')
              await ins('dip_chip',57*m+28.5+board_dx,96,9.6,path=ROOT/'dip16_socket_envelope_v006.SLDPRT')
              for x,y in ((3,24),(52,24),(3,112),(52,112)):
                  await ins('pcb_screw_head',57*m+x+board_dx,y,5.6,path=ROOT/'m3_head_envelope_v006.SLDPRT')
          for seam in (57,114,171,228):
              for y in (10,140):await ins('join_strap',seam,y,-2)
          for i in range(15):
              stem=f'white_L{int(i-1 in black_after)}_R{int(i in black_after)}'
              data=await ins(stem,9.5+19*i,0,18)
              keys.append({'kind':'white','x':9.5+19*i,'result':data,'stem':stem})
          for i in sorted(black_after):
              x=19*(i+1);off=3 if x in (114,171,228) else 0
              data=await ins(f'black_offset{off}',x,0,18)
              keys.append({'kind':'black','x':x,'result':data,'stem':f'black_offset{off}'})
          for key in keys:
              x=key['x']+(3 if key['stem']=='black_offset3' else 0)
              x+=.15*(int(x//57)-2)
              await ins('switch',x,44 if key['kind']=='white' else 74,5.6,path=ROOT/'kw10_long_lever_envelope.SLDPRT')
              await ins('spring_envelope',key['x'],136,24.5)
              # Flat screw tip contacts the highest edge of the tilted spring-seat floor.
              radius=122 if key['kind']=='white' else 75.5
              top_rel=3.5 if key['kind']=='white' else 11.5
              lo,hi=0,0.08
              for _ in range(50):
                  t=(lo+hi)/2
                  if radius*math.sin(t)+top_rel*(1-math.cos(t))<3:lo=t
                  else:hi=t
              theta=(lo+hi)/2
              key['theta_rad']=theta
              tip=21.5+(3+15.5*math.sin(theta))/math.cos(theta)+0.01
              key['stop_tip_z']=tip
              await ins('stop_screw_envelope',key['x'],136,tip)
              for z in (36,38.5):await ins('m3_nut_envelope',key['x'],136,z)
          rod=await ins('steel_axle',-0.25,122,21.5)
          await call('set_component_transform',name=rod['component']['name'],x_mm=-0.25,y_mm=122,z_mm=21.5,ry_deg=90)
          for x in (-0.25,289.75):
              collar=await ins('shaft_collar_envelope',x,122,21.5)
              await call('set_component_transform',name=collar['component']['name'],x_mm=x,y_mm=122,z_mm=21.5,ry_deg=90)
          (ROOT/'assembly_components.json').write_text(json.dumps({'inserted':inserted,'keys':keys,'rod':rod},ensure_ascii=False,indent=2),encoding='utf-8')
          # Extract actual component name from API result; inspect before rotating.
          print('ROD_RESULT',json.dumps(rod),flush=True)
          await call('rebuild')
          await call('get_assembly_bounding_box')
          await call('save_assembly',path=str(ROOT/'piano25_functional_v006.SLDASM'))
          await call('export',path=str(ROOT/'piano25_functional_v006.step'),file_format='step')
          await call('screenshot',path=str(ROOT/'piano25_functional_v006.png'))

asyncio.run(main())





