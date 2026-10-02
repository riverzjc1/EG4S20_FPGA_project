"""Audit v005 five-module/40-bit scan mapping without external packages."""
import json
from pathlib import Path

root = Path(__file__).resolve().parents[1]
spec = json.loads((root / 'electrical' / 'chain_contract.json').read_text(encoding='utf-8'))
assert spec['board_count'] == len(spec['modules']) == 5
assert all(d <= 100 for d in spec['board_mm'])
assert spec['module_serial_bit_order'] == ['H', 'G', 'B2', 'B1', 'B0', 'W2', 'W1', 'W0']

mapped = []
ignored = []
for module_no, module in enumerate(spec['modules']):
    assert len(module['white_midi']) == 3
    assert len(module['black_midi']) == 3
    assert sum(v is not None for v in module['black_midi']) == 2
    for bit_no, name in enumerate(spec['module_serial_bit_order']):
        global_bit = module_no * 8 + bit_no
        if name in ('G', 'H'):
            ignored.append(global_bit)
        elif name.startswith('B'):
            note = module['black_midi'][int(name[1])]
            if note is None:
                ignored.append(global_bit)
            else:
                mapped.append((global_bit, note))
        else:
            mapped.append((global_bit, module['white_midi'][int(name[1])]))

notes = [note for _, note in mapped]
assert len(mapped) == 25 and len(ignored) == 15
assert sorted(notes) == list(range(48, 73)), sorted(notes)
assert len(set(bit for bit, _ in mapped)) == 25
assert sorted([bit for bit, _ in mapped] + ignored) == list(range(40))

print(json.dumps({'status': 'PASS', 'boards': 5, 'board_mm': spec['board_mm'],
                  'total_bits': 40, 'keys': len(mapped), 'ignored_bits': ignored,
                  'bit_to_midi': dict(mapped)}, ensure_ascii=False, indent=2))
