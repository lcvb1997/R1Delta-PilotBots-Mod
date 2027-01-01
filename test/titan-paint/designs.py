# The paints. Each one says what color a point of the Titan's body gets, by where it sits on the model in its rest pose
# (arms straight out: x sideways, y up, z forward, units as in the game). All three Titans share the same skeleton.
import numpy as np
def h(c): return np.array([int(c[i:i+2],16) for i in (0,2,4)])/255.
WHITE,BLACK,RED,GOLD,GREY=h('dcdee3'),h('17171a'),h('9c1512'),h('d2932a'),h('6d7278')
class Body:
    def __init__(s,P,bone):
        s.X=np.nan_to_num(P[...,0]); s.x,s.y,s.z=np.abs(s.X),np.nan_to_num(P[...,1]),np.nan_to_num(P[...,2])
        s.arm,s.leg=bone==1,bone==2; s.torso=~(s.arm|s.leg)
        s.fore=s.arm&(s.x>91); s.upper=s.arm&~s.fore; s.hand=s.arm&(s.x>132)
        s.shin=s.leg&(s.y<60); s.thigh=s.leg&~s.shin; s.foot=s.leg&(s.y<20)
        s.twin=s.torso&(s.x>5)&(s.x<13); s.mid=s.torso&(s.x<9)
    def band(s,where,lo,hi): v=s.x if where is s.arm or where is s.fore or where is s.upper else s.y; return where&(v>lo)&(v<hi)
    def diag(s,where,w): return where&(np.floor(((s.x if where is s.arm or where is s.fore else s.y)+s.z*.9+np.where(where is s.torso,s.x,0))/w)%2==0)
    def blobs(s,f,k):
        p=[s.X*f,s.y*f,s.z*f]; r=np.random.RandomState(k); v=0
        for i in range(9):
            a=r.normal(size=3); a*=(1+.35*i)/np.linalg.norm(a); v=v+np.sin(a[0]*p[0]+a[1]*p[1]+a[2]*p[2]+r.uniform(0,6.3)+1.3*np.sin(p[i%3]*.7+i))/(1+.18*i)
        return v/2.2
