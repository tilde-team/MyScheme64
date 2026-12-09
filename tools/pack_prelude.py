"""Build a bounded-window LZ stream for the assembly bootstrap decoder."""
from pathlib import Path
ROOT = Path(__file__).resolve().parents[1]
names = ['library.scm','library_extra.scm','data.scm','base_more.scm','macros.scm','libraries.scm']
source = b'\n'.join((ROOT/n).read_bytes() for n in names if (ROOT/n).exists())
source += b'\n(%register-builtins)\n' if (ROOT/'libraries.scm').exists() else b''
# Lexical minification leaves original source files readable. Quoted strings,
# escaped identifiers, and character literals are copied byte-for-byte.
tokens=[]
i=0
while i<len(source):
    if source[i] in b' \t\r\n': i+=1;continue
    if source[i]==59:
        end=source.find(b'\n',i);i=len(source) if end<0 else end+1;continue
    start=i
    if source[i] in (34,124):
        delimiter=source[i];i+=1
        while i<len(source):
            if source[i]==92:i+=2;continue
            if source[i]==delimiter:i+=1;break
            i+=1
    elif source[i:i+2]==b'#\\':
        i+=2
        if i<len(source):
            first=source[i];i+=1
            if chr(first).isalpha():
                while i<len(source) and source[i] not in b' \t\r\n()\"\'`,;':i+=1
    elif source[i] in b'()\'`,':
        i+=1
        if source[start:i]==b',' and source[i:i+1]==b'@':i+=1
    else:
        i+=1
        while i<len(source) and source[i] not in b' \t\r\n()\"\'`,;|':i+=1
    tokens.append(source[start:i])
minified=bytearray()
for token in tokens:
    if minified and minified[-1] not in b'()\"\'`,' and token[0] not in b'()\"\'`,':minified.append(32)
    minified.extend(token)
source=bytes(minified)+b'\0'
if len(source)>65535:
    raise SystemExit('Bootstrap source exceeds the 65535-byte streaming limit')
out = bytearray()
literals = bytearray()
def flush():
    while literals:
        count = min(128,len(literals))
        out.append(count-1)
        out.extend(literals[:count])
        del literals[:count]
pos=0
while pos<len(source):
    best_len=0
    best_distance=0
    floor=max(0,pos-8192)
    candidate=source.rfind(source[pos:pos+3],floor,pos+2) if pos+3<=len(source) else -1
    while candidate>=floor and candidate>=0:
        distance=pos-candidate
        length=0
        while length<130 and pos+length<len(source) and source[pos+length]==source[pos+length-distance]:
            length+=1
        if length>best_len:
            best_len,best_distance=length,distance
            if best_len==130:break
        candidate=source.rfind(source[pos:pos+3],floor,candidate+2)
    if best_len>=3:
        flush()
        out.extend((128+best_len-3,best_distance&255,(best_distance>>8)&31))
        pos+=best_len
    else:
        literals.append(source[pos]);pos+=1
        if len(literals)==128:flush()
flush()
(ROOT/'build').mkdir(exist_ok=True)
(ROOT/'build/prelude.pack').write_bytes(out)
(ROOT/'build/prelude.source').write_bytes(source)
(ROOT/'build/prelude.size.inc').write_text(f'PRELUDE_SIZE = {len(source)}\n',encoding='ascii')
print(f'Bootstrap source: {len(source)} bytes -> {len(out)} packed bytes')
