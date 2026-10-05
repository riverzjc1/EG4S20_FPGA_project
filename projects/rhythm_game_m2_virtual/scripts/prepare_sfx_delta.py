"""Losslessly compile the frozen SFX ROM, preserving every signed16 sample."""
from pathlib import Path
import hashlib
import json

root = Path(__file__).resolve().parents[1]
source = root/'src/board/m2v_sfx.hex'
values = [int(word, 16) for word in source.read_text().split()]
values = [v-65536 if v >= 32768 else v for v in values]
assert len(values) == 2048
deltas = [v-(values[i-1] if i not in (0, 1024, 1536) else 0) for i, v in enumerate(values)]
assert min(deltas) >= -128 and max(deltas) <= 127
accum = 0
for i, delta in enumerate(deltas):
    if i in (0, 1024, 1536): accum = 0
    accum += delta
    assert accum == values[i]
output = source.with_name('m2v_sfx_delta.hex')
output.write_text(''.join(f'{v & 255:02x}\n' for v in deltas), encoding='ascii')
print(json.dumps({'source_sha256': hashlib.sha256(source.read_bytes()).hexdigest(),
                  'samples_exact': len(values), 'delta_min': min(deltas), 'delta_max': max(deltas)}))
