# Launches the game on the lobby, attaches as a debugger and prints where the access violation is (module+rva, registers, stack)
import ctypes as c,subprocess,time,os,re,sys
from ctypes import wintypes as w
k=c.WinDLL('kernel32',use_last_error=True); C=os.environ['LOCALAPPDATA']+'/R1Delta/current/'
def pids():
    o=subprocess.run(['tasklist','/FI','IMAGENAME eq Titanfall.exe','/FO','CSV','/NH'],capture_output=True,text=True,errors='replace').stdout
    return re.findall(r'"Titanfall\.exe","(\d+)"',o)
if pids(): print('already open'); sys.exit(1)
subprocess.Popen([C+'r1delta.exe','+map','mp_lobby'],cwd=C)
while not pids(): time.sleep(.3)
pid=int(pids()[0]); time.sleep(6)
k.OpenProcess.restype=w.HANDLE; k.OpenThread.restype=w.HANDLE; h=k.OpenProcess(0x1fffff,False,pid)
assert k.DebugActiveProcess(pid),c.get_last_error()
k.DebugSetProcessKillOnExit(True)
class EV(c.Structure): _fields_=[('code',w.DWORD),('pid',w.DWORD),('tid',w.DWORD),('pad',w.DWORD),('u',c.c_ubyte*164)]
ps=c.WinDLL('psapi'); 
def mods():
    a=(c.c_void_p*1024)(); n=w.DWORD(); ps.EnumProcessModulesEx(w.HANDLE(h),a,c.sizeof(a),c.byref(n),3); r=[]
    class MI(c.Structure): _fields_=[('b',c.c_void_p),('s',w.DWORD),('e',c.c_void_p)]
    for m in a[:n.value//8]:
        b=c.create_unicode_buffer(300); ps.GetModuleBaseNameW(w.HANDLE(h),c.c_void_p(m),b,300); i=MI(); ps.GetModuleInformation(w.HANDLE(h),c.c_void_p(m),c.byref(i),c.sizeof(i)); r.append((m,i.s,b.value))
    return r
def rd(a,n):
    b=c.create_string_buffer(n); g=c.c_size_t(); k.ReadProcessMemory(w.HANDLE(h),c.c_void_p(a),b,c.c_size_t(n),c.byref(g)); return b.raw[:g.value]
def nm(a,M):
    for m,s,n in M:
        if m<=a<m+s: return '%s+0x%x'%(n,a-m)
e=EV(); t=time.time(); found=False
while time.time()-t<45:
    if not k.WaitForDebugEvent(c.byref(e),500): continue
    st=0x10002
    if e.code==1:
        u=bytes(e.u); ex=int.from_bytes(u[0:4],'little'); ad=int.from_bytes(u[16:24],'little'); first=int.from_bytes(u[152:156],'little'); info=[int.from_bytes(u[32+8*i:40+8*i],'little') for i in range(2)]
        if ex==0x80000003: st=0x10002
        else: st=0x80010001
        if ex in (0xC0000005,0xC0000409,0xC0000374):
            M=mods(); print('exc',hex(ex),'first' if first else 'SECOND',nm(ad,M),'access',info[0],hex(info[1]))
            if ex!=0xC0000005 or not found or not first:
                th=k.OpenThread(0x1fffff,False,e.tid); raw=c.create_string_buffer(1232+16); base=(c.addressof(raw)+15)&~15; c.c_uint32.from_address(base+0x30).value=0x10000f
                k.GetThreadContext(w.HANDLE(th),c.c_void_p(base)); R=[c.c_uint64.from_address(base+0x78+8*i).value for i in range(17)]
                print(' '.join('%s=%x'%z for z in zip('rax rcx rdx rbx rsp rbp rsi rdi r8 r9 r10 r11 r12 r13 r14 r15 rip'.split(),R)))
                s=rd(R[4],0x1800); o=0
                for i in range(0,len(s)-7,8):
                    v=int.from_bytes(s[i:i+8],'little'); q=nm(v,M)
                    if q and o<22: print('  +%x %s'%(i,q)); o+=1
                found=True
            if not first: break
    elif e.code==5: print('process exit'); break
    k.ContinueDebugEvent(e.pid,e.tid,st)
subprocess.run(['taskkill','/PID',str(pid),'/F'],capture_output=True)
