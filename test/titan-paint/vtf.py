import struct,io
from PIL import Image
def load(p):
    d=open(p,'rb').read(); hs,w,h=struct.unpack_from('<IHH',d,12); assert struct.unpack_from('<I',d,52)[0]==13
    n=w*h//2; px=d[-n:]
    dds=b'DDS '+struct.pack('<7I44x',124,0x81007,h,w,n,0,1)+struct.pack('<2I4s5I',32,4,b'DXT1',0,0,0,0,0)+struct.pack('<5I',0x1000,0,0,0,0)
    return Image.open(io.BytesIO(dds+px)).convert('RGB')
