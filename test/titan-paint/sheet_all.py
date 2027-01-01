import sys; sys.path.insert(0,'paint'); from render import *
from concurrent.futures import ThreadPoolExecutor
from PIL import ImageDraw
k=sys.argv[1]; c=9; n=len(d.PAINTS); a,b=230,270; S=Image.new('RGBA',(a*c,(b+14)*((n+c-1)//c)),(62,68,74,255)); g=ImageDraw.Draw(S); draw(k)
for i,(x,im) in enumerate(zip(d.PAINTS,ThreadPoolExecutor(4).map(lambda x:draw(k,x),d.PAINTS))):
    S.alpha_composite(im.resize((a,b),Image.LANCZOS),(i%c*a,i//c*(b+14))); S.alpha_composite(Image.fromarray((d.chip(x,40)*255).astype('uint8')).convert('RGBA'),(i%c*a+4,i//c*(b+14)+4)); g.text((i%c*a+60,i//c*(b+14)+b),x[1],fill='white')
S.convert('RGB').save('paint/all_%s.png'%k)
