# opens the lobby with the temporary test script, photographs the game window at each PAINTTEST line, closes it
import subprocess,time,os,re,ctypes,sys
from ctypes import wintypes as w
from PIL import ImageGrab
U=ctypes.windll.user32; U.SetProcessDPIAware(); C=os.environ['LOCALAPPDATA']+'/R1Delta/current/'; SDK=C+'r1delta/logs/gamesdk.log'
def pids(): return re.findall(r'"Titanfall\.exe","(\d+)"',subprocess.run(['tasklist','/FI','IMAGENAME eq Titanfall.exe','/FO','CSV','/NH'],capture_output=True,text=True,errors='replace').stdout)
def win():
    r=[]; P=ctypes.WINFUNCTYPE(ctypes.c_bool,w.HWND,w.LPARAM)
    def f(h,_):
        q=w.DWORD(); U.GetWindowThreadProcessId(h,ctypes.byref(q))
        if str(q.value) in mine and U.IsWindowVisible(h): r.append(h)
        return True
    U.EnumWindows(P(f),0); return r[0] if r else 0
ATT=len(sys.argv)>2 and sys.argv[2]
if pids() and not(ATT and pids()==[ATT]): sys.exit('open')
t=time.time()-(9 if ATT else 0)
if not ATT: subprocess.Popen([C+'r1delta.exe','+map',sys.argv[1] if len(sys.argv)>1 else 'mp_lobby'],cwd=C)
mine=[]; done=0
while time.time()-t<200:
    time.sleep(.5); p=pids(); mine=p or mine
    if mine and not p: print('CLOSED BY ITSELF %.0f s'%(time.time()-t)); break
    if time.time()-t<8 or (os.path.getmtime(SDK)<t and not ATT): continue
    L=[l for l in open(SDK,errors='replace').read().splitlines() if 'PAINTTEST' in l]
    if len(L)>done:
        print('%.0f s'%(time.time()-t),L[done]); done+=1; time.sleep(1.5)
        h=win(); U.keybd_event(0x12,0,0,0); U.SetForegroundWindow(h); U.keybd_event(0x12,0,2,0); time.sleep(.3); r=w.RECT(); U.GetWindowRect(h,ctypes.byref(r))
        if U.GetForegroundWindow()==h: im=ImageGrab.grab((r.left,r.top,r.right,r.bottom)); im.thumbnail((1280,1280)); im.save('paint/shot%d.png'%done)
        else: print('window not in front')
        if 'PAINTTEST drag' in L[done-1] and os.environ.get('DRAG'):
            x0,y0,x1,y1=[float(q) for q in os.environ['DRAG'].split(',')]; W,H=r.right-r.left,r.bottom-r.top; sw,sh=U.GetSystemMetrics(0),U.GetSystemMetrics(1)
            at=lambda x,y:U.mouse_event(0x8001,int((r.left+x*W)*65535/(sw-1)),int((r.top+y*H)*65535/(sh-1)),0,0)
            at(x0,y0); time.sleep(.5); U.mouse_event(2,0,0,0,0); time.sleep(.3)
            for i in range(21): at(x0+(x1-x0)*i/20,y0+(y1-y0)*i/20); time.sleep(.06)
            time.sleep(.3); U.mouse_event(4,0,0,0,0)
        if 'end' in L[done-1]: break
print(*[l[:220] for l in open(SDK,errors='replace').read().splitlines() if re.search('paint(?!.*R1Delta tree)|SCRIPT ERROR|restrict',l,re.I)],sep='\n')
for q in mine: subprocess.run(['taskkill','/PID',q,'/F'],capture_output=True)
