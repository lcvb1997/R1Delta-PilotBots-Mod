# Draws a Titan with any paint: poses the model (arms down), finds what each pixel shows once, then colors it per paint.
import sys,os,struct; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
import numpy as np, bake, titans as t, designs as d, paints as p
from PIL import Image
W,HH,SS=368,432,2
def rot(ax,a):
    c,s=np.cos(a),np.sin(a); return np.array({'x':[[1,0,0],[0,c,-s],[0,s,c]],'y':[[c,0,s],[0,1,0],[-s,0,c]],'z':[[c,-s,0],[s,c,0],[0,0,1]]}[ax])
def posed(k):
    V,M,bones,_=bake.mesh('models/titans/%s/%s_titan'%(k,k)); m=open(bake.R+'models/titans/%s/%s_titan.mdl'%(k,k),'rb').read()
    bi,=struct.unpack_from('<i',m,160); par=[struct.unpack_from('<i',m,bi+216*i+4)[0] for i in range(len(bones))]
    G=[np.eye(4) for _ in bones]; about=lambda R,c:np.block([[R,(np.array(c)-R@np.array(c))[:,None]],[np.zeros((1,3)),np.ones((1,1))]])
    Wd={}; D={}
    def world(i):
        if i not in Wd:
            o=bi+216*i; x,y,z,w_=struct.unpack_from('<4f',m,o+44); L=np.eye(4); L[:3,3]=struct.unpack_from('<3f',m,o+32)
            L[:3,:3]=[[1-2*(y*y+z*z),2*(x*y-z*w_),2*(x*z+y*w_)],[2*(x*y+z*w_),1-2*(x*x+z*z),2*(y*z-x*w_)],[2*(x*z-y*w_),2*(y*z+x*w_),1-2*(x*x+y*y)]]
            Wd[i]=world(par[i])@L if par[i]>=0 else L
        return Wd[i]
    for i,n in enumerate(bones): D[i]=world(i)@np.vstack([np.array(struct.unpack_from('<12f',m,bi+216*i+96)).reshape(3,4),[0,0,0,1]])
    done=set()
    def turn(i):
        if i in done: return
        done.add(i); n=bones[i]; q=par[i]
        if '_fin' in n and (q<0 or ('_fin' not in bones[q] and 'wrist' not in bones[q])): q=bones.index('def_%s_wrist'%n[4])
        if q>=0: turn(q)
        A=G[q] if q>=0 else np.eye(4); s=1 if '_l_' in n else -1
        if '_fin' in n:
            # the fingers' rest pose is pulled apart; the skeleton says where they belong
            v=bones.index('def_%s_wrist'%n[4]); G[i]=G[v]@np.linalg.inv(D[v])@D[i]; return
        if n in('def_l_shoulder','def_r_shoulder'): A=A@about(rot('x',-.12)@rot('z',-s*1.05),(s*48.1,185.3,-10.2))
        if n in('def_l_elbow','def_r_elbow'): A=A@about(rot('y',-s*.75),(s*93.7,185.3,-10.2))
        if n in('def_l_thigh','def_r_thigh'): A=A@about(rot('z',s*.10)@rot('x',-.10*s),(s*23.4,121.1,1.3))
        G[i]=A
    for i in range(len(bones)): turn(i)
    G=np.array(G); w=V['w'].copy(); b=V['b'].astype(int); w[:,2]=np.where(V['n']<3,0,w[:,2]); w[:,1]=np.where(V['n']<2,0,w[:,1]); w/=w.sum(1,keepdims=True)
    Q=np.einsum('ij,ijkl->ikl',w,G[b]); P=np.einsum('ikl,il->ik',Q[:,:3,:3],V['p'])+Q[:,:3,3]; N=np.einsum('ikl,il->ik',Q[:,:3,:3],V['nm'])
    return V,M,P,N
def buffers(k,yaw=.45):
    f=t.H+'r_%s.npz'%k
    if os.path.exists(f): return np.load(f)
    V,M,P,N=posed(k); PP=P; fin=['_fin' in q for q in bake.mesh('models/titans/%s/%s_titan'%(k,k))[2]]; R=rot('x',.06)@rot('y',-yaw); P=(P-[0,118,0])@R.T; N=N@R.T; w,h=W*SS,HH*SS; dist=620.
    s=dist/(dist-P[:,2]); sc=h/262.; X=w/2+P[:,0]*s*sc; Y=h/2-P[:,1]*s*sc
    Z=np.full((h,w),-1e9); I=np.zeros((h,w),'i1'); U=np.zeros((h,w,2),'f4'); NN=np.zeros((h,w,3),'f4'); names=[x[1].split('/')[-1] for x in t.TITANS[k]]
    for part,alt,tex,T in M:
        n=tex.replace('\\','/').split('/')[-1].lower()
        if alt or 'marker' in n or 'decal' in n or 'debug' in n: continue
        idn=names.index(n)+1 if n in names else 50 if 'lens' in n or 'lcd' in n else 40
        for a in T:
            if fin[V['b'][a[0],0]]: continue
            x,y=X[a],Y[a]; x0,x1=int(max(x.min(),0)),int(min(x.max()+1,w-1)); y0,y1=int(max(y.min(),0)),int(min(y.max()+1,h-1))
            if x1<=x0 or y1<=y0: continue
            q=(y[1]-y[2])*(x[0]-x[2])+(x[2]-x[1])*(y[0]-y[2])
            if abs(q)<1e-6: continue
            gx,gy=np.meshgrid(np.arange(x0,x1+1),np.arange(y0,y1+1)); l0=((y[1]-y[2])*(gx-x[2])+(x[2]-x[1])*(gy-y[2]))/q; l1=((y[2]-y[0])*(gx-x[2])+(x[0]-x[2])*(gy-y[2]))/q; l2=1-l0-l1
            z=l0*P[a[0],2]+l1*P[a[1],2]+l2*P[a[2],2]; S=(slice(y0,y1+1),slice(x0,x1+1)); i=(l0>=-1e-3)&(l1>=-1e-3)&(l2>=-1e-3)&(z>Z[S])
            if not i.any(): continue
            Z[S][i]=z[i]; I[S][i]=idn; L=np.stack([l0[i],l1[i],l2[i]],1); U[S][i]=L@V['uv'][a]; NN[S][i]=L@N[a]
    np.savez_compressed(f,I=I,U=U,N=NN,Z=Z); return np.load(f)
