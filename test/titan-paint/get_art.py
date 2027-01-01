import sys,os,struct; sys.path.insert(0,'paint')
import rvpk,menu_art
from PIL import Image
ix=rvpk.index(rvpk.V+'englishclient_mp_common.bsp.pak000_dir.vpk'); os.makedirs('paint/offart',exist_ok=True)
S=Image.new('RGBA',(3*900,1500),(62,68,74,255))
for a,k in enumerate(('atlas','ogre','stryder')):
    for b,t in enumerate(('imc','mcor')):
        n='titan_chassis_%s_%s'%(k,t); d=rvpk.read(ix['materials/ui/menu/loadouts/%s.vtf'%n]); open('paint/offart/%s.vtf'%n,'wb').write(d)
        print(n,struct.unpack_from('<HH',d,16),struct.unpack_from('<I',d,52)[0],'mips',d[56],len(d))
        im=menu_art.read_dxt5('paint/offart/%s.vtf'%n); im.save('paint/offart/%s.png'%n); print(im.getbbox(),im.getchannel('A').getextrema())
        im.thumbnail((450,760)); S.alpha_composite(im,(a*900+b*450,0))
    mine=menu_art.read_dxt5('paint/addon2/PilotBots.TitanPaint/'+menu_art.D+k+'_none.vtf'); S.alpha_composite(mine.resize((630,740)),(a*900,760))
S.convert('RGB').save('paint/cmp.png')
