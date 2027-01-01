import sys,os,io,struct; sys.path.insert(0,'paint')
from vtf import load
from PIL import Image,ImageFilter
import numpy as np
from concurrent.futures import ThreadPoolExecutor
O='paint/orig/materials/models/titans/'; A='paint/addon/PilotBots.TitanPaint_Test/materials/models/titans/'
COLOR=np.array([0.11,0.25,0.60])          # paint, sRGB
JOBS=[('atlas_imc_urb/titan_atlas_imc_chassi_a_urb_col','atlas_mcor_urb/titan_atlas_mcor_chassi_a_urb_col','atlas_imc_urb_fireteam_kodai/titan_atlas_imc_chassi_a_urb_col'),
('atlas_imc_urb/titan_atlas_imc_chassi_b_urb_col','atlas_mcor_urb/titan_atlas_mcor_chassi_b_urb_col','atlas_imc_urb_fireteam_kodai/titan_atlas_imc_chassi_b_urb_col'),
('atlas_imc_urb/titan_atlas_imc_head_a_urb_col','atlas_mcor_urb/titan_atlas_mcor_head_a_urb_col','atlas_imc_urb_fireteam_kodai/titan_atlas_imc_head_a_urb_col'),
('atlas_rodeo_top/titan_atlas_imc_rodeo_top_col','atlas_rodeo_top/mcor/titan_atlas_mcor_rodeo_top_col','atlas_rodeo_top_fireteam_kodai/titan_atlas_imc_rodeo_top_col'),
('atlas_viewhands/imc_imprint/titan_atlas_imc_viewhands_col','atlas_viewhands/mcor_imprint/titan_atlas_mcor_viewhands_col','atlas_viewhands_fireteam_kodai/titan_atlas_imc_viewhands_col')]
def ss(a,b,x): t=np.clip((x-a)/(b-a),0,1); return t*t*(3-2*t)
def lum(a): return a@np.array([.299,.587,.114])
def blur(m,r): return np.asarray(Image.fromarray((np.clip(m,0,1)*255).astype('uint8')).filter(ImageFilter.GaussianBlur(r)),float)/255
def dxt(im):
    b=io.BytesIO(); im.save(b,'DDS',pixel_format='DXT1'); return b.getvalue()[128:]
def save(im,p):
    w,h=im.size; mips=[]; m=im
    while True:
        q=Image.new('RGB',(max(4,m.width),max(4,m.height))); q=m if m.width>=4 else m.resize((4,4)); d=dxt(q); assert len(d)==max(8,m.width*m.height//2),(m.size,len(d)); mips.append(d)
        if m.width==1: break
        m=m.resize((m.width//2,m.height//2),Image.BOX)
    head=bytearray(bytes.fromhex('56544600070000000200000050000000'))+struct.pack('<HHIHH4x3f4xfIBiBBH',w,h,0,1,0,.5,.5,.5,1.0,13,len(mips),-1,0,0,1)
    head+=b'\0'*(80-len(head)); assert len(head)==80
    os.makedirs(os.path.dirname(p),exist_ok=True); open(p,'wb').write(bytes(head)+b''.join(reversed(mips)))
def job(j):
    i,m,o=j; I=np.asarray(load(O+i+'.vtf'),float)/255; M=np.asarray(load(O+m+'.vtf').resize((I.shape[1],I.shape[0])),float)/255
    L=lum(I); k=I.shape[0]/2048
    sat=lambda a:(a.max(2)-a.min(2))/(a.max(2)+.05)
    Lb=blur(L,6*k+1)
    chroma=lambda a:a/(a.sum(2,keepdims=True)+.15)
    d=np.abs(chroma(I)-chroma(M)).sum(2)
    paint=np.maximum(ss(.30,.46,Lb), ss(.05,.12,blur(d*4,3*k+1)/4)*ss(.16,.28,Lb))
    warm=ss(.05,.16,I[...,0]-I[...,2])*ss(.18,.4,sat(I))        # rust, leather, yellow marks
    dark=ss(.10,.24,L)
    mask=paint*dark*(1-.85*warm)
    ref=.62
    s=np.clip(L/ref,0,1.6)[...,None]
    col=(COLOR*np.minimum(s,1)**1.25+np.clip(s-1,0,1)*.45)*.88+I*.12
    out=I*(1-mask[...,None])+col*mask[...,None]
    im=Image.fromarray((np.clip(out,0,1)*255+.5).astype('uint8')); save(im,A+o+'.vtf')
    return o,mask.mean(),im.resize((400,400))
if __name__=='__main__':
    S=Image.new('RGB',(2000,800))
    with ThreadPoolExecutor(3) as e:
        for c,(j,r) in enumerate(zip(JOBS,e.map(job,JOBS))):
            print(r[0],'painted %.0f%%'%(r[1]*100),os.path.getsize(A+r[0]+'.vtf')); S.paste(load(O+j[0]+'.vtf').resize((400,400)),(c*400,0)); S.paste(load(A+r[0]+'.vtf').resize((400,400)),(c*400,400))
    S.save('paint/out.png')
    G=os.environ['LOCALAPPDATA']+'/R1Delta/current/r1delta/materials/models/titans/'+JOBS[0][2]+'.vtf'
    a=open(G,'rb').read(80); b=open(A+JOBS[0][2]+'.vtf','rb').read(80); print('header differs at',[(x,a[x],b[x]) for x in range(80) if a[x]!=b[x]])
