"""Execute the actual 6510 bootstrap decoder against long-window LZ cases."""
from pathlib import Path
import hashlib
import json
import random
from test_scheme import Machine, read_labels
from lzpack import compress, decompress
import huffpack

ROOT=Path(__file__).resolve().parents[1]
build=ROOT/'build'
program=(build/'myscheme.prg').read_bytes()
labels=read_labels(build/'myscheme.labels')
source=(build/'prelude.source').read_bytes()
template=Machine(program,labels)
state={'memory':template.mem[:],'reu':bytes(template.reu),
       'registers':{n:getattr(template.cpu,n) for n in ('a','x','y','p','sp')}}
rng=random.Random(6510)
prefix=bytes(rng.randrange(256) for _ in range(10000))
far=(prefix+bytes((i*37)&255 for i in range(65535-len(prefix))))
far=(far+prefix)[:len(source)]
cases=[('compiled-prelude',source),('overlapping-distance-one',b'A'*len(source)),
       ('page-crossing',bytes(range(256))*(len(source)//256)+bytes(range(len(source)%256))),
       ('maximum-distance-65535',far)]
records=[]
for name,data in cases:
    assert len(data)==len(source)
    raw=compress(data,65535,3,True)
    assert decompress(raw,65535)==data
    packed=huffpack.compress(raw)
    assert len(packed)<=65535
    cursor=0;distances=[]
    while cursor<len(raw):
        token=raw[cursor];cursor+=1
        if token<128:cursor+=token+1
        else:distances.append(raw[cursor]|raw[cursor+1]<<8);cursor+=2
    if name=='maximum-distance-65535':assert max(distances)==65535
    machine=Machine(program,labels,state)
    machine.reu[0xF50000:0xF50000+len(packed)]=packed
    steps=machine.call('bootstrap_unpack',100_000_000)
    assert machine.reu[0xF00000:0xF00000+len(data)]==data,name
    records.append(dict(name=name,passed=True,bytes=len(data),packed_bytes=len(packed),
                        maximum_match_distance=max(distances,default=0),instructions=steps))
    print('PASS',name,flush=True)
report=dict(program_sha256=hashlib.sha256(program).hexdigest(),
            engine='py65 NMOS 6502 / assembled REU bootstrap decoder',
            passed=len(records),total=len(records),tests=records)
(build/'bootstrap-decoder-results.json').write_text(json.dumps(report,indent=2)+'\n')
print(json.dumps(dict(passed=len(records),total=len(records))))
