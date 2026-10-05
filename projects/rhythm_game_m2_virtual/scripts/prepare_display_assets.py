"""Bake the frozen 640x480 UI into mask/scanline assets (no new artwork).

Source of font pixels is the archived compositor, including its formal bold
rule. The FPGA consumes one shared asset format for every song. Run from PC;
generated .hex files are synthesis inputs, never combinational case tables.
"""
from pathlib import Path
import argparse, hashlib, json, re

ROOT = Path(__file__).resolve().parents[1]
WHITE, CYAN, GOLD, PINK, MUTED, ACCENT, PANEL = range(1, 8)
# Conditions: always, combo milestone, auto normal/gold border, auto/manual
# text, judge, left/right title, song title, song digits, TF status/count,
# lane digit, watch pause. Types are selected once per pixel, not per song.
SOLID, MASK, NUMBER, SONG, JUDGE, MODE, TF, LANE = range(8)


def bake(out):
    source = (ROOT / "src/hdl/m2v_ui_compositor.v").read_text(encoding="utf-8-sig")
    glyph = {int(k): int(v, 16) for k, v in re.findall(r"8'd(\d+): glyph_bits=64'h([0-9a-f]+)", source)}
    glyph[48] = 0x7088888888887000  # formal open zero, frozen since M2
    glyph = {k: v | ((v >> 1) & 0x7f7f7f7f7f7f7f7f) for k, v in glyph.items()}
    masks, rowpool, sprites, names = [], {}, [], []

    def sprite(name, text, big=False, width=None, height=None, dx=0, dy=0):
        cw, ch, sx, sy = (24, 32, 3, 4) if big else (16, 24, 2, 3)
        width, height = width or len(text)*cw, height or ch
        image = [[0]*width for _ in range(height)]
        for y in range(height):
            for x in range(width):
                xx, yy = x-dx, y-dy
                if 0 <= yy < ch and 0 <= xx < len(text)*cw:
                    c, gx, gy = xx//cw, (xx % cw)//sx, yy//sy
                    image[y][x] = (glyph.get(ord(text[c]), 0) >> ((7-gy)*8+7-gx)) & 1
        bases=[]
        for row in image:
            words=tuple(sum(b << (i%32) for i,b in enumerate(row[j:j+32])) for j in range(0,len(row),32))
            if words not in rowpool:
                rowpool[words]=len(masks); masks.extend(words)
            bases.append(rowpool[words])
        sid=len(sprites);sprites.append(bases+[rowpool.get((0,),0)]*(32-height));names.append(name)
        return sid

    ids={}
    # IDs 0..19 make decimal digits a direct asset address.
    for big in (False,True):
        for d in range(10): ids[f'digit_{int(big)}_{d}']=sprite(f'digit_{int(big)}_{d}', str(d), big)
    for name,text,big in [
        ('rhythm','RHYTHM',True),('start','KEY2 START',False),
        ('select','SELECT',True),('prev','KEY1 PREV',False),('next','KEY4 NEXT',False),
        ('listen_hint','KEY3 LISTEN',False),('arrow','>',True),('small_arrow','>',False),
        ('combo','COMBO',True),('pause','PAUSE',True),('resume','SW2 RESUME',False),
        ('listen','LISTEN',False),('result','RESULT',True),('perfect','PERFECT',False),
        ('good','GOOD',False),('miss','MISS',False),('max','MAX COMBO',False),
        ('restart','KEY2 RESTART',False),('finished','FINISHED',True),('replay','KEY2 REPLAY',False),
        ('auto','AUTO',True),('manual','MANUAL',True),('song','SONG ',False),('custom','CUSTOM',False),
        ('tf_load','TF LOAD',False),('tf_fail','TF FAIL',False)]: ids[name]=sprite(name,text,big)
    # Judge sprites share the union window; placement and sizes baked on PC.
    for big in (False,True):
        for typ,text in enumerate(('PERFECT','GOOD','MISS'),1):
            origin=(236 if typ==1 else 272) if big else (264 if typ==1 else 288)
            ids[f'judge_{int(big)}_{typ}']=sprite(f'judge_{int(big)}_{typ}',text,big,168,32,origin-236,0 if big else 4)
    assert len(sprites)<=64
    ops=[[] for _ in range(9)]  # states 0..7; 8 = LISTEN finished
    def op(state,x0,x1,y0,y1,kind=SOLID,arg=0,color=WHITE,cond=0):
        # 48 bits: x0[9:0],x1[19:10],y0[28:20],kind[31:29],arg[37:32],color[41:38],cond[47:42]
        word=x0|(x1<<10)|(y0<<20)|(kind<<29)|(arg<<32)|(color<<38)|(cond<<42)
        ops[state].append((y0,y1,word))
    def label(state,name,x,y,color=WHITE,cond=0,width=None):
        sid=ids[name]; h=32 if name in {'rhythm','select','arrow','combo','pause','result','finished','auto','manual'} else 24
        # Sprite width is explicit to preserve all transparent cells.
        texts={'rhythm':144,'start':160,'select':144,'prev':144,'next':144,'listen_hint':176,
               'arrow':24,'small_arrow':16,'combo':120,'pause':120,'resume':160,'listen':96,
               'result':144,'perfect':112,'good':64,'miss':64,'max':144,'restart':192,
               'finished':192,'replay':176,'auto':96,'manual':144,'song':80,'custom':96,
               'tf_load':112,'tf_fail':112}
        op(state,x,x+(width or texts[name]),y,y+h,MASK,sid,color,cond)
    def border(s,x0,x1,y0,y1,color,cond=0):
        op(s,x0,x1,y0,y0+2,color=color,cond=cond);op(s,x0,x1,y1-2,y1,color=color,cond=cond)
        op(s,x0,x0+2,y0+2,y1-2,color=color,cond=cond);op(s,x1-2,x1,y0+2,y1-2,color=color,cond=cond)
    def number(s,x,y,which,big=True,color=WHITE,cond=0):
        # Four cells; thousands cell is transparent when zero; other leading
        # zeros are suppressed exactly as the frozen number task.
        cw,h=(24,32) if big else (16,24)
        for d in range(4):op(s,x-cw+d*cw,x+d*cw,y,y+h,NUMBER,(which<<3)|(int(big)<<2)|d,color,cond)
    def song(s,x,y,which):op(s,x,x+112,y,y+24,SONG,which,WHITE)
    label(1,'rhythm',248,64);label(1,'start',240,416,CYAN)
    label(2,'prev',64,104,MUTED);label(2,'next',352,104,MUTED)
    op(2,112,224,240,264,TF,0,GOLD)
    number(2,112,288,4,False,WHITE,1)
    label(2,'small_arrow',40,248,CYAN) # legacy '<' has no glyph, intentionally empty below
    # The old glyph set has no '<': keep the empty rectangle, not invented art.
    ops[2].pop();label(2,'small_arrow',584,248,CYAN)
    label(2,'select',64,64);song(2,112,176,0);song(2,392,176,1)
    label(2,'start',64,384);label(2,'next',336,384,MUTED);label(2,'listen_hint',192,424)
    border(2,56,304,136,344,CYAN);border(2,336,584,136,344,MUTED)
    label(2,'arrow',112,256,CYAN)
    for s in (3,4):
        op(s,40,240,102,104,color=ACCENT);op(s,40,44,16,104,color=ACCENT)
        label(s,'combo',52,24,ACCENT);number(s,160,64,3,True,WHITE,2)
        op(s,236,404,358,390,JUDGE,0,CYAN)
        border(s,444,608,20,56,CYAN,3)
        op(s,452,596,24,56,MODE,0,CYAN)
        op(s,0,640,352,354,color=ACCENT)
        # The key plates, center targets and numbers are assets. Live fill,
        # brackets/impact are a single shared lane overlay in the FPGA.
        for lane in range(4):
            c=128+lane*128
            op(s,c-27,c+27,404,476,color=8+lane)
            op(s,c-25,c+25,406,474,color=PANEL)
            op(s,c-1,c+1,414,426,color=MUTED)
            op(s,c-12,c+12,438,470,LANE,lane,WHITE)
        if s==4:
            op(s,192,432,176,256,color=PANEL);border(s,192,432,176,256,GOLD)
            label(s,'pause',232,192,GOLD);label(s,'resume',216,224)
    for s in (6,7):
        label(s,'listen',40,24,ACCENT);song(s,40,52,0)
        if s==7:label(s,'pause',248,424,GOLD)
    border(5,80,560,112,416,MUTED)
    for name,y,color,which in [('perfect',144,CYAN,0),('good',200,GOLD,1),('miss',256,PINK,2),('max',312,CYAN,4)]:
        label(5,name,128,y,color);number(5,400,y,which,True,WHITE if which==4 else color)
    label(5,'result',64,64);label(5,'restart',192,376)
    label(8,'finished',224,168,ACCENT);label(8,'replay',224,256)
    # Each line fetches its command list before x=40. Lists are deduplicated;
    # transparent mask words are separately deduplicated across all sprites.
    lists={};commands=[];rowmap=[];max_ops=0
    for state in range(9):
        for y in range(512):
            row=tuple(w for y0,y1,w in ops[state] if y0<=y<y1)
            max_ops=max(max_ops,len(row))
            if row not in lists:
                lists[row]=len(commands);commands.extend(row);commands.append(0)
            rowmap.append(lists[row])
    assert max_ops<=12 and len(commands)<4096 and len(masks)<4096
    out.mkdir(parents=True,exist_ok=True)
    def write(name,values,width):
        (out/name).write_text(''.join(f'{v:0{width}x}\n' for v in values),encoding='ascii')
        variables={'ui_directory':'directory_rom','ui_y_bands':'y_bands','ui_rows':'row_lists','ui_commands':'command_rom',
                   'ui_mask_rows':'mask_rows','ui_masks':'mask_rom','music_columns':'columns',
                   'music_profiles':'profiles','music_material_rows':'materials','music_material_pixels':'materials','music_palette':'colors',
                   'music_intro_rows':'intro_rows','m3_columns':'m3_columns','m3_rows':'m3_rows'}
        key=Path(name).stem
        bits={'ui_directory':9,'ui_y_bands':6,'ui_rows':8,'ui_commands':16,'ui_mask_rows':10,'ui_masks':32,
              'music_columns':36,'music_profiles':7,'music_material_rows':96,'music_material_pixels':4,'music_palette':24,
              'music_intro_rows':63,'m3_columns':8,'m3_rows':8}[key]
        # Follow TD's official rom_style template with explicit initial
        # assignments generated from the identical binary asset. ROM contents
        # and actual block mapping are checked separately from RTL simulation.
        (out/(key+'_init.vh')).write_text(''.join(f"{variables[key]}[{i}] <= {bits}'h{v:0{width}x};\n" for i,v in enumerate(values)),encoding='ascii')
    # Two-level row directory: one 512-entry Y map, then 9*64 short lists.
    # Do not allocate full frame masks or 4096-word mostly-empty memories.
    bands={};ymap=[];bandrows=[]
    for y in range(512):
        vector=tuple(rowmap[s*512+y] for s in range(9))
        if vector not in bands:bands[vector]=len(bands);bandrows.append(vector)
        ymap.append(bands[vector])
    assert len(bands)<=64 and len(commands)<=256 and len(masks)<=1024
    write('ui_y_bands.hex',ymap,2)
    write('ui_rows.hex',[bandrows[b][s] if b<len(bandrows) else 0 for s in range(16) for b in range(64) if s<9]+[0]*(7*64),2)
    # 512 Y indices + 9*56 state/row pointers fit one 1024x9 ERAM.
    # The hblank sequencer shares its read port; no extra pixel latency.
    assert len(bandrows)<=56
    directory=ymap+[bandrows[b][s] if b<len(bandrows) else 0 for s in range(9) for b in range(56)]
    write('ui_directory.hex',directory+[0]*(1024-len(directory)),3)
    packed_commands=[(word>>shift)&65535 for word in commands for shift in (0,16,32)]
    assert len(packed_commands)<=768
    wave_rows=[]
    for phase in range(16):
        radius=phase+1
        for y in range(16):
            xs=[x for x in range(16) if (radius-1)**2<=x*x+y*y<radius**2]
            wave_rows.append((256|(max(xs)<<4)|min(xs)) if xs else 0)
    write('ui_commands.hex',packed_commands+[0]*(768-len(packed_commands))+wave_rows,4)
    write('ui_mask_rows.hex',[v for rows in sprites for v in rows]+[0]*(2048-len(sprites)*32),3)
    write('ui_masks.hex',masks+[0]*(1024-len(masks)),8)
    vh='\n'.join(f'localparam [5:0] AS_{k.upper()}=6\'d{v};' for k,v in ids.items())+'\n'
    (out/'m2v_display_asset_ids.vh').write_text(vh,encoding='ascii')
    bake_music(write)
    manifest={'format':1,'resolution':[640,480],'frozen_font_source':'m2v_ui_compositor.v',
              'sprites':len(sprites),'command_words':len(commands),'mask_words':len(masks),
              'unique_row_lists':len(lists),'y_bands':len(bands),'max_commands_per_line':max_ops,
              'files':{p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in out.glob('*.hex')}}
    (out/'manifest.json').write_text(json.dumps(manifest,indent=2)+'\n',encoding='utf-8')
    print(json.dumps(manifest,indent=2))


