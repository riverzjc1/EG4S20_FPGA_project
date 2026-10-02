"""Independent mesh, clearance, spring and force checks; no FE/life claims."""
import argparse, collections, hashlib, json, math, struct
from pathlib import Path
parser=argparse.ArgumentParser();parser.add_argument('--cad',default='E:/FPGA_CAD/Piano25_v003')
parser.add_argument('--source',default='E:/FPGA_CAD/Piano25_v002')
parser.add_argument('--geometry-only',action='store_true')
args=parser.parse_args();cad=Path(args.cad)
def mesh_info(path):
    raw=path.read_bytes();n=struct.unpack_from('<I',raw,80)[0]
    assert len(raw)==84+50*n
    edges=collections.Counter();pts=[];vol=0.;cm=[0.,0.,0.];neighbors=collections.defaultdict(set)
    for i in range(n):
        t=struct.unpack_from('<12fH',raw,84+i*50)
        a,b,c=[tuple(round(x,5) for x in t[j:j+3]) for j in (3,6,9)]
        pts.extend((a,b,c))
        v=sum(a[j]*(b[(j+1)%3]*c[(j+2)%3]-b[(j+2)%3]*c[(j+1)%3]) for j in range(3))/6
        vol+=v
        for j in range(3):cm[j]+=v*(a[j]+b[j]+c[j])/4
        for p,q in ((a,b),(b,c),(c,a)):
            edges[tuple(sorted((p,q)))]+=1;neighbors[p].add(q);neighbors[q].add(p)
    assert all(n==2 for n in edges.values()),f'nonmanifold: {path.name}'
    assert abs(vol)>0
    unseen=set(neighbors);shells=0
    while unseen:
        shells+=1;pending=[unseen.pop()]
        while pending:
            v=pending.pop()
            for q in neighbors[v]:
                if q in unseen:unseen.remove(q);pending.append(q)
    assert shells==1,(path.name,'disconnected mesh shells',shells)
    return {'part':path.stem,'volume_mm3':abs(vol),'centroid_mm':[v/vol for v in cm],
            'min_mm':[min(p[j] for p in pts) for j in range(3)],
            'max_mm':[max(p[j] for p in pts) for j in range(3)],'closed':True,'connected_shells':shells}
infos={p.stem:mesh_info(p) for p in cad.glob('*.stl')}
assert len(infos)==21,infos.keys()
source=Path(args.source)
reused=[p for p in infos if (source/f'{p}.stl').exists()]
for name in reused:
    assert hashlib.sha256((cad/f'{name}.stl').read_bytes()).digest()==hashlib.sha256((source/f'{name}.stl').read_bytes()).digest(),name
origins=[x for x in json.loads((source/'stl-origin-checks.json').read_text()) if x['part'] in reused]
origins+=json.loads((cad/'new-part-origin-checks.json').read_text())
assert len(origins)==21 and set(x['part'] for x in origins)==set(infos) and all(x['pass'] for x in origins)
def angle(lever,h,drop):
    lo,hi=0,.3
    for _ in range(60):
        a=(lo+hi)/2
        if lever*math.sin(a)+h*(1-math.cos(a))<drop:lo=a
        else:hi=a
    return (lo+hi)/2
records=[]
for part in ('white_L','white_R','white_LR','white_end','black'):
    black=part=='black'; rf=65 if black else 145; zf=20 if black else 8
    rs=20 if black else 44; shim=0 if black else 1
    nominal=angle(rf,zf,7 if black else 9)
    # Bottom of key contacts the rigid stop when the felt has fully compressed.
    hard=math.asin((35-(27.1 if black else 25))/rf)
    info=infos[part]; mass=info['volume_mm3']*1.27/1e6  # kg, full-solid PETG assumption
    yc,zc=info['centroid_mm'][1:]; rg=160-yc
    min_gap=1e9; max_comp=0; force=[]
    for i in range(501):
        a=hard*i/500;s,c=math.sin(a),math.cos(a)
        comp=3+shim+rs*s-.5*(1-c)
        installed=20-comp
        # Datum tolerances: +1 mm free length, +.25 mm seat error, +.10 mm shims.
        worst_comp=comp+1+.25+.10
        assert worst_comp<9,(part,worst_comp)
        assert installed-.35>7.7,(part,'solid height')
        upper_pilot_tip=35-rs*s-5*c
        assert upper_pilot_tip-25>.5,(part,'pilots collide')
        guide_y=125 if black else 40
        tab_front_y=120 if black else 36
        tab_bottom=35+(tab_front_y-160)*s-15*c
        assert tab_bottom>6+.5,(part,'guide tab hits base')
        guide_body_z=35+(guide_y-160)*s
        assert guide_body_z>24+.5,(part,'guide walls hit lever')
        # Lip spans y157..163. At high angle the far end of this strip is highest.
        lip_gap=44-(35+3*s+8*c)
        min_gap=min(min_gap,lip_gap)
        assert lip_gap>.3,(part,'keeper lip')
        # Keeper arms underside 48 mm: rear edge y185,z8 is worst case.
        assert 48-(35+25*s+8*c)>.5,(part,'tail hits keeper arm')
        # Upper pilot tip moves sideways within the nominal 4.9 mm spring ID.
        side=rs*(1-c)+5*s
        assert side+1.25<2.45,(part,'spring pilot rubs ID')
        moment_s=.49*comp*(rs*c-.5*s)
        moment_g=mass*9.80665*(rg*c+zc*s)
        finger=(moment_s-moment_g)/(rf*c+zf*s)
        assert finger>0,(part,'no spring return against own weight')
        force.append(finger);max_comp=max(max_comp,worst_comp)
    records.append({'part':part,'assumed_solid_PETG_mass_g':round(mass*1000,2),
                    'nominal_angle_deg':round(math.degrees(nominal),3),
                    'hard_stop_finger_travel_mm':round(rf*math.sin(hard)+zf*(1-math.cos(hard)),3),
                    'nominal_start_force_gf':round(force[0]/9.80665*1000,1),
                    'hard_stop_force_gf':round(force[-1]/9.80665*1000,1),
                    'spring_worst_compression_mm':round(max_comp,3),
                    'minimum_keeper_gap_mm':round(min_gap,3)})
