import struct,os
V='D:/games/titanfall/vpk/'
def index(d):
    b=open(d,'rb').read(); magic,ma,mi,ts,ds=struct.unpack_from('<IHHII',b,0); assert magic==0x55aa1234,hex(magic)
    p=16; out={}
    def s():
        nonlocal p
        e=b.index(b'\0',p); r=b[p:e].decode('latin1'); p=e+1; return r
    while True:
        ext=s()
        if not ext: break
        while True:
            path=s()
            if not path: break
            while True:
                n=s()
                if not n: break
                crc,pre=struct.unpack_from('<IH',b,p); p+=6; ch=[]
                while True:
                    a,=struct.unpack_from('<H',b,p); p+=2
                    if a==0xffff: break
                    lf,tf,o,c,u=struct.unpack_from('<IHQQQ',b,p); p+=30; ch.append((a,o,c,u))
                p+=pre
                out[(path.strip()+'/'+n+'.'+ext).lower()]=ch
    return out
import sys; sys.path.insert(0,os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','pylib'))
import zstandard
def read(chunks,arch=V+'client_mp_delta_common.bsp.pak000_000.vpk'):
    out=b''
    with open(arch,'rb') as f:
        for a,o,c,u in chunks:
            assert a in (4919,0)
            f.seek(o); d=f.read(c)
            if c!=u:
                assert d[8:12]==bytes.fromhex('28b52ffd'),d[:16]
                d=zstandard.ZstdDecompressor().decompress(d[8:],max_output_size=u); assert len(d)==u
            out+=d
    return out
