"""Convert the selected transparent crystal to one asynchronous indexed ROM.

24x80, 15 opaque colors plus transparent index0. Retains real black material.
No background recoloring; only actual sprite pixels receive audio gain.
"""
from pathlib import Path
from PIL import Image
import numpy as np,json,argparse,hashlib

def build(source,out,width=24,height=80,name='crystal'):
 out.mkdir(parents=True,exist_ok=True)
 rgba=Image.open(source).convert('RGBA');bounds=rgba.getchannel('A').point(lambda a:255 if a>=128 else 0).getbbox()
 if bounds is None:raise ValueError('Empty transparent asset')
 rgba=rgba.crop(bounds).resize((width,height),Image.Resampling.LANCZOS)
 v=np.asarray(rgba);visible=v[:,:,3]>=128
 if visible.all():raise ValueError('Sprite must have transparent silhouette')
 strip=Image.fromarray(v[:,:,:3][visible].reshape(1,-1,3))
 pal=strip.quantize(colors=15,method=Image.Quantize.MAXCOVERAGE).getpalette()[:45]
 colors=np.array(pal,dtype=np.int16).reshape(15,3)
 dist=((v[:,:,:3].astype(np.int32)[:,:,None,:]-colors[None,None,:,:])**2).sum(axis=3)
 ids=np.where(visible,dist.argmin(axis=2)+1,0).astype(np.uint8)
 actual=np.zeros((height,width,4),dtype=np.uint8);actual[:,:,:3]=colors[np.maximum(ids.astype(np.int16)-1,0)];actual[:,:,3]=np.where(ids,255,0)
 Image.fromarray(actual).save(out/f'{name}_indexed.png')
 table=[]
 for y in range(height):
  word=sum(int(ids[y,x])<<(4*x) for x in range(width))
  table.append(f"            7'd{y}:{name}_row={width*4}'h{word:0{width}x};")
 code=f'    function [{width*4-1}:0] {name}_row;\n        input [6:0] row;\n        begin case(row)\n'+'\n'.join(table)+f'\n            default:{name}_row=0;\n        endcase end\n    endfunction\n'
 code+=f'    function [23:0] {name}_palette;\n        input [3:0] index;\n        begin case(index)\n'
 for i,c in enumerate(colors,1):code+=f"            4'd{i}:{name}_palette=24'h{int(c[0]):02x}{int(c[1]):02x}{int(c[2]):02x};\n"
 code+=f'            default:{name}_palette=0;\n        endcase end\n    endfunction\n'
 (out/f'{name}_rom.vh').write_text(code,encoding='ascii')
 (out/'manifest.json').write_text(json.dumps({'format':f'{width}x{height}, 4-bit indexed, 15 material colors + transparent0','table_bits':width*height*4,'palette_bits':360,'opaque_pixels':int(visible.sum()),'source_alpha_bounds':bounds,'real_black_opaque':True,'runtime_alpha':False,'TF_bytes':0,'source_sha256':hashlib.sha256(source.read_bytes()).hexdigest(),'rom_sha256':hashlib.sha256(code.encode('ascii')).hexdigest(),'implementation':'inline asynchronous palette ROM, no pixel latency change'},indent=2),encoding='utf8')
 return code

if __name__=='__main__':
 parser=argparse.ArgumentParser();parser.add_argument('--source',type=Path,required=True);parser.add_argument('--out',type=Path,required=True);parser.add_argument('--width',type=int,default=24);parser.add_argument('--height',type=int,default=80);parser.add_argument('--name',default='crystal');args=parser.parse_args();build(args.source,args.out,args.width,args.height,args.name)