# Adjacent black caps cannot enter the front white-key region, even with white
# at rest and black against its hard stop. Full 3D cases are checked in SW too.
bhard=math.asin(7.9/65)
cap_front_y=160-75*math.cos(bhard)-20*math.sin(bhard)
assert cap_front_y-82>.5
pcb_y_max=106;white_cup_y_min=116-4.5
assert white_cup_y_min-pcb_y_max>3
# The swept finger lever remains above PCB components up to a 10 mm envelope.
whard=math.asin(10/145)
min_key_over_pcb=35+(56-160)*math.sin(whard)
assert min_key_over_pcb-(10+1.6+10)>3
print_counts={'white_R':4,'white_LR':6,'white_L':4,'white_end':1,'black':10,
              'frame_first_wood':1,'frame_common_wood':3,'frame_last_wood':1,'keeper':5}
solid_print_volume=sum(infos[name]['volume_mm3']*count for name,count in print_counts.items())
if args.geometry_only:
    print(json.dumps({'status':'GEOMETRY_AND_CALCULATION_ONLY_NOT_MOTION_ACCEPTANCE',
                      'closed_connected_meshes':len(infos),'origins':len(origins),
                      'print_volume_cm3':round(solid_print_volume/1000,1),
                      'solid_PETG_g':round(solid_print_volume*1.27/1000,1),'keys':records},indent=2))
    raise SystemExit
native=json.loads((cad/'full25-motion-checks.json').read_text())
assert len(native)==30 and all(x['unexpected_count']==0 for x in native)
rest=json.loads((cad/'rest-native-check.json').read_text())
assert rest['count']==0
final_rest=json.loads((cad/'final-rest-native-check.json').read_text())
assert final_rest['count']==0
components=json.loads((cad/'components.json').read_text())
assert len([c for c in components if c['role']=='key'])==25
report={'status':'PASS_CAD_AND_CALCULATION_ONLY','closed_mesh_count':len(infos),
        'continuous_samples_per_key':501,'native_motion_cases':len(native),
        'native_rest_count':rest['count'],'native_STL_origin_checks':len(origins),
        'native_final_rest_count':final_rest['count'],
        'v002_reused_STL_hash_checks':len(reused),
        'whole25_print_counts':print_counts,
        'whole25_solid_print_volume_cm3':round(solid_print_volume/1000,1),
        'whole25_solid_PETG_upper_bound_g':round(solid_print_volume*1.27/1000,1),
        'adjacent_front_clearance_mm':round(cap_front_y-82,3),
        'pcb_component_clearance_mm':round(min_key_over_pcb-21.6,3),
        'keys':records,'assumptions':{'spring':'UF6-20 reference: OD6 L20 d.55 k.49 max_deflection9 solid7.7',
        'material_density_g_cm3':1.27,'key_mass':'solid material; print mass must be measured',
        'free_length_error_mm':1,'seat_error_mm':.25,'shim_error_mm':.10},
        'whole25_solid_PETG_saved_vs_v002_g':round(1507.7-solid_print_volume*1.27/1000,1),
        'mesh_parts':list(infos.values()),
        'not_validated':['physical fit/friction','actual vendor slice, measured printed mass and force','spring fatigue/buckling/stress',
        'sensor mounts and velocity','wood stiffness/flatness','PCB copper and actual components']}
(cad/'mechanism-verification.json').write_text(json.dumps(report,indent=2),encoding='utf-8')
(cad/'stl-origin-checks.json').write_text(json.dumps(origins,indent=2),encoding='utf-8')
print(json.dumps(report,indent=2))
