"""Audit completed native fit evidence and archive it, never manufacturing release.

Run only after refine_electrical_fit and check_native_motion finish. STL multiple
closed shells are expected for disconnected terminal proxies; never fuse pins.
"""
import argparse
import collections
import hashlib
import json
import math
import shutil
import struct
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CAD = Path('E:/FPGA_CAD/Piano25_system_v2')

def digest(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()

def mesh(p):
    raw = p.read_bytes()
    n = struct.unpack_from('<I', raw, 80)[0]
    assert len(raw) == 84+50*n, p.name
    edges = collections.Counter()
    neighbors = collections.defaultdict(set)
    low, high = [math.inf]*3, [-math.inf]*3
    volume = 0
    kept = []
    separators = 0
    for i in range(n):
        t = struct.unpack_from('<12fH', raw, 84+50*i)
        a,b,c = [tuple(round(v,5) for v in t[j:j+3]) for j in (3,6,9)]
        # SolidWorks inserts one exact zero-area facet between disconnected
        # solid bodies in these native STL exports. Preserve the raw file and
        # explicitly exclude ONLY three-identical-vertex separator facets.
        exact = [tuple(t[j:j+3]) for j in (3,6,9)]
        if exact[0] == exact[1] == exact[2]:
            separators += 1
            continue
        assert len(set((a,b,c))) == 3, ('unexpected collapsed facet',p.name,i)
        kept.append(raw[84+50*i:84+50*(i+1)])
        volume += sum(a[j]*(b[(j+1)%3]*c[(j+2)%3]-b[(j+2)%3]*c[(j+1)%3]) for j in range(3))/6
        for v in (a,b,c):
            for j in range(3): low[j],high[j]=min(low[j],v[j]),max(high[j],v[j])
        for v,w in ((a,b),(b,c),(c,a)):
            edges[tuple(sorted((v,w)))]+=1
            neighbors[v].add(w); neighbors[w].add(v)
    assert all(v==2 for v in edges.values()), ('nonmanifold',p.name)
    unseen=set(neighbors); shells=0
    while unseen:
        shells+=1; todo=[unseen.pop()]
        while todo:
            for v in neighbors[todo.pop()]:
                if v in unseen: unseen.remove(v); todo.append(v)
    expected = 12 if p.stem=='jst12_underpcb_envelope' else 2 if p.stem in (
        'switch_underpcb_envelope','diode_underpcb_envelope','resistor_underpcb_envelope') else 1
    assert shells==expected, (p.name,shells,expected)
    assert separators in (0,expected-1), ('unexpected export separator count',p.name,separators)
    assert abs(volume)>0, p.name
    return dict(part=p.stem,triangles=n-separators,raw_export_triangles=n,
                raw_export_zero_area_separators=separators,
                closed_nondegenerate_mesh=True,closed_shells=shells,
                min_mm=low,max_mm=high,volume_mm3=abs(volume))

def clean_export_copy(source,destination):
    raw=source.read_bytes()
    n=struct.unpack_from('<I',raw,80)[0]
    kept=[]
    for i in range(n):
        t=struct.unpack_from('<12fH',raw,84+50*i)
        exact=[tuple(t[j:j+3]) for j in (3,6,9)]
        if exact[0]==exact[1]==exact[2]: continue
        kept.append(raw[84+50*i:84+50*(i+1)])
    destination.write_bytes(raw[:80]+struct.pack('<I',len(kept))+b''.join(kept))
    assert mesh(destination)['raw_export_zero_area_separators']==0

def main():
    parser=argparse.ArgumentParser()
    parser.add_argument('--archive',action='store_true')
    args=parser.parse_args()
    comps=json.loads((CAD/'components.json').read_text())
    assert len(comps)==357 and len({c['name'] for c in comps})==357
    roles=collections.Counter(c['role'] for c in comps)
    assert roles['key']==roles['actuator_envelope']==25
    assert roles['peg_fit']==75 and roles['electrical_fit']==87 and roles['harness_clearance']==2
    baseline=json.loads((CAD/'board-baseline-preservation.json').read_text())['hashes']
    expected={n.lower():h for n,h in baseline.items() if not n.startswith('~$')}
    old=Path('E:/FPGA_CAD/Piano25_v003')
    actual={p.name.lower():digest(p) for p in old.glob('*.sldprt') if not p.name.startswith('~$')}
    assert len(actual)==21 and actual==expected, 'Baseline changed'
    fresh=json.loads((CAD/'electrical-fit-components-readback.json').read_text())
    native={c['name']:c for c in fresh['components']}
    assert len(native)==357
    for c in comps:
        got=native[c['name']]
        assert got['fixed']
        assert Path(got['path']).resolve()==(CAD/f"{c['part']}.sldprt").resolve()
        assert all(abs(a-b)<.0002 for a,b in zip(got['position_mm'],[c['x'],c['y'],c['z']]))
        assert all(abs(a-b)<.0001 for a,b in zip(got['rotation_deg'],[0,0,c.get('rz',0)]))
    rest=json.loads((CAD/'electrical-fit-rest.json').read_text())
    motion=json.loads((ROOT/'tests/native_motion_screening.json').read_text())
    assert motion['native_components']==357 and motion['nominal_terminal_connector_harness_included']
    parts=sorted({c['part'] for c in comps})
    meshes=[mesh(CAD/f'{name}.stl') for name in parts]
    report=dict(status='NOMINAL_COMPLETE_PROXY_FIT_NOT_PHYSICAL_ACCEPTANCE',
        native_components=357,roles=dict(roles),unique_parts=len(parts),meshes=meshes,
        native_rest_interferences=rest['count'],four_motion_poses=motion['cases'],
        final_rest=motion['final_rest'],all_nominal_clear=rest['count']==0 and motion['all_zero_interference'],
        verified_saved_component_transforms=357,real_baseline_part_hashes_unchanged=21,
        modeled_pcb_drills=207,manufacturing_gerber_drills=253,
        stl_export_note='Native multibody terminal STL has exact zero-area separator facets; raw files preserved, cleaned exchange copies remove only these facets',
        omitted_cad_drills='46 small interlayer PTH, present in actual Gerber; not used as mechanical holes',
        not_proven=['exact manufacturer STEP','component and print tolerances','return force and friction',
            'wire bend radius and strain relief','physical assembly and endurance','manufacturing release'])
    if args.archive:
        assert report['all_nominal_clear'], 'Do not archive a failed fit as accepted'
        dest=ROOT/'cad-electrical-fit'
        dest.mkdir(exist_ok=True)
        files=[CAD/f'{name}.{ext}' for name in parts for ext in ('sldprt','step','stl')]
        files += [CAD/n for n in ('piano25_system_v2.sldasm','piano25_system_v2.step',
            'components.json','electrical-fit-rest.json','electrical-fit-components-readback.json',
            'final-rest-native-check.json','motion-screening-checks.json')]
        manifest=[]
        by_name={m['part']:m for m in meshes}
        for p in files:
            target=dest/p.name
            sanitized=p.suffix.lower()=='.stl' and by_name[p.stem]['raw_export_zero_area_separators']>0
            if sanitized:
                raw_dest=dest/'raw-stl'
                raw_dest.mkdir(exist_ok=True)
                shutil.copy2(p,raw_dest/p.name)
                clean_export_copy(p,target)
                manifest.append(dict(file=f'raw-stl/{p.name}',bytes=p.stat().st_size,sha256=digest(p),kind='unmodified_native_export'))
            else: shutil.copy2(p,target)
            manifest.append(dict(file=p.name,bytes=target.stat().st_size,sha256=digest(target),
                native_source_sha256=digest(p),removed_exact_zero_area_separators=by_name[p.stem]['raw_export_zero_area_separators'] if sanitized else 0))
        assert all(digest(dest/item['file'])==item['sha256'] for item in manifest)
        (dest/'manifest.json').write_text(json.dumps(manifest,indent=2)+'\n')
        report['archive_files']=len(manifest)
    (ROOT/'tests/electrical_fit_audit.json').write_text(json.dumps(report,indent=2)+'\n')
    print(json.dumps({k:v for k,v in report.items() if k not in ('meshes','four_motion_poses')},indent=2))
    assert report['all_nominal_clear'], 'Nominal interference remains'

if __name__=='__main__': main()
