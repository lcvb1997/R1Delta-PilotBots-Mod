# The Titan textures of the addon. For each stock texture: a VTF with the stock picture as frame 0 and the same with grey
# armor as frame 1, and the stock material pointing at it. For each part of a Titan, shared by both teams: a small VTF
# with a picture per paint (frame 0 changes nothing), which the material multiplies on top. Script proxies pick the
# frames (cl_titanpaint.nut).
import sys,os,re,struct,io; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
import numpy as np, render, titans as t, designs as d
from make import dxt,Image,O
P='models/titans/pilotbots_paint/'
def dxt5(im): b=io.BytesIO(); im.save(b,'DDS',pixel_format='DXT5'); return b.getvalue()[128:]
def mips(im,enc):
    r=[]
    while True:
        r.append(enc(im if min(im.size)>=4 else im.resize((max(4,im.width),max(4,im.height)))))
        if im.size==(1,1): return r
        im=im.resize((max(1,im.width//2),max(1,im.height//2)),Image.BOX)
def head(w,h,fmt,n,m,flags=0): x=bytes.fromhex('56544600070000000200000050000000')+struct.pack('<HHIHH4x3f4xfIBiBBH',w,h,flags,n,0,.5,.5,.5,1.0,fmt,m,-1,0,0,1); return x+b'\0'*(80-len(x))
def base(root,k,key,team,limit):
    """stock picture byte by byte, and the grey one"""
    n=[x for x in t.TITANS[k] if x[0]==key][0][1+team]; s=open(O+n+'_col.vtf','rb').read(); w,h=struct.unpack_from('<HH',s,16); fmt,=struct.unpack_from('<I',s,52); assert fmt in (13,15); per=8 if fmt==13 else 16
    lv=[]; e=len(s); a,b=w,h
    while True:
        z=max(1,(a+3)//4)*max(1,(b+3)//4)*per; lv.append(s[e-z:e]); e-=z
        if (a,b)==(1,1): break
        a,b=max(1,a//2),max(1,b//2)
    assert len(lv)==s[56],(n,len(lv),s[56])
    im=Image.fromarray((np.clip(render.base(k,key,team),0,1)*255+.5).astype('uint8')); g=im.size
    if fmt==15: im.putalpha(t.load(O+n+'_col.vtf').convert('RGBA').getchannel('A'))
    if g!=(w,h): im=im.resize((w,h),Image.LANCZOS)
    while max(w,h)>limit: lv.pop(0); im=im.resize((w//2,h//2),Image.BOX); w,h=w//2,h//2
    gm=mips(im,dxt5 if fmt==15 else dxt); assert [len(x) for x in gm]==[len(x) for x in lv]
    f=P+n.split('/')[-1]; open(root+'materials/'+f+'.vtf','wb').write(head(w,h,fmt,2,len(lv),struct.unpack_from('<I',s,20)[0])+b''.join(x+y for x,y in reversed(list(zip(lv,gm)))))
    v=open(O+n+'.vmt',encoding='latin1').read(); q=lambda x:x.replace('/','\\')
    v,c=re.subn(r'("\$basetexture"\s+)"[^"]+"',lambda x:x.group(1)+'"%s"\n\t"$frame" "0"\n\t"$detailcolor" "%s"\n\t"$detailcolormode" "1"\n\t"$detailscale" "1"\n\t"$detailframe" "0"'%(q(f),q(P+'paint_%s_%s'%(k,key))),v,flags=re.I); assert c==1,(n,c)
    px=''.join('\n\t\tEntityScript\n\t\t{\n\t\t\tscriptFuncName\t"VMTCallback_TitanPaint%s"\n\t\t\tresultVar\t%s\n\t\t}\n'%z for z in (('Base','$frame'),('Frame','$detailframe')))
    v,c=re.subn(r'(Proxies"?\s*\{)',lambda x:x.group(1)+px,v,flags=re.I); assert c<2
    if not c: i=v.rindex('}'); v=v[:i]+'\n\tProxies\n\t{'+px+'\t}\n}\n'
    p=root+'materials/models/titans/'+n+'.vmt'; os.makedirs(os.path.dirname(p),exist_ok=True); open(p,'wb').write(v.encode('latin1')); return n
# frame 0: (16,32,16) and (15,31,15) in the 565 colors, mixed 2:1, are the 128 that changes nothing
NOTHING=struct.pack('<HHI',16<<11|32<<5|16,15<<11|31<<5|15,0xAAAAAAAA)
def paint(root,k,key,size):
    w,h=(size,size//2) if key=='pod' else (size,size); fr=[]
    for x in d.PAINTS: fr.append(mips(render.picture(k,key,x,(w,h)),dxt))
    lv=[NOTHING*(len(x)//8)+b''.join(f[i] for f in fr) for i,x in enumerate(fr[0])]
    open(root+'materials/'+P+'paint_%s_%s.vtf'%(k,key),'wb').write(head(w,h,13,len(fr)+1,len(lv))+b''.join(reversed(lv)))
def part(a):
    root,k,key,size=a; os.makedirs(root+'materials/'+P,exist_ok=True); limit=2048 if key in 'ab' else 1024
    for team in (0,1): base(root,k,key,team,limit)
    paint(root,k,key,size); return k,key
def write(root,size=512):
    from concurrent.futures import ProcessPoolExecutor
    J=[(root,k,e[0],int(size*(e[3] if e[0]!='pod' else .5))) for k in t.TITANS for e in t.TITANS[k]]
    with ProcessPoolExecutor(5) as e:
        for x in e.map(part,J): print(*x,end='; ',flush=True)
    print()
