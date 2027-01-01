# Unpacks the stock files the build reads from the game's VPK into paint/orig: textures, materials, models and menus.
import sys,re; sys.path.insert(0,'paint')
from rvpk import *
i=index(V+'englishclient_mp_common.bsp.pak000_dir.vpk'); T='materials/models/titans/'
want=[k for k in i if re.match(T+r'(atlas_imc_urb|atlas_mcor_urb|atlas_rodeo_top|(atlas|ogre|stryder)_viewhands|ogre|stryder)/',k) and k.endswith(('_col.vtf','.vmt'))]
want+=[k for k in i if re.match(r'models/titans/(atlas|ogre|stryder)/(atlas|ogre|stryder)_titan[^/]*\.',k) or re.match(r'models/weapons/arms/(atlas|ogre|stryder)pov\.',k)]
want+=['resource/ui/menus/edittitanloadout.menu','resource/ui/menus/decalselect.menu']
for k in want:
    if i[k][0][0]!=4919: print('SKIP',k); continue
    p='paint/orig/'+k; os.makedirs(os.path.dirname(p),exist_ok=True); open(p,'wb').write(read(i[k]))
print(len(want),'files')