def picture(t_,key,paint,size=1024,box=None):
    """the paint picture (as the game multiplies it: .5 = unchanged) of a texture"""
    A,B,m,g=t.stock(t_,key); mm=np.asarray(Image.fromarray((m*255).astype('uint8')).resize((1024,1024),Image.BOX),float)[...,None]/255
    c=d.colors(paint,t.body(t_,key))/p.GREY; x=np.clip(.5*(1+np.minimum(mm*1.6,1)*(c-1)),0,1)
    im=Image.fromarray((x*255+.5).astype('uint8')); return im if size==1024 else im.resize((size,size) if np.isscalar(size) else size,Image.BOX)
def base(t_,key,team=0):
    q=t.stock(t_,key); m=q[2][...,None]; return q[team]*(1-m)+q[3][...,None]*m
def look(im,uv):
    h,w=im.shape[:2]; x=(uv[...,0]%1)*w-.5; y=(uv[...,1]%1)*h-.5; x0=np.floor(x).astype(int); y0=np.floor(y).astype(int); fx=(x-x0)[...,None]; fy=(y-y0)[...,None]
    g=lambda a,b:im[a%h,b%w]
    return (g(y0,x0)*(1-fx)+g(y0,x0+1)*fx)*(1-fy)+(g(y0+1,x0)*(1-fx)+g(y0+1,x0+1)*fx)*fy
_s={}
def draw(k,paint=None,size=512,scale=1.):
    if k not in _s:
        b=buffers(k); I=b['I']; n=b['N']/(np.linalg.norm(b['N'],axis=2,keepdims=True)+1e-6); n=np.where(n[...,2:]<0,-n,n); l=np.array([.45,.65,.62]); l/=np.linalg.norm(l); r=np.array([-.8,.25,.35]); r/=np.linalg.norm(r); hv=l+[0,0,1]; hv/=np.linalg.norm(hv)
        dif=np.clip(n@l,0,1); light=(.30+.16*n[...,1]+1.25*dif)[...,None]*np.array([1.04,1.,.95])+(np.clip(n@r,0,1)*.5)[...,None]*np.array([.7,.9,1.15])
        spec=(np.clip(n@hv,0,1)**26*.20+(1-np.clip(n[...,2],0,1))**3*.10)[...,None]
        # soft dark where something stands in front
        _s[k]=(I,b['U'],light,spec,{e[0]:(base(k,e[0]),t.stock(k,e[0])[0]) for e in t.TITANS[k]})
    I,U,light,spec,B=_s[k]; C=np.zeros(I.shape+(3,)); C[I==40]=.02; C[I==50]=(.2,.5,.9)
    for i,e in enumerate(t.TITANS[k]):
        w=I==i+1
        if not w.any(): continue
        if paint is None: v=look(B[e[0]][1],U[w])
        else: v=np.clip(look(B[e[0]][0],U[w])*2*look(np.asarray(picture(k,e[0],paint,max(64,int(size*e[3]))),float)/255,U[w]),0,1)
        C[w]=p.lin(v)
    o=p.srgb(np.clip(C*light*1.9+spec*(C*2+.12),0,1)); a=(I>0)[...,None]*1.
    im=Image.fromarray((np.dstack([o*a,a])*255+.5).astype('uint8'),'RGBA').resize((W,HH),Image.BOX); q=np.asarray(im,float)
    q=np.dstack([np.where(q[...,3:]>0,q[...,:3]*255/np.maximum(q[...,3:],1),0),q[...,3]]); return Image.fromarray(np.clip(q,0,255).astype('uint8'),'RGBA')
def warm(k): buffers(k)
if __name__=='__main__':
    from concurrent.futures import ProcessPoolExecutor
    with ProcessPoolExecutor(3) as e: list(e.map(warm,t.TITANS))
    S=Image.new('RGBA',(W*4,HH*3),(62,68,74,255)); D={x[0]:x for x in d.PAINTS}
    for y,k in enumerate(t.TITANS):
        for x,n in enumerate((None,'blue','blackline','hazard')): i=draw(k,D.get(n)); S.alpha_composite(i,(x*W,y*HH))
    S.convert('RGB').save('paint/r1.png')
