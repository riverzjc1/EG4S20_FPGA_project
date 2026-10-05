"""Rank TD hierarchy costs without counting children twice.

TD's hierarchy 'lut' + 'ripple' matches utilization '#lut'. Parent totals
include descendants. Report both inclusive and exclusive costs explicitly.
"""
import argparse,json,re
from pathlib import Path

def analyze(path):
    text=path.read_text(encoding='utf-8-sig');rows=[]
    for line in text.splitlines():
        if not line.startswith('|'):continue
        parts=line.strip('|').split('|')
        if len(parts)!=7 or not parts[2].strip().isdigit():continue
        name=parts[0];v=[int(c.strip()) for c in parts[2:]]
        rows.append(dict(instance=name.strip(),module=parts[1].strip(),depth=len(name)-len(name.lstrip()),
                         lut=v[0],ripple=v[1],inclusive_lut=v[0]+v[1],reg=v[2],bram=v[3],dsp=v[4]))
    stack=[]
    for row in rows:
        while stack and stack[-1]['depth']>=row['depth']:stack.pop()
        row['path']='/'.join(r['instance'] for r in stack+[row]);stack.append(row)
    for i,row in enumerate(rows):
        children=[];j=i+1
        while j<len(rows) and rows[j]['depth']>row['depth']:
            child_depth=rows[j]['depth'];children.append(rows[j]['inclusive_lut']);j+=1
            while j<len(rows) and rows[j]['depth']>child_depth:j+=1
        row['exclusive_lut']=row['inclusive_lut']-sum(children)
        assert row['exclusive_lut']>=0
    util={k:int(re.search(r'^#'+k+r'\s+(\d+)',text,re.M).group(1)) for k in ('lut','reg','bram','dsp')}
    assert rows[0]['inclusive_lut']==util['lut']
    return dict(report=str(path.resolve()),utilization=util,top_exclusive=sorted(rows,key=lambda r:r['exclusive_lut'],reverse=True)[:20],hierarchy=rows)

if __name__=='__main__':
    ap=argparse.ArgumentParser();ap.add_argument('report',type=Path);ap.add_argument('--out',type=Path)
    ap.add_argument('--baseline',type=Path,help='same-stage TD report for per-instance Top20 growth')
    args=ap.parse_args();result=analyze(args.report)
    if args.baseline:
        baseline=analyze(args.baseline);before={r['path']:r for r in baseline['hierarchy']}
        after={r['path']:r for r in result['hierarchy']};growth=[]
        for path in before.keys()|after.keys():
            a=before.get(path,{});b=after.get(path,{})
            growth.append(dict(path=path,module=b.get('module',a.get('module')),before=a.get('exclusive_lut',0),
                               after=b.get('exclusive_lut',0),delta=b.get('exclusive_lut',0)-a.get('exclusive_lut',0)))
        result['baseline']=str(args.baseline);result['top_growth']=sorted(growth,key=lambda r:r['delta'],reverse=True)[:20]
    if args.out:args.out.write_text(json.dumps(result,indent=2)+'\n',encoding='utf-8')
    print('Utilization:',result['utilization'])
    print('Exclusive / inclusive LUT, BRAM, module:')
    for r in result['top_exclusive']:print(f"{r['exclusive_lut']:6} / {r['inclusive_lut']:6}  {r['bram']:2}  {r['module']} ({r['instance']})")
    if args.baseline:
        print('Top20 exclusive LUT growth versus baseline:')
        for r in result['top_growth']:print(f"{r['delta']:+6} ({r['before']} -> {r['after']}) {r['path']}")
