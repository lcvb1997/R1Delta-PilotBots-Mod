# Pictures of the paint menu: the loadout picture of each Titan in each paint (portrait.py), and the chips of the buttons.
import sys,os,io,struct; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from PIL import Image,ImageDraw
D='materials/ui/menu/pilotbots_paint/'
def read_dxt5(p):
    d=open(p,'rb').read(); w,h=struct.unpack_from('<HH',d,16); assert struct.unpack_from('<I',d,52)[0]==15
    n=((w+3)//4)*((h+3)//4)*16
    dds=b'DDS '+struct.pack('<7I44x',124,0x81007,h,w,n,0,1)+struct.pack('<2I4s5I',32,4,b'DXT5',0,0,0,0,0)+struct.pack('<5I',0x1000,0,0,0,0)
    return Image.open(io.BytesIO(dds+d[-n:])).convert('RGBA')
def vtf5(im):
    w,h=im.size; assert w%4==0 and h%4==0
    b=io.BytesIO(); im.save(b,'DDS',pixel_format='DXT5'); px=b.getvalue()[128:]; assert len(px)==w*h
    # 8960: the flags of the game's own menu pictures (no mips, no LOD, 8 bit alpha)
    head=bytes.fromhex('56544600070000000200000050000000')+struct.pack('<HHIHH4x3f4xfIBiBBH',w,h,8960,1,0,.5,.5,.5,1.0,15,1,-1,0,0,1)
    return head+b'\0'*(80-len(head))+px
def chip(rgb,none=False):
    n=256; y,x=np.mgrid[0:n,0:n]/n
    k=(1.18-.42*y+.10*np.exp(-((x-.3)**2+(y-.2)**2)*9))[...,None]
    im=Image.fromarray((np.clip(rgb*1.15*k+.03,0,1)*255).astype('uint8')).convert('RGBA'); d=ImageDraw.Draw(im)
    if none: d.line((34,n-34,n-34,34),fill=(190,70,60,255),width=20)
    d.rounded_rectangle((3,3,n-4,n-4),26,outline=(12,16,20,255),width=10)
    mask=Image.new('L',(n,n)); ImageDraw.Draw(mask).rounded_rectangle((2,2,n-3,n-3),28,fill=255); im.putalpha(mask)
    return im.resize((128,128),Image.LANCZOS)
def save(root,n,im):
    open(root+D+n+'.vtf','wb').write(vtf5(im))
    open(root+D+n+'.vmt','w').write('Basic\n{\n\t$basetexture\t\t"ui/menu/pilotbots_paint/%s"\n\t$translucent\t\t1\n\t$vertexcolor\t\t1\n\t$vertexalpha\t\t1\n\t$ignorez\t\t\t1\n}\n'%n)
def titan(a):
    import portrait,designs
    root,k=a; save(root,k+'_none',portrait.draw(k))
    for p in designs.PAINTS: save(root,k+'_'+p[0],portrait.draw(k,p))
def main(root,portraits=True):
    import designs
    from concurrent.futures import ProcessPoolExecutor
    os.makedirs(root+D,exist_ok=True); save(root,'chip_none',chip(np.full((256,256,3),.48),True))
    for p in designs.PAINTS: save(root,'chip_'+p[0],chip(designs.chip(p,256)))
    if portraits:
        with ProcessPoolExecutor(3) as e: list(e.map(titan,[(root,k) for k in ('atlas','ogre','stryder')]))
