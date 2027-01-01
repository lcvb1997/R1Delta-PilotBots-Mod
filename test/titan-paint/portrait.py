# The portraits of the paint menu: the game's own picture of each Titan (the one of the loadout menu) with its armor painted.
# The designs are made for the 3D model, so the limbs of each picture are marked here with the place on the model they show.
import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
import numpy as np, designs as d
from PIL import Image,ImageDraw,ImageFilter
ART=os.path.dirname(os.path.abspath(__file__))+'/offart/titan_chassis_%s_imc.vtf'
SIZE=(920,1080)   # that of the game's own, which the loadout menus show about 1:1
# limb: (1 arm, 2 leg), outline, points down its middle with how far along the limb they are (arm: x, leg: y of the model).
# front: rows of the torso, each (y, x of the left and of the right outer edge of the double stripe, 13 units from the
# middle), only: where the Stryder has it (its hip and head have none, see titans.body), px: points of the picture per unit of the model
TITANS={
'atlas':dict(px=4.4,bare=[[(318,215),(365,205),(375,110),(430,115),(440,275),(415,290),(425,330),(345,372),(315,300)],[(592,215),(660,225),(650,262),(632,300),(625,350),(590,330)]],front=[(30,455,545),(135,462,572),(240,474,580),(330,460,555),(370,450,550),(470,450,556)],limbs=[
 (1,[(100,140),(275,140),(298,200),(298,330),(255,420),(270,560),(255,680),(100,680)],[(245,170,48),(200,360,94),(180,500,132),(190,640,160)]),
 (2,[(275,400),(330,440),(420,440),(480,500),(480,600),(440,640),(460,1080),(200,1080),(200,880),(260,740),(280,600)],[(360,440,121),(345,700,64),(330,910,22),(330,1060,0)]),
 (2,[(600,440),(650,500),(690,560),(690,720),(700,870),(800,900),(800,1040),(490,1040),(490,720),(500,540),(560,480)],[(600,450,121),(600,720,64),(625,880,25),(620,1020,0)]),
 (1,[(625,200),(700,200),(700,400),(770,520),(770,690),(690,680),(655,600),(680,540),(640,500),(610,450),(600,390),(625,300)],[(640,210,48),(660,400,94),(695,520,132),(715,640,160)])]),
'ogre':dict(px=4.5,bare=[[(296,300),(370,300),(372,272),(470,272),(478,395),(470,418),(360,420),(350,405),(296,395)],[(476,262),(570,250),(600,300),(596,395),(520,425),(480,395)]],front=[(30,382,458),(50,378,453),(125,369,436),(200,372,431),(270,374,436),(330,370,425),(440,346,392),(460,343,388),(500,335,383),(560,326,376),(600,318,365),(650,312,360)],limbs=[
 (1,[(170,140),(320,160),(325,290),(310,400),(300,480),(250,520),(230,680),(100,680),(100,480),(180,400)],[(260,180,48),(250,380,94),(170,510,132),(165,640,160)]),
 (2,[(300,440),(330,480),(300,600),(330,660),(420,640),(480,680),(480,975),(150,975),(150,640),(215,540),(250,500)],[(290,480,121),(330,690,64),(360,880,22),(350,960,0)]),
 (2,[(470,440),(570,380),(680,520),(700,700),(780,960),(850,1080),(520,1080),(560,900),(540,740),(450,640),(450,560)],[(540,430,121),(585,610,70),(600,760,55),(670,900,22),(660,1060,0)]),
 (1,[(620,50),(800,50),(890,440),(890,620),(680,560),(690,420),(680,330),(630,270),(575,220),(575,160)],[(680,160,48),(740,310,94),(810,470,132),(820,570,160)])]),
'stryder':dict(px=4.3,only=(150,368),bare=[],front=[(150,495,582),(165,497,590),(205,506,596),(245,510,594),(275,509,580),(300,494,572),(345,482,568),(380,470,560)],limbs=[
 (1,[(230,130),(350,120),(380,200),(350,270),(300,330),(280,480),(330,720),(150,720),(150,360),(200,300),(190,210)],[(310,180,48),(220,390,94),(235,520,132),(245,670,160)]),
 (2,[(370,430),(425,440),(418,520),(405,600),(405,700),(430,1080),(260,1080),(260,820),(300,700),(340,560),(340,450)],[(390,450,121),(350,740,64),(325,900,22),(340,1030,0)]),
 (2,[(590,450),(650,460),(680,560),(720,720),(690,850),(800,900),(800,1020),(520,1020),(520,860),(510,740),(520,690),(590,640),(580,560)],[(620,460,121),(630,670,70),(570,740,62),(620,870,25),(690,970,0)]),
 (1,[(595,230),(660,230),(690,460),(730,640),(690,640),(660,500),(610,420),(600,300)],[(625,240,48),(650,420,94),(690,520,132),(700,610,160)])]),
}
lin=lambda c:np.where(c<=.04045,c/12.92,((c+.055)/1.055)**2.4)
srgb=lambda c:np.where(c<=.0031308,c*12.92,1.055*np.maximum(c,1e-9)**(1/2.4)-.055)
def ss(a,b,x): t=np.clip((x-a)/(b-a),0,1); return t*t*(3-2*t)
def blur(a,r): return np.asarray(Image.fromarray((np.clip(a,0,1)*255+.5).astype('uint8')).filter(ImageFilter.GaussianBlur(r)),float)/255
def along(pts,x,y):
    """value along a marked line, and the distance beside it"""
    best=np.full(x.shape,1e9); v=np.zeros(x.shape); s=np.zeros(x.shape)
    for i,((ax,ay,av),(bx,by,bv)) in enumerate(zip(pts,pts[1:])):
        dx,dy=bx-ax,by-ay; n=dx*dx+dy*dy; t=((x-ax)*dx+(y-ay)*dy)/n
        c=np.clip(t,-9 if i==0 else 0,9 if i==len(pts)-2 else 1); e=np.hypot(x-ax-c*dx,y-ay-c*dy); w=e<best
        best[w]=e[w]; v[w]=(av+c*(bv-av))[w]; s[w]=(((x-ax)*dy-(y-ay)*dx)/n**.5)[w]
    return v,s