def bake_music(write):
    """Both frozen themes become column descriptors + shared material rows.

    The same three ROM accesses handle fixed sprites and energy-indexed
    sprites. Shape scaling, bevels, tips, shoulders and palette brightness
    are computed here. FPGA only selects a profile and reads its pixels.
    """
    source=(ROOT/'src/hdl/m2v_music_visual.v').read_text(encoding='utf-8-sig')
    shoulder={int(k):int(v) for k,v in re.findall(r"8'd(\d+):wing_shoulder=8'd(\d+)",source)}
    crystal={int(k):int(v,16) for k,v in re.findall(r"7'd(\d+):crystal_row=96'h([0-9a-f]+)",source)}
    colors={int(k):int(v,16) for k,v in re.findall(r"4'd(\d+):crystal_palette=24'h([0-9a-f]+)",source)}
    rows=[0];rowids={0:0}
    def material_row(v):
        if v not in rowids:rowids[v]=len(rows);rows.append(v)
        return rowids[v]
    profiles=[0]*2048
    # Fixed sprite profiles share the unused low part of the row directory.
    for kind,(height,base) in enumerate(((64,0),(80,80),(54,160))):
        for y in range(height):
            sy=y+(y>>2) if kind==0 else y if kind==1 else y+(y>>1)
            profiles[base+y]=material_row(crystal.get(sy,0))
    for half_length in range(6,30):
        length=half_length*2+1
        for y in range(64):
            pixels=0
            if y<length:
                remaining=length-y;center=8+(y>>5)
                half=(remaining>>1) if remaining<8 else 1 if y<2 else 3
                for x in range(16):
                    if abs(x-center)<=half:pixels|=(1 if x==center else 2 if x<center else 3)<<(4*x)
            profiles[half_length*64+y]=material_row(pixels)
    assert len(rows)<=128
    columns=[]
    # One ROM, same addressing for all songs. Bit35 selects an asset's fixed
    # or energy-indexed profile, not a song-specific RTL implementation.
    for style in range(2):
        for dx in range(256):
            if style==0:
                kind=0 if dx<106 else 1 if dx<146 else 2
                cx=(86,126,166)[kind];top=(180,184,181)[kind];base=(0,80,160)[kind]
                band_left,band_right=((0,1),(2,3),(1,2))[kind]
                valid=cx-12<=dx<cx+12
                columns.append(top|(base<<8)|(((dx-(cx-12))&31)<<16)|(band_left<<21)|(band_right<<23)|((64,80,54)[kind]<<25)|(int(valid)<<34))
            else:
                slot=(dx-76)//16;valid=0<=slot<9
                sx=(dx-76)&15;slot=max(0,min(8,slot))
                top=shoulder.get(84+slot*16,255)+2
                half_length=6+min(slot,8-slot)*2
                band=0 if slot<2 else 1 if slot<4 else 2 if slot<7 else 3
                a,b=shoulder.get(dx,255),shoulder.get((dx-1)&255,255)
                lo,hi=min(a,b),max(a,b)
                columns.append(lo|(hi<<8)|((top&255)<<16)|(half_length<<24)|(sx<<28)|(band<<32)|(int(valid)<<34)|(1<<35))
    write('music_columns.hex',columns,9)
    write('music_profiles.hex',profiles,2)
    write('music_material_rows.hex',rows+[0]*(128-len(rows)),24)
    write('music_material_pixels.hex',[(row>>(x*4))&15 for row in rows+[0]*(128-len(rows)) for x in range(32)],1)
    palette=[]
    wing=((0xc3ab7d,0x9b8055,0x71542e),(0xecd6a4,0xc8a36a,0x926c36),(0xfff4d5,0xecc27e,0xac813f))
    for style in range(2):
        for tier in range(4):
            for index in range(16):
                if style==0:
                    rgb=colors.get(index,0);components=[(rgb>>n)&255 for n in (16,8,0)]
                    components=[c if tier>=2 else c-(c>>2) if tier==1 else (c>>1)+(c>>4) for c in components]
                    rgb=(components[0]<<16)|(components[1]<<8)|components[2]
                else:rgb=wing[min(tier,2)][index-1] if 1<=index<=3 else 0
                palette.append(rgb)
    write('music_palette.hex',palette,6)
    # Intro ring: small distributed row resource; bounds and required energies
    # for each directional stroke are baked, with no runtime circle geometry.
    halo={int(k):int(v,16) for k,v in re.findall(r"6'd(\d+):halo_bounds=12'h([0-9a-f]+)",source)}
    intro=[]
    def stroke(lo,hi,offset,scale):
        if lo<offset<=hi:lo=offset
        valid=lo>=offset and lo<128
        need=lambda x:max(0,(x-offset)//scale)
        valid=valid and need(lo)<16
        return (lo&127)|((hi-lo if need(hi)<16 else 0)<<7)|((min(15,need(lo)))<<8)|((min(15,need(hi)))<<12)|(int(valid)<<16)
    for dy in range(128):
        # Spoke2: dx==dy or dy+1, length=1+E => min E=dx-44.
        diag=stroke(dy,dy+1,44,1)
        # Spoke1: dx==2*dy or +1, length=2+2E.
        shallow=stroke(2*dy,2*dy+1,56,2)
        # Spoke4: dy==2*dx or 2*dx+1, length=2+2E in Y.
        steep=(dy//2)|((min(15,max(0,(dy-56)//2)))<<8)|((min(15,max(0,(dy-56)//2)))<<12)|(int(56<=dy<88)<<16)
        intro.append(halo.get(dy,0)|(diag<<12)|(shallow<<29)|(steep<<46))
    write('music_intro_rows.hex',intro,16)
    xflags=[];yflags=[]
    for x in range(128):xflags.append(sum(int(v)<<i for i,v in enumerate((39<=x<89,33<=x<95,x<35 or x>=93,54<=x<74,63<=x<65,59<=x<69))))
    for y in range(128):yflags.append(sum(int(v)<<i for i,v in enumerate((54<=y<122,80<=y<120,48<=y<128,y<50 or y>=126,44<=y<52,48<=y<52,62<=y<74,66<=y<70))))
    write('m3_columns.hex',xflags,2);write('m3_rows.hex',yflags,2)

if __name__=='__main__':
    ap=argparse.ArgumentParser();ap.add_argument('--out',type=Path,default=ROOT/'assets/display_compiled')
    bake(ap.parse_args().out)