def solid(c): return lambda b:[(b.x>=0,h(c))]
def camo(a,c,d,k): return lambda b:[(b.x>=0,h(a)),(b.blobs(.10,k)>.45,h(c)),(b.blobs(.12,k+7)>.75,h(d))]
# key, name in the menu, layers: each (where, color) covers the ones before it
PAINTS=[
('blue','Blue',solid('1c4099')),('red','Red',solid('8f1210')),('green','Green',solid('215c26')),('purple','Purple',solid('57218a')),
('black','Black',solid('131316')),('gold','Gold',solid('bd821c')),('white','White',solid('dcdee3')),('orange','Orange',solid('b8500f')),
('sand','Sand',solid('a58a5a')),('teal','Teal',solid('12707a')),('pink','Pink',solid('c4427f')),('gunmetal','Gunmetal',solid('474c53')),
('navy','Navy',solid('141f45')),('lime','Lime',solid('7fa51c')),
# two tones, by part of the body
('outlaw','Outlaw',lambda b:[(b.x>=0,h('6e1013')),(b.arm,h('cf8a1e')),(b.foot,h('cf8a1e'))]),
('sunrise','Sunrise',lambda b:[(b.x>=0,h('5f656c')),(b.fore|b.shin,h('d27a18')),(b.band(b.upper,56,64),h('d27a18'))]),
('haze','Violet Haze',lambda b:[(b.x>=0,WHITE),(b.torso,h('4c1d68')),(b.shin,h('4c1d68')),(b.mid,h('2a1038'))]),
('tide','Ocean Tide',lambda b:[(b.x>=0,h('d6d8d6')),(b.torso|b.fore,h('136a80')),(b.twin,h('d2691c')),(b.band(b.fore,96,102),h('d2691c'))]),
('ember','Ember',lambda b:[(b.x>=0,h('3a3c40')),(b.torso|b.foot|b.hand,h('ab4214'))]),
# stripes
('blackline','Black Line',lambda b:[(b.x>=0,h('26282c')),(b.twin,RED),(b.band(b.arm,98,104)|b.band(b.arm,108,111),RED),(b.band(b.leg,36,41)|b.band(b.leg,96,101),RED)]),
('blackgold','Black Gold',lambda b:[(b.x>=0,h('17171a')),(b.twin,h('c98f22')),(b.band(b.arm,98,104)|b.band(b.arm,108,111),h('c98f22')),(b.band(b.leg,36,41)|b.band(b.leg,96,101),h('c98f22'))]),
('bloodline','Red Banner',lambda b:[(b.x>=0,h('8f1210')),(b.twin,WHITE),(b.band(b.arm,72,82)|b.band(b.arm,104,112),WHITE),(b.band(b.leg,30,38)|b.band(b.leg,84,92),WHITE)]),
('crusader','White Knight',lambda b:[(b.x>=0,WHITE),(b.mid,RED),(b.band(b.arm,96,110),RED),(b.band(b.leg,30,42),RED)]),
('nighttech','Night Shift',lambda b:[(b.x>=0,h('1b1d20')),(b.torso&(b.x>17)&(b.x<25),h('2f8f2c')),(b.band(b.arm,56,66)|b.band(b.arm,112,122),h('2f8f2c')),(b.band(b.leg,70,80),h('2f8f2c'))]),
('gridiron','Linebacker',lambda b:[(b.x>=0,h('6d7278')),(b.mid,h('d9a512')),(b.band(b.arm,60,66)|b.band(b.arm,70,76)|b.band(b.arm,104,110),h('d9a512')),(b.band(b.leg,34,40)|b.band(b.leg,44,50),h('d9a512'))]),
('racer','Racer',lambda b:[(b.x>=0,h('1c4099')),(b.twin,WHITE),(b.band(b.arm,100,106),WHITE),(b.band(b.arm,110,113),WHITE),(b.band(b.leg,38,44),WHITE)]),
('hazard','Hazard',lambda b:[(b.x>=0,h('d9a512')),(b.diag(b.fore,9),BLACK),(b.diag(b.shin,9),BLACK),(b.torso&(b.y<150)&b.diag(b.torso,9),BLACK)]),
('reddeath','Red Hazard',lambda b:[(b.x>=0,h('1d1d20')),(b.diag(b.fore,9),RED),(b.diag(b.shin,9),RED),(b.mid,RED)]),
('crashtest','Test Track',lambda b:[(b.x>=0,WHITE),(b.leg|b.fore,h('cc5414')),(b.diag(b.shin,8),BLACK),(b.twin,BLACK)]),
('tiger','Tiger',lambda b:[(b.x>=0,h('c26412')),(np.abs(b.blobs(.075,3)+.5*np.sin(b.y*.33+b.x*.12))<.17,BLACK)]),
('redtiger','Red Tiger',lambda b:[(b.x>=0,h('8f1210')),(np.abs(b.blobs(.075,5)+.5*np.sin(b.y*.33+b.x*.12))<.17,BLACK)]),
('desert','Desert Camo',camo('a58a5a','6b4f30','cdbb91',1)),('forest','Forest Camo',camo('3f5a2c','1f2c1a','6d6238',2)),
('arctic','Arctic Camo',camo('d4d8dc','8b98a5','4a5560',4)),('urban','Urban Camo',camo('6d7278','2b2e33','a3a8ad',6)),
# Shades, after Titanfall 2 (its warpaints, elite warpaints and the plain "Stoic" camos) and real vehicle paints (RAL: oxide red 3009, moss green
# 6005, khaki grey 7008, ochre 8001, mahogany 8016, pigeon blue 5014...). New paints go at the end: the number of a paint is
# what titanpaint.txt and the network markers carry. ORDER is how the menu shows them.
('crimson','Crimson',solid('c1121c')),('scarlet','Scarlet',solid('e03c18')),('brick','Brick Red',solid('703731')),('wine','Wine',solid('541521')),
('rust','Rust',solid('86391a')),('copper','Copper',solid('a5633c')),('amber','Amber',solid('f0a000')),('yellow','Yellow',solid('e6cd22')),
('bronze','Bronze',solid('5e4420')),('cream','Cream',solid('d6caae')),('olive','Olive',solid('55592a')),('emerald','Emerald',solid('0e8c4c')),
('pine','Pine',solid('0f4336')),('mint','Mint',solid('8accaa')),('turquoise','Turquoise',solid('1cb0aa')),('sky','Sky Blue',solid('5ba4dc')),
('steel','Steel Blue',solid('41678d')),('cobalt','Cobalt',solid('0c46d8')),('ice','Ice',solid('abcde2')),('violet','Violet',solid('7b42d6')),
('plum','Plum',solid('4a203b')),('lavender','Lavender',solid('a594d4')),('magenta','Magenta',solid('a3156e')),('silver','Silver',solid('8f999f')),
('rose','Rose',solid('d92650')),('coral','Coral',solid('b85a4c')),('blaze','Blaze',solid('f06a10')),('ochre','Ochre',solid('9c6b30')),
('chestnut','Chestnut',solid('4c2f26')),('khaki','Khaki',solid('746643')),('fern','Fern',solid('55b04a')),('sage','Sage',solid('7b9670')),
('petrol','Petrol',solid('173f58')),('sea','Sea Blue',solid('6580e0')),('overcast','Overcast',solid('6c7c98')),('hotpink','Hot Pink',solid('ee45b4')),
]
_solid='red crimson scarlet coral brick wine orange blaze rust copper amber gold yellow lime fern green emerald mint sage olive pine teal turquoise ice sky steel overcast petrol blue cobalt sea navy purple violet lavender plum magenta rose pink hotpink cream sand khaki ochre bronze chestnut white silver gunmetal black'.split()
_keys=[p[0] for p in PAINTS]
ORDER=[_keys.index(k) for k in _solid]+[i for i,k in enumerate(_keys) if k not in _solid]
assert sorted(ORDER)==list(range(len(PAINTS)))
def colors(paint,b):
    out=np.zeros(b.x.shape+(3,))
    for w,c in paint[2](b): out[w]=c
    return out
def chip(paint,n=128):
    """what the button shows: a flat piece of armor with the paint's main colors"""
    y,x=np.mgrid[0:n,0:n]/n; P=np.stack([(x-.5)*50,150+(.5-y)*50,np.zeros((n,n))],2)
    t=colors(paint,Body(P,np.zeros((n,n))))
    k=paint[0]
    if k in ('outlaw','sunrise','tide','ember','haze','hazard','crashtest','bloodline','crusader','nighttech','gridiron','racer','blackline','blackgold','reddeath'):
        L=[c for _,c in paint[2](Body(P,np.zeros((n,n))))]; seen=[]
        for c in L:
            if not any(np.allclose(c,q) for q in seen): seen.append(c)
        d=x+y; t[:]=seen[0]
        if k in ('hazard','reddeath','crashtest'): t[(np.floor(d*5)%2==0)]=seen[-1]
        elif len(seen)==2 and k in ('outlaw','sunrise','ember'): t[d>1]=seen[1]
        else:
            t[(np.abs(d-1)<.17)]=seen[1]
            if len(seen)>2: t[(np.abs(d-1.32)<.07)]=seen[2]
            elif k in ('bloodline','racer','blackline','blackgold'): t[np.abs(d-1)<.05]=seen[0]
    return t
