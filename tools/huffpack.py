"""Deterministic prefix tree plus Huffman bitstream; native trees use C000."""
from collections import Counter
import heapq,itertools

def compress(data):
    if not 1<=len(data)<=65535: raise ValueError('Huffman input length')
    queue=[(count,symbol,symbol) for symbol,count in sorted(Counter(data).items())]
    heapq.heapify(queue); ids=itertools.count(256)
    if len(queue)==1:
        symbol=queue[0][2]; other=(symbol+1)&255
        heapq.heappush(queue,(0,other,other))
    while len(queue)>1:
        a=heapq.heappop(queue);b=heapq.heappop(queue)
        heapq.heappush(queue,(a[0]+b[0],next(ids),(a[2],b[2])))
    tree=queue[0][2]; bits=[]; codes={}
    def visit(node,code):
        if isinstance(node,int):
            bits.append(1);bits.extend((node>>i)&1 for i in range(7,-1,-1));codes[node]=code
        else:
            bits.append(0);visit(node[0],code+[0]);visit(node[1],code+[1])
    visit(tree,[])
    for byte in data: bits.extend(codes[byte])
    output=bytearray(len(data).to_bytes(2,'little'))
    for start in range(0,len(bits),8):
        value=0
        for bit in bits[start:start+8]: value=(value<<1)|bit
        output.append(value<<(8-len(bits[start:start+8])))
    return bytes(output)

def decompress(data):
    length=int.from_bytes(data[:2],'little'); position=16
    def bit():
        nonlocal position
        value=(data[position//8]>>(7-position%8))&1;position+=1;return value
    def tree():
        if not bit(): return (tree(),tree())
        value=0
        for _ in range(8): value=(value<<1)|bit()
        return value
    root=tree(); output=bytearray()
    for _ in range(length):
        node=root
        while not isinstance(node,int): node=node[bit()]
        output.append(node)
    return bytes(output)
