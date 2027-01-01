# Builds the PilotBots.TitanPaint addon. Run get.py first (it unpacks the stock files into paint/orig).
# "quick" keeps the textures and pictures of the last build and only redoes scripts, menus and button chips.
#
# Not done with skins of our own in the model, which looks simpler: studiorender.dll crashes on a model with more than
# 160 textures (the Atlas has 147) and draws skin & 255, and the stock skins already go to 228.
import sys,os,shutil; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
import designs,menu_files
ROOT='paint/addon2/PilotBots.TitanPaint/'
def w(p,b): os.makedirs(os.path.dirname(ROOT+p),exist_ok=True); open(ROOT+p,'wb').write(b)
def main():
    import frames,menu_art
    quick='quick' in sys.argv
    if not quick:
        shutil.rmtree(ROOT,ignore_errors=True)
        # textures and pictures at the same time; each starts processes of its own
        from concurrent.futures import ThreadPoolExecutor
        with ThreadPoolExecutor(2) as e: [f.result() for f in [e.submit(frames.write,ROOT),e.submit(menu_art.main,ROOT,True)]]
    else: menu_art.main(ROOT,False)
    P=designs.PAINTS; assert len({p[0] for p in P})==len(P); C,R=menu_files.COLS,menu_files.ROWS; n=len(P)+1
    here=os.path.dirname(os.path.abspath(__file__))+'/'; q=lambda i:', '.join('"%s"'%p[i] for p in P); A='scripts/vscripts/autorun/'
    for f in ('sv_titanpaint','ui_titanpaint'): w(A+f+'.nut',open(here+f+'.src').read().replace('@NAMES@',q(0)).replace('@TITLES@',q(1)).replace('@ORDER@',', '.join(map(str,designs.ORDER))).replace('@ROWS@',str(n//C-R)).replace('@COLUMNS@',str(C)).encode())
    w(A+'cl_titanpaint.nut',open(here+'cl_titanpaint.nut','rb').read()); w('addoninfo.txt',open(here+'addoninfo.txt','rb').read())
    w('resource/ui/menus/edittitanloadout.menu',menu_files.loadout().encode('latin1')); w('resource/ui/menus/titanpaintselect.menu',menu_files.picker(n).encode('latin1'))
if __name__=='__main__': main()
