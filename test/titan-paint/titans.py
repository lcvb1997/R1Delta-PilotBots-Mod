# Texture tables of the three Titans, their paint pictures, and a small renderer that draws them for the menu and for checking.
import sys,os,struct; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
import numpy as np, bake, paints as p, designs as d
from make import Image,O
from menu_art import read_dxt5
def load(f): return read_dxt5(f) if open(f,'rb').read(56)[52]==15 else p.load(f)
T='models/titans/'; H=os.path.dirname(os.path.abspath(__file__))+'/bakes/'
# (key, imc texture, mcor texture, size of the paint picture, model it is read from); names as in the materials, under models/titans/
TITANS={
'atlas':[('a','atlas_imc_urb/titan_atlas_imc_chassi_a_urb','atlas_mcor_urb/titan_atlas_mcor_chassi_a_urb',1),('b','atlas_imc_urb/titan_atlas_imc_chassi_b_urb','atlas_mcor_urb/titan_atlas_mcor_chassi_b_urb',1),
 ('head','atlas_imc_urb/titan_atlas_imc_head_a_urb','atlas_mcor_urb/titan_atlas_mcor_head_a_urb',.25),('rodeo','atlas_rodeo_top/titan_atlas_imc_rodeo_top','atlas_rodeo_top/mcor/titan_atlas_mcor_rodeo_top',.5),
 ('hands','atlas_viewhands/imc_imprint/titan_atlas_imc_viewhands','atlas_viewhands/mcor_imprint/titan_atlas_mcor_viewhands',.5)],
'ogre':[('a','ogre/titan_imc_ogre_chassi_a_urb','ogre/titan_mcor_ogre_chassi_a_urb',1),('b','ogre/titan_imc_ogre_chassi_b_urb','ogre/titan_mcor_ogre_chassi_b_urb',1),('armor','ogre/titan_imc_ogre_armor','ogre/titan_mcor_ogre_armor',.5),
 ('rodeo','ogre/titan_imc_ogre_rodeo_a_urb','ogre/titan_mcor_ogre_rodeo_a_urb',.5),('pod','ogre/titan_imc_ogre_rocketpod','ogre/titan_mcor_ogre_rocketpod',.25),('hands','ogre_viewhands/titan_ogre_imc_viewhands','ogre_viewhands/titan_ogre_mcor_viewhands',.5)],
'stryder':[('a','stryder/stryder_imc_chassis_a','stryder/stryder_mcor_chassis_a',1),('b','stryder/stryder_imc_chassis_b','stryder/stryder_mcor_chassis_b',1),('head','stryder/stryder_imc_headdress','stryder/stryder_mcor_headdress',.25),
 ('rodeo','stryder/stryder_rodeo_top','stryder/stryder_mcor_rodeo_top',.5),('hands','stryder_viewhands/stryder_viewhand_imc','stryder_viewhands/stryder_viewhand_mcor',.5)]}
def region(bones):
    r=[]
    for n in bones:
        n=n.lower(); arm=any(q in n for q in ('shoulder','elbow','wrist','forearm','_fin','prophand','bip01_r_hand')); leg=any(q in n for q in ('thigh','knee','ankle','ball','leg','_hip')) and 'c_hip' not in n and 'jigglehip' not in n
        r.append(1 if arm else 2 if leg else 0)
    return np.array(r+[0])
def body(t,key):
    """designs.Body of a texture, 1024 points wide"""
    f=H+'%s_%s.npz'%(t,key)
    if not os.path.exists(f):
        os.makedirs(H,exist_ok=True); name=[x for x in TITANS[t] if x[0]==key][0][1].split('/')[-1]
        m={'hands':'models/weapons/arms/%spov'%t,'pod':'models/titans/%s/%s_titan_l_rocket_pod'%(t,t)}.get(key,'models/titans/%s/%s_titan'%(t,t))
        res,bones=bake.bake(m,[name],1024); P,N,B=res[name]
        # spread the nearest known point into the gaps between the pieces
        for _ in range(12):
            for ax,s in ((0,1),(0,-1),(1,1),(1,-1)):
                hole=np.isnan(P[...,0]); Q=np.roll(P,s,ax); C=np.roll(B,s,ax); ok=hole&~np.isnan(Q[...,0]); P[ok]=Q[ok]; B[ok]=C[ok]
        rr=region(bones); R=np.where(B>=0,rr[B],1 if key=='hands' else 0); np.savez_compressed(f,P=P,R=R)
    q=np.load(f); P,R=q['P'],q['R']
    if t=='stryder':    # a chest stripe would cover its narrow hip and head whole: the designs see them as beside the stripes
        away=(R==0)&((P[...,1]<140)|(P[...,1]>213)); P=P.copy(); P[...,0]=np.where(away,P[...,0]+np.where(P[...,0]<0,-30,30),P[...,0])
    return d.Body(P,R)
_n={}
def stock(t,key):
    """(imc, mcor, armor mask, grey) of a texture"""
    if (t,key) not in _n:
        i,m=[x[1:3] for x in TITANS[t] if x[0]==key][0]; I=load(O+i+'_col.vtf'); M=load(O+m+'_col.vtf').resize(I.size)
        A,B=[np.asarray(x.convert('RGB'),float)/255 for x in (I,M)]; _n[t,key]=(A,B)+p.neutral(A,B)
    return _n[t,key]
