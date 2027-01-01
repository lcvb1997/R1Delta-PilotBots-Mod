# Where each point of a Titan texture sits on the model: reads mdl + vvd + vtx and returns, per texture, the 3D position,
# the normal and the main bone of every texel, so a stripe can be drawn straight across the Titan's body.
import struct,os,numpy as np
R='paint/orig/'
def cstr(b,o): return b[o:b.index(b'\0',o)].decode('latin1')
def mesh(path):
    m=open(R+path+'.mdl','rb').read(); v=open(R+path+'.vvd','rb').read(); x=open(R+path+'.dx11.vtx','rb').read()
    nb,bi=struct.unpack_from('<ii',m,156); nt,to=struct.unpack_from('<ii',m,204); bs=[]
    # bone record size: the one whose names all read well
    for st in range(200,300,4):
        try: n=[cstr(m,bi+st*i+struct.unpack_from('<i',m,bi+st*i)[0]) for i in range(nb)]
        except Exception: continue
        if all(len(q)>2 and q.isprintable() and q.isascii() for q in n): bs=n; break
    for st in (44,64,48):
        try: tex=[cstr(m,to+st*i+struct.unpack_from('<i',m,to+st*i)[0]) for i in range(nt)]
        except Exception: continue
        if sum(len(q)>4 and q.isprintable() and q.isascii() for q in tex)>nt*.9: break
    nr,nf,so=struct.unpack_from('<iii',m,220); 
    ref=struct.unpack_from('<%dh'%nr,m,so)
    nl,=struct.unpack_from('<i',v,12); nv=struct.unpack_from('<8i',v,16); fx,fo,vo,_=struct.unpack_from('<4i',v,48)
    dt=np.dtype([('w','<f4',3),('b','u1',3),('n','u1'),('p','<f4',3),('nm','<f4',3),('uv','<f4',2)]); assert dt.itemsize==48
    if fx:
        F=[struct.unpack_from('<iii',v,fo+12*i) for i in range(fx)]
        V=np.concatenate([np.frombuffer(v,dt,n,vo+48*s) for l,s,n in F if l>=0])
    else: V=np.frombuffer(v,dt,nv[0],vo)
    nbp,bp=struct.unpack_from('<ii',m,232); xb,xo=struct.unpack_from('<ii',x,28); assert nbp==xb,(nbp,xb)
    out=[]
    for b in range(nbp):
        _,nm,_,mi=struct.unpack_from('<4i',m,bp+16*b); xm,xmo=struct.unpack_from('<ii',x,xo+8*b); assert nm==xm
        for k in range(nm):
            mo=bp+16*b+mi+148*k; nme,mei,nvx,vi=struct.unpack_from('<4i',m,mo+72)
            q=xo+8*b+xmo+8*k; _,lo=struct.unpack_from('<ii',x,q); q+=lo; xn,xmeo=struct.unpack_from('<ii',x,q); q+=xmeo; assert xn==nme,(xn,nme)
            for j in range(nme):
                e=mo+mei+116*j; mat,_,nvm,voff=struct.unpack_from('<4i',m,e)
                g=q+9*j; ns,sgo=struct.unpack_from('<ii',x,g)
                for s in range(ns):
                    for size in (33,25):
                        h=g+sgo+size*s; a=struct.unpack_from('<6i',x,h)
                        if 0<=a[0]<70000 and a[2]%3==0 and 0<h+a[3]+2*a[2]<=len(x): break
                    ids=np.frombuffer(x,np.dtype([('r','u1',4),('o','<u2'),('c','u1',3)]),a[0],h+a[1])['o'].astype(int)
                    I=np.frombuffer(x,'<u2',a[2],h+a[3]).astype(int); assert a[2]==0 or I.max()<a[0]
                    out.append((b,k,tex[ref[mat]],vi//48+voff+ids[I].reshape(-1,3)))
    return V,out,bs,[[tex[c] for c in struct.unpack_from('<%dh'%nr,m,so+2*nr*f)] for f in range(min(nf,2))]
def bake(path,want,n):
    """texel maps (position, normal, bone) of every texture whose name is in want: {name: (P,N,B)}"""
    V,M,bones,_=mesh(path); res={}
    for w in want:
        P=np.full((n,n,3),np.nan,'f4'); N=np.zeros((n,n,3),'f4'); B=np.full((n,n),-1,'i2')
        for b,k,t,T in M:
            if t.split('\\')[-1].split('/')[-1].lower()!=w: continue
            for tri in T:
                q=V[tri]; uv=(q['uv']-np.floor(q['uv'].min(0)+1e-4))*n-.5; lo=np.maximum(np.floor(uv.min(0)).astype(int)-1,0); hi=np.minimum(np.ceil(uv.max(0)).astype(int)+1,n-1)
                if (hi<lo).any() or (hi-lo).max()>n: continue
                X,Y=np.meshgrid(np.arange(lo[0],hi[0]+1),np.arange(lo[1],hi[1]+1)); (ax,ay),(bx,by),(cx,cy)=uv
                d=(by-cy)*(ax-cx)+(cx-bx)*(ay-cy)
                if abs(d)<1e-9: continue
                l0=((by-cy)*(X-cx)+(cx-bx)*(Y-cy))/d; l1=((cy-ay)*(X-cx)+(ax-cx)*(Y-cy))/d; l2=1-l0-l1
                e=-1.2/max(1,np.sqrt(abs(d))); i=(l0>=e)&(l1>=e)&(l2>=e)
                if not i.any(): continue
                L=np.stack([l0[i],l1[i],l2[i]],1); P[Y[i],X[i]]=L@q['p']; N[Y[i],X[i]]=L@q['nm']; B[Y[i],X[i]]=q['b'][0][np.argmax(q['w'][0])]
        res[w]=(P,N,B)
    return res,bones
if __name__=='__main__':
    for t in ('atlas','ogre','stryder'):
        for s in ('titans/%s/%s_titan'%(t,t),'titans/%s/%s_titan_hatch_panel'%(t,t),'weapons/arms/%spov'%t):
            V,M,b,sk=mesh('models/'+s); c={}
            for x in M: c[x[2]]=c.get(x[2],0)+len(x[3])
            print(s,len(V),'bodyparts',len({x[0] for x in M}),'bones',len(b)); print('  ',sorted(c.items(),key=lambda q:-q[1])[:14])
            print('   skin1',[(p,q) for p,q in zip(*sk) if p!=q][:10] if len(sk)>1 else '')
        if t=='atlas': print(b[:5])
    V,M,b,_=mesh('models/titans/atlas/atlas_titan'); print(b); print(V['p'].min(0),V['p'].max(0))
