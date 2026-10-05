"""Build a new Song05 event demonstration; never opens a card or changes Song03/04."""
import argparse
import hashlib
import json
from pathlib import Path
import sys
from types import SimpleNamespace

project = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(project/'tools/m6_chart'))
import song_library
import visual_events
from chart_cli import decode_chart

ap = argparse.ArgumentParser()
ap.add_argument('--pack', type=Path, default=Path('E:/AI_codex_workspace/AIGC/song03-07-fpga-playable-pack-v02.zip'))
ap.add_argument('--out', type=Path, required=True)
ap.add_argument('--media-fixture', type=Path, help='simulation-only stage with compressed event times')
args = ap.parse_args()
args.out.mkdir(parents=True, exist_ok=False)
track = song_library.prepare(args.pack, [5])[0]
(args.out/'audio.pcm').write_bytes(track['audio'][:track['source_samples']*2])
notes, _ = decode_chart(track['packet'], track['source_samples'])
(args.out/'chart.csv').write_text('sample_position,lane\n'+''.join(f'{s},{lane}\n' for s,lane,_ in notes))
images = [project/'assets/ui/m52_living_core_v01/song01/background.png',
          project/'assets/ui/m52_living_core_v01/song02/background.png',
          project/'assets/songs/demo_song_01/visual/play_background.bmp']
events = project/'assets/visual_events/song05_demo/events.csv'
output = args.out/'song05-visual-demo.zip'
result = song_library.build(SimpleNamespace(audio=args.out/'audio.pcm', chart=args.out/'chart.csv',
    modes=['play','listen'], events=events, image=images, song=5, title=track['title'], output=output))
prepared = song_library.prepare(output, [5])[0]
assert prepared['audio'] == track['audio']
payload = prepared['events']; (args.out/'EVENT.DAT').write_bytes(payload)
result.update(audio_unchanged_sha256=track['sha256'], stage_bytes=len(song_library.make_stage(prepared,1)),
              events=visual_events.inspect(payload, track['source_samples'], 3),
              image_sources=[{'path':str(p), 'sha256':hashlib.sha256(p.read_bytes()).hexdigest()} for p in images],
              status='PC_COMPILED_NOT_CARD_WRITTEN_NOT_BOARD_ACCEPTED')
(args.out/'manifest.json').write_text(json.dumps(result, ensure_ascii=False, indent=2)+'\n',encoding='utf-8')
print(json.dumps(result, ensure_ascii=False, indent=2))
if args.media_fixture:
    # Preserve actual Song05 PCM and all three BMPs. Only the simulation event
    # schedule is shortened; the user-facing demonstration package stays intact.
    prepared['events'] = visual_events.compile_events([
        (0,1,3,0),(4800,2,3,1),(6400,2,3,0),(8000,3,3,1),
        (9600,4,3,100),(12000,3,3,2),(16000,1,3,1),(32000,1,3,2)
    ], prepared['source_samples'], 3)
    stage=bytearray(song_library.make_stage(prepared,1));stage[16]=0xa5
    args.media_fixture.write_bytes(stage)
    args.media_fixture.with_suffix('.vh').write_text(
        f'`define VISUAL_STAGE_BYTES {len(stage)}\n'
        f'`define VISUAL_IMAGE_LBA {393232+len(prepared["audio"])//512}\n')
