"""Export references of the exact fixed RTL bold glyphs; not runtime TF sprites.
The compositor glyph table is the authority. No font file or Unicode renderer.
"""
from pathlib import Path
import re
from PIL import Image

root = Path(__file__).resolve().parents[1]
source = (root / 'src/hdl/m2v_ui_compositor.v').read_text(encoding='utf-8')
glyphs = {int(code): int(bits, 16) for code, bits in
          re.findall(r"8'd(\d+): glyph_bits=64'h([0-9a-f]+)", source)}
out = root / 'assets/ui/fixed_m2'
out.mkdir(parents=True, exist_ok=True)
for text in ['PERFECT', 'GOOD', 'MISS', 'COMBO', 'RESULT', 'AUTO', 'MANUAL', 'PAUSE'] + list('0123456789'):
    for name, sx, sy in [('normal', 2, 3), ('big', 3, 4)]:
        image = Image.new('L', (len(text)*8*sx, 8*sy), 0)
        for cell, char in enumerate(text):
            bits = glyphs.get(ord(char), 0)
            bits |= (bits >> 1) & 0x7f7f7f7f7f7f7f7f
            for y in range(8*sy):
                for x in range(8*sx):
                    if (bits >> (63 - (y//sy)*8 - x//sx)) & 1:
                        image.putpixel((cell*8*sx+x, y), 255)
        image.save(out / (text.lower()+'_'+name+'.png'))
print('Exported 36 fixed bitmap references from current RTL')