_c={}
def art(k):
    if k in _c: return _c[k]
    import menu_art
    q=TITANS[k]; a=np.asarray(menu_art.read_dxt5(ART%k),float)/255; C,A=a[...,:3],a[...,3]; h,w=A.shape; y,x=np.mgrid[0:h,0:w].astype(float)
    fy=[p[0] for p in q['front']]; lo,hi=[np.interp(y,fy,[p[i] for p in q['front']]) for i in (1,2)]; X=(x-(lo+hi)/2)/(hi-lo)*26
    if 'only' in q: X=np.where((y<q['only'][0])|(y>q['only'][1]),X+np.where(X<0,-30,30),X)
    P=np.stack([X,(h*.965-y)/q['px'],np.sqrt(np.clip(900-X*X,0,None))],2); part=np.zeros((h,w),int)
    for kind,poly,line in q['limbs']:
        m=Image.new('1',(w,h)); ImageDraw.Draw(m).polygon(poly,fill=1); m=np.asarray(m); v,s=along(line,x,y); s=s/q['px']; part[m]=kind
        P[m]=(np.stack([v,np.full(v.shape,180.)+s,s],2) if kind==1 else np.stack([23+s,v,s],2))[m]
    L=C@[.2126,.7152,.0722]; mx,mn=C.max(2),C.min(2); sat=(mx-mn)/(mx+.05)
    lamp=ss(.42,.62,blur(sat,1))*ss(.45,.65,C[...,2]); lamp=np.clip(blur(lamp,3)*1.6,0,1)
    cloth=ss(.02,.09,blur(C[...,1]-C[...,2],2.5))*ss(.12,.28,blur(sat,2.5))      # pouches: olive
    bare=Image.new('L',(w,h)); [ImageDraw.Draw(bare).polygon(z,fill=255) for z in q['bare']]; bare=blur(np.asarray(bare)/255,2)
    near=blur(L,7); m=ss(.13,.34,blur(L,1.5)*.45+L*.25+near*.3)*(1-lamp)*(1-cloth)*(1-bare)   # dark machinery stays bare
    _c[k]=(C,A,L,m,d.Body(P,part)); return _c[k]
def draw(k,paint=None,size=SIZE):
    C,A,L,m,b=art(k); o=C
    if paint is not None:
        c=lin(d.colors(paint,b)); g=lin(L)/lin(np.array(.60)); tint=C/(L[...,None]+.03); tint=.55+.45*tint/np.maximum(tint.mean(2,keepdims=True),1e-3)
        lit=np.minimum(g,1.15)[...,None]; shine=(np.clip(g-.55,0,None)**1.5*.10)[...,None]   # keeps the edges alight on dark paints
        v=srgb(np.clip((c*1.02+.006)*lit*tint+shine*(.35+.65*c/np.maximum(c.max(2,keepdims=True),.02))*.9,0,1)); o=C*(1-m[...,None])+v*m[...,None]
    f=lambda z:np.asarray(Image.fromarray(z.astype('f4')).resize(size,Image.LANCZOS)); al=np.clip(f(A),0,1)
    rgb=np.stack([f(o[...,i]*A) for i in range(3)],2)/np.maximum(al,1/255)[...,None]
    return Image.fromarray((np.clip(np.dstack([rgb,al]),0,1)*255+.5).astype('uint8'),'RGBA')
def sheet(a):
    k,names,f=a; D={p[0]:p for p in d.PAINTS}; S=Image.new('RGBA',(SIZE[0]*len(names),SIZE[1]),(40,46,52,255))
    for i,n in enumerate(names): S.alpha_composite(draw(k,D.get(n)),(i*SIZE[0],0))
    return S
if __name__=='__main__':
    from concurrent.futures import ProcessPoolExecutor
    N=sys.argv[1].split(',')
    with ProcessPoolExecutor(3) as e: R=list(e.map(sheet,[(k,N,0) for k in TITANS]))
    O=Image.new('RGB',(R[0].width,SIZE[1]*3)); [O.paste(r.convert('RGB'),(0,i*SIZE[1])) for i,r in enumerate(R)]; O.thumbnail((2600,2000)); O.save(sys.argv[2])
