"""Shared LZSS format with 16-bit distances, used by the native REU loaders."""
def compress(source: bytes, window: int = 8192, min_match: int = 3, lazy: bool = False) -> bytes:
    out=bytearray(); literals=bytearray(); pos=0
    def flush():
        while literals:
            count=min(128,len(literals)); out.append(count-1)
            out.extend(literals[:count]); del literals[:count]
    def match(at):
        best_len=0; best_distance=0; floor=max(0,at-window)
        candidate=source.rfind(source[at:at+3],floor,at+2) if at+3<=len(source) else -1
        while candidate>=floor and candidate>=0:
            distance=at-candidate; length=0
            while length<130 and at+length<len(source) and source[at+length]==source[at+length-distance]: length+=1
            if length>best_len:
                best_len,best_distance=length,distance
                if best_len==130: break
            candidate=source.rfind(source[at:at+3],floor,candidate+2)
        return best_len,best_distance
    while pos<len(source):
        best_len,best_distance=match(pos)
        if lazy and min_match<=best_len<32 and match(pos+1)[0]>best_len+1:
            best_len=0
        if best_len>=min_match:
            flush(); out.extend((128+best_len-3,best_distance&255,(best_distance>>8)&255)); pos+=best_len
        else:
            literals.append(source[pos]); pos+=1
            if len(literals)==128: flush()
    flush(); return bytes(out)

def decompress(data: bytes, window: int = 8192) -> bytes:
    out=bytearray(); pos=0
    while pos<len(data):
        token=data[pos]; pos+=1
        if token<128:
            count=token+1; out.extend(data[pos:pos+count]); pos+=count
        else:
            distance=data[pos]+(data[pos+1]<<8); pos+=2
            if not 1<=distance<=min(len(out),window): raise ValueError('invalid LZ distance')
            for _ in range((token&127)+3): out.append(out[-distance])
    return bytes(out)
