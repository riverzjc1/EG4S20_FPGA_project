"""Song02 two-key trial: retain original onset samples, choose 30 per key.
Do not edit the original 120-note chart or the music master.
"""
import argparse
import bisect
import csv
import hashlib
import json
from pathlib import Path


def choose(pool, count):
    times = [int(r['sample_index']) for r in pool]
    prior = [bisect.bisect_right(times, t - 43200, 0, i) - 1 for i, t in enumerate(times)]
    dp = [[-1e30] * (count + 1) for _ in range(len(pool) + 1)]
    for row in dp:
        row[0] = 0
    for i in range(1, len(pool) + 1):
        for k in range(1, count + 1):
            dp[i][k] = max(dp[i-1][k], dp[prior[i-1]+1][k-1] + float(pool[i-1]['onset_score']))
    if dp[-1][count] <= 0:
        raise ValueError('Not enough source events with >=900ms same-key gap')
    selected = []
    i, k = len(pool), count
    while k:
        take = dp[prior[i-1]+1][k-1] + float(pool[i-1]['onset_score'])
        if take > dp[i-1][k]:
            selected.append(pool[i-1])
            i, k = prior[i-1]+1, k-1
        else:
            i -= 1
    return selected[::-1]


def build(source, output):
    rows = list(csv.DictReader(source.read_text(encoding='utf-8-sig').splitlines()))
    assert len(rows) == 120
    assert [int(r['sample_index']) for r in rows] == sorted(int(r['sample_index']) for r in rows)
    first = choose(rows, 30)
    ids = {r['event_id'] for r in first}
    second = choose([r for r in rows if r['event_id'] not in ids], 30)
    notes = []
    for lane, track in [(0, first), (3, second)]:
        for r in track:
            notes.append(dict(source_event_id=r['event_id'], sample_index=r['sample_index'],
                              time_ms=r['time_ms'], lane=lane, key='KEY1' if lane == 0 else 'KEY4',
                              onset_score=r['onset_score'], confidence=r['confidence']))
    notes.sort(key=lambda r: int(r['sample_index']))
    output.mkdir(parents=True, exist_ok=False)
    with (output/'chart_two_key.csv').open('w', encoding='utf-8', newline='') as handle:
        writer = csv.DictWriter(handle, fieldnames=list(notes[0]))
        writer.writeheader()
        writer.writerows(notes)
    report = dict(method='weighted interval selection: 30 strongest onset events per key, >=900ms same-key gap; second key selects remaining original events',
                  parent_sha256=hashlib.sha256(source.read_bytes()).hexdigest(), source_notes=120, trial_notes=60,
                  physical_keys=['KEY1', 'KEY4'], lane_counts=[30,0,0,30], approach_ms=600,
                  same_key_min_ms=min(min(int(y['sample_index'])-int(x['sample_index']) for x,y in zip(track,track[1:])) for track in [first, second])/48,
                  audio_seconds=90, original_chart_untouched=True)
    (output/'derivation.json').write_bytes((json.dumps(report,indent=2)+'\n').encode())
    return report


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--source', type=Path, required=True)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    print(json.dumps(build(args.source, args.output), indent=2))
