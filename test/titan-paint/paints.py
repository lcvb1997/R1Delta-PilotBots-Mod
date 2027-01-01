# The neutral picture: the stock texture with its armor paint turned into plain light grey, which a paint then multiplies.
import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from make import load,ss,lum,blur,np,Image,O
GREY=.72
lin=lambda c:np.where(np.asarray(c)<=.04045,np.asarray(c)/12.92,((np.asarray(c)+.055)/1.055)**2.4)
srgb=lambda c:np.where(np.asarray(c)<=.0031308,np.asarray(c)*12.92,1.055*np.maximum(np.asarray(c),1e-9)**(1/2.4)-.055)
def neutral(imc,mcor):
    """stock IMC and MCOR pictures (0..1) -> armor mask, and the grey of the armor"""
    X,Y=imc,mcor; k=X.shape[0]/2048; L=lum(X); ch=lambda a:a/(a.sum(2,keepdims=True)+.15)
    paint=np.maximum(ss(.30,.46,blur(L,6*k+1)),ss(.05,.12,blur(np.abs(ch(X)-ch(Y)).sum(2)*4,3*k+1)/4)*ss(.16,.28,blur(L,6*k+1)))
    sat=(X.max(2)-X.min(2))/(X.max(2)+.05); warm=ss(.05,.16,X[...,0]-X[...,2])*ss(.18,.4,sat)
    m=paint*ss(.10,.24,L)*(1-.85*warm); s=np.clip(L/.62,0,1.6)
    return m,np.clip(GREY*np.minimum(s,1)**1.15+np.clip(s-1,0,1)*.4,0,1)
