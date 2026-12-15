"""Exercise LZ/Huffman boundary streams without changing the decoder format."""
from pathlib import Path
import argparse, hashlib, json, random, time
import huffpack
from lzpack import compress_optimized, decompress

ROOT=Path(__file__).resolve().parents[1]

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--json',type=Path,default=ROOT/'build/lzpack-results.json')
    args=parser.parse_args()
    random_source=random.Random(6510)
    long=bytes(random_source.randrange(256) for _ in range(65535))
    fixtures=[('empty',b'',65535),('one-byte',b'x',65535),
        ('two-bytes',b'xy',65535),('all-symbols',bytes(range(256))*2,65535),
        ('literal-boundary',bytes(range(128)),65535),
        ('overlapping-run',b'x'*1000,65535),
        ('overlapping-pattern',b'abcde'*1000,65535),
        ('small-window',(b'0123456789'*30)+bytes(range(200)),32),
        ('window-edge',long+long[:130],65535)]
    rows=[];started=time.monotonic()
    for name,source,window in fixtures:
        packed=compress_optimized(source,window)
        assert decompress(packed,window)==source,name
        at=0;produced=0;maximum_distance=0
        while at<len(packed):
            token=packed[at];at+=1
            if token<128:
                count=token+1
                assert at+count<=len(packed),name
                at+=count;produced+=count
            else:
                assert at+2<=len(packed),name
                distance=int.from_bytes(packed[at:at+2],'little');at+=2
                assert 1<=distance<=min(produced,window),name
                maximum_distance=max(maximum_distance,distance)
                produced+=(token&127)+3
        assert produced==len(source),name
        if name=='window-edge':assert maximum_distance==65535,name
        if packed and len(packed)<=65535:
            coded=huffpack.compress(packed)
            assert huffpack.decompress(coded)==packed,name
            assert decompress(huffpack.decompress(coded),window)==source,name
        rows.append(dict(name=name,passed=True,source_bytes=len(source),
                         source_sha256=hashlib.sha256(source).hexdigest(),
                         lz_bytes=len(packed),max_distance=maximum_distance))
    result=dict(passed=len(rows),total=len(rows),engine='Python / independent token bounds and format round trips',
                seconds=round(time.monotonic()-started,3),tests=rows)
    args.json.parent.mkdir(parents=True,exist_ok=True)
    args.json.write_text(json.dumps(result,indent=2)+'\n')
    print(json.dumps(dict(passed=result['passed'],total=result['total'])))

if __name__=='__main__':main()
