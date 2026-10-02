"""Build NEW short-key native parts, never open old piano/four-key originals.

Dimensions in mm. Kailh free stem datum 15 mm above PCB seating face is
interpreted from Rev F drawing; measure real switch before release.
Printed 14.1 mm plate opening and 3.4 mm saddle are FIT CANDIDATES, not fits.
"""
import asyncio, json, math, struct, sys
from pathlib import Path
from datetime import timedelta
from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

ROOT=Path('E:/FPGA_CAD/Piano25_system_v3')
ROOT.mkdir(parents=True,exist_ok=True)
STAGE=sys.argv[1] if len(sys.argv)>1 else 'keys'
CENTERS=[(11,22),(33,22),(55,22),(11,48),(33,48)]
def rect(x0,y0,x1,y1,z=None):
    q=[[x0,y0],[x1,y0],[x1,y1],[x0,y1]]
    return q if z is None else [p+[z] for p in q]

async def main():
    log=[]
    async with stdio_client(StdioServerParameters(command=sys.executable,args=[str(Path(__file__).with_name('solidworks_v3_server.py'))])) as (r,w):
      async with ClientSession(r,w,read_timeout_seconds=timedelta(seconds=50)) as s:
        await s.initialize()
        async def call(tool_name,**kw):
            reply=await s.call_tool(tool_name,kw)
            data=json.loads(next(x.text for x in reply.content if x.type=='text'))
            log.append({'tool':tool_name,'arguments':kw,'result':data})
            (ROOT/(STAGE+'-native-log.json')).write_text(json.dumps(log,ensure_ascii=False,indent=2),encoding='utf-8')
            if reply.isError or data.get('ok') is False: raise RuntimeError((tool_name,data))
            return data
        async def grow(q,z,h,name,face='+z'):
            return await call('add_extruded_profile_on_face',points_mm=[p+[z] for p in q],face=face,depth_mm=h,name=name)
        async def finish(name):
            await call('rebuild')
            box=await call('get_bounding_box')
            mass=await call('get_mass_properties')
            await call('save_part',path=str(ROOT/(name+'.sldprt')))
            for ext in ('step','stl'): await call('export',path=str(ROOT/(name+'.'+ext)),file_format=ext)
            raw=(ROOT/(name+'.stl')).read_bytes()
            n=struct.unpack_from('<I',raw,80)[0]
            assert len(raw)==84+n*50
            pts=[struct.unpack_from('<3f',raw,84+i*50+12+j*12) for i in range(n) for j in range(3)]
            lo=[min(p[j] for p in pts) for j in range(3)]
            hi=[max(p[j] for p in pts) for j in range(3)]
            b=box['bounding_box_mm']
            assert all(abs(a-c)<.03 for a,c in zip(lo,b['min_mm']))
            assert all(abs(a-c)<.03 for a,c in zip(hi,b['max_mm']))
            report={'native_box':b,'mass_properties':mass['mass_properties'],'stl_triangles':n,'stl_bbox_matches':True,'physical_fit_verified':False}
            (ROOT/(name+'-audit.json')).write_text(json.dumps(report,indent=2),encoding='utf-8')
            await call('close_part')
            print('SAVED_NATIVE_STEP_STL',name,flush=True)
        if STAGE=='snapshot_shutdown':
            print(json.dumps(await call('snapshot_open_documents'),ensure_ascii=False),flush=True)
        elif STAGE=='shutdown':
            print(json.dumps(await call('shutdown_if_empty'),ensure_ascii=False),flush=True)
        elif STAGE=='final_parts':
            await call('open_part',path=str(ROOT/'white_short.sldprt'))
            for i,(a,b) in enumerate(((-10.5,-8.5),(8.5,10.5))):
                await call('cut_profile',points_mm=rect(a,44,b,58),name='RearKeeperSideClearance'+str(i))
            await finish('white_short')
            await call('open_part',path=str(ROOT/'pcb_proxy.sldprt'))
            for i,(u,v) in enumerate(CENTERS):
                await call('add_hole_on_face',diameter_mm=4.2,face='+z',x_mm=u,y_mm=v,z_mm=1.6,name='ActualLibraryNPTH'+str(i))
            await finish('pcb_proxy')
            for name,(x,y,z) in [('header_proxy',(15.24,5.08,8.5)),('plug_proxy',(15.5,5.5,8.5)),('resistor_proxy',(6.3,2.5,2.5)),('diode_proxy',(4.1,1.8,1.8)),('base_reference',(330,78,3))]:
                await call('new_part')
                await call('add_extruded_profile',points_mm=rect(0,0,x,y) if name=='base_reference' else rect(-x/2,-y/2,x/2,y/2),depth_mm=z,name=name)
                if name=='base_reference':
                    for m in range(5):
                        for i,(u,v) in enumerate(((3.5,3.5),(62.5,3.5),(3.5,66.5),(62.5,66.5))):
                            await call('add_hole_on_face',diameter_mm=3.2,face='+z',x_mm=66*m+u,y_mm=v,z_mm=3,name='BaseDrill'+str(m)+'_'+str(i))
                await finish(name)
            await call('new_part')
            await call('add_extruded_profile',points_mm=rect(-2.75,-2.75,2.75,2.75),depth_mm=5,name='LowerPCBSpacer')
            await call('add_hole_on_face',diameter_mm=3.2,face='+z',x_mm=0,y_mm=0,z_mm=5,name='M3Clearance')
            await finish('lower_spacer')
        elif STAGE=='white_tail':
            await call('open_part',path=str(ROOT/'white_short.sldprt'))
            # Rear fork gives normal overlapping piano appearance while leaving
            # an 8 mm channel around the independently moving black-key lever.
            for i,(a,b) in enumerate(((-10.5,-4),(4,10.5))):
                await call('add_extruded_profile_on_face',points_mm=[[a,44,0],[b,44,0],[b,44,4],[a,44,4]],face='+y',depth_mm=14,name='RearFork'+str(i))
            await finish('white_short')
        elif STAGE=='recover':
            await call('get_status')
            await call('recover_v3_documents')
        elif STAGE=='safety':
            await call('open_part',path=str(ROOT/'switch_housing_proxy.sldprt'))
            await call('cut_profile_on_face',points_mm=rect(-2.1,-2.1,2.1,2.1,11.2),face='+z',depth_mm=3.6,name='StemMotionProxyCavity')
            await finish('switch_housing_proxy')
            for name,side,y in [('white_short',8.5,42),('black_left',3,70),('black_right',3,70)]:
                await call('open_part',path=str(ROOT/(name+'.sldprt')))
                await call('cut_profile_on_face',points_mm=[[side,y-1.7,0],[side,y+1.7,0],[side,y+1.7,1.5],[side,y-1.7,1.5]],face='+x',depth_mm=2*side,name='DropOnOpenPivot')
                await finish(name)
            await call('open_part',path=str(ROOT/'module_frame_r2.sldprt'))
            # Leave clear access above the connector; all component leads solder below PCB.
            await call('cut_profile_on_face',points_mm=rect(46,57,64,64,1.5),face='+z',depth_mm=1.5,name='ConnectorCableAccess')
            for i,x in enumerate((11,33,55)):
                await grow(rect(x+9,2,x+10.2,4),1.5,10,'WhitePositiveStop'+str(i))
            for i,x in enumerate((11,33)):
                await grow(rect(x-2,56.5,x+2,58.5),1.5,19.5,'BlackPositiveStop'+str(i))
            for x in (21,43):
                await grow(rect(x,40,x+2,44),19.5,1.8,'WhiteKeeperPost'+str(x))
                await grow(rect(x,70.5,x+2,72),25.5,1.8,'BlackKeeperPost'+str(x))
            await finish('module_frame_r2')
            for name,y0,y1,leg0,leg1,drop in [('white_keeper',39.9,44.9,39.1,44.1,3),('black_keeper',70.3,72.9,69.5,72.1,1.7)]:
                await call('new_part')
                await call('add_extruded_profile',points_mm=rect(0,y0,66,y1),depth_mm=1.2,name='RemovableAntiLiftRail')
                for x in (20.5,42.5):
                    for j,(a,b) in enumerate(((leg0,y0+.1),(leg1,y1))):
                        await grow(rect(x,a,x+3,b),0,drop,'FrictionClip'+str(x)+'_'+str(j),face='-z')
                await finish(name)
        elif STAGE=='frame_fix':
            # Discard only our unsaved failed frame edit, reopen last saved v3.
            await call('open_part',path=str(ROOT/'module_frame.sldprt'))
            await call('close_part')
            await call('open_part',path=str(ROOT/'module_frame.sldprt'))
            for i,(y,h) in enumerate(((42,18),(70,24))):
                for x in (21,43):
                    low,high=(38,41) if i==0 else (68,71)
                    await grow(rect(x,low,x+2,high),1.5,h,'ShortSpanPivotSupport'+str(i)+'_'+str(x))
            await finish('module_frame')
        elif STAGE=='refine':
            await call('open_part',path=str(ROOT/'white_short.sldprt'))
            for i,(a,b) in enumerate(((-10.5,-8.5),(8.5,10.5))):
                await call('cut_profile',points_mm=rect(a,38,b,44),name='PivotSupportClearance'+str(i))
            await finish('white_short')
            await call('open_part',path=str(ROOT/'module_frame.sldprt'))
            for i,(y,h) in enumerate(((42,18),(70,24))):
                for x in (21,43): await grow(rect(x,y-2,x+2,y+2),1.5,h,'ShortSpanPivotSupport'+str(i)+'_'+str(x))
            await finish('module_frame')
        elif STAGE=='keys':
            for name,offset in [('white_short',None),('black_left',-11),('black_right',11)]:
                if (ROOT/(name+'-audit.json')).exists(): continue
                await call('new_part')
                if offset is None:
                    await call('add_extruded_profile',points_mm=rect(-10.5,0,10.5,44),depth_mm=4,name='ShortWhiteShell')
                    for i,(y0,y1) in enumerate(((2,18),(26,37))):
                        await call('cut_profile_on_face',points_mm=rect(-8.5,y0,8.5,y1,0),face='-z',depth_mm=2.5,name='OpenBottomPocket'+str(i))
                    await grow(rect(-3,19,3,25),0,5,'RigidTriggerShoe',face='-z')
                    await call('add_hole_on_face',diameter_mm=3.4,face='+x',x_mm=10.5,y_mm=42,z_mm=1.5,name='OpenBottomPivotSaddle')
                else:
                    # Narrow central lever; high black cap joins it only behind white keys.
                    await call('add_extruded_profile',points_mm=rect(-3,45,3,72),depth_mm=3,name='BlackTriggerLever')
                    await grow(rect(min(-3,offset-5.25),60,max(3,offset+5.25),68),3,2,'OffsetRigidBridge')
                    await grow(rect(offset-5.25,38,offset+5.25,70),5,4,'BlackPianoCap')
                    await grow(rect(-3,45,3,51),0,11,'RigidTriggerShoe',face='-z')
                    await call('add_hole_on_face',diameter_mm=3.4,face='+x',x_mm=3,y_mm=70,z_mm=1.5,name='OpenBottomPivotSaddle')
                await finish(name)
        elif STAGE in ('frame','frame_r2'):
            name='module_frame_r2' if STAGE=='frame_r2' else 'module_frame'
            if (ROOT/(name+'-audit.json')).exists(): return
            await call('new_part')
            await call('add_extruded_profile',points_mm=rect(0,0,66,78),depth_mm=1.5,name='SwitchMountPlate')
            for i,(x,y) in enumerate(CENTERS):
                await call('cut_profile',points_mm=rect(x-7.05,y-7.05,x+7.05,y+7.05),name='KailhPlateFitCandidate'+str(i))
            # Open most unused plate to save material; keep perimeter and switch surrounds.
            if STAGE=='frame':
                for i,(x0,y0,x1,y1) in enumerate(((4,4,62,11),(4,32,62,37),(43,40,62,63),(4,60,39,64),(4,74,62,76))):
                    await call('cut_profile',points_mm=rect(x0,y0,x1,y1),name='LighteningWindow'+str(i))
            for i,(y,h) in enumerate(((42,18),(70,24))):
                for x in ((0,21,43,64) if STAGE=='frame_r2' else (0,64)):
                    await grow(rect(x,y-2,x+2,y+2),1.5,h,'PivotSupport'+str(i)+'_'+str(x))
                await call('add_boss_on_face',diameter_mm=3,face='+x',x_mm=2,y_mm=y,z_mm=h,height_mm=62,name='ShortPrintedPivotBar'+str(i))
            for i,(x,y) in enumerate(((3.5,3.5),(62.5,3.5),(3.5,66.5),(62.5,66.5))):
                await call('add_boss_on_face',diameter_mm=5.5,face='-z',x_mm=x,y_mm=y,z_mm=0,height_mm=3.5,name='PCBSpacer'+str(i))
                await call('add_hole_on_face',diameter_mm=3.2,face='+z',x_mm=x,y_mm=y,z_mm=1.5,name='M3Through'+str(i))
            await finish(name)
        elif STAGE=='proxies':
            for name,size in [('pcb_proxy',(66,70,1.6)),('switch_housing_proxy',(13.95,13.95,5)),('stem_proxy',(4,4,3.8))]:
                if (ROOT/(name+'-audit.json')).exists(): continue
                await call('new_part')
                x,y,z=size
                await call('add_extruded_profile',points_mm=rect(0,0,x,y) if name=='pcb_proxy' else rect(-x/2,-y/2,x/2,y/2),depth_mm=z,name=name)
                if name=='switch_housing_proxy':
                    await grow(rect(-7.8,-7.8,7.8,7.8),5,6.2,'UpperHousingEnvelope')
                if name=='pcb_proxy':
                    for i,(u,v) in enumerate(CENTERS): await call('add_hole_on_face',diameter_mm=3.99,face='+z',x_mm=u,y_mm=v,z_mm=1.6,name='CentralNPTH'+str(i))
                    for i,(u,v) in enumerate(((3.5,3.5),(62.5,3.5),(3.5,66.5),(62.5,66.5))): await call('add_hole_on_face',diameter_mm=3.2,face='+z',x_mm=u,y_mm=v,z_mm=1.6,name='MountNPTH'+str(i))
                await finish(name)
        else: raise RuntimeError('Unknown stage')

if __name__=='__main__': asyncio.run(main())
