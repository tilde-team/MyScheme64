"""Build a bounded-window LZ stream for the assembly bootstrap decoder."""
from pathlib import Path
from lzpack import compress, compress_optimized, decompress
import huffpack
ROOT = Path(__file__).resolve().parents[1]
names = ['library.scm','library_extra.scm','data.scm','base_more.scm','float.scm','graphics.scm','macros.scm','libraries.scm','time.scm','heap.scm','plotting.scm']
source = b'\n'.join((ROOT/n).read_bytes() for n in names if (ROOT/n).exists())
source += b'\n(%register-builtins)\n' if (ROOT/'libraries.scm').exists() else b''
source += b"\n(%register-if-complete '(scheme inexact) %inexact-exports)\n" if (ROOT/'float.scm').exists() else b''
source += b"\n(%register-library '(myscheme numeric) %numeric-exports)\n" if (ROOT/'float.scm').exists() else b''
source += b"\n(%register-library '(myscheme graphics) %graphics-exports)\n" if (ROOT/'graphics.scm').exists() else b''
source += b"\n(%register-library '(myscheme plot) %plot-exports)\n" if (ROOT/'plotting.scm').exists() else b''
source += b"\n(%register-if-complete '(scheme time) '(current-jiffy jiffies-per-second current-second))\n" if (ROOT/'time.scm').exists() else b''
source += b"\n(%register-library '(myscheme time) %time-exports)\n" if (ROOT/'time.scm').exists() else b''
source += b"\n(%register-library '(myscheme heap) %heap-exports)\n" if (ROOT/'heap.scm').exists() else b''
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
# Plot helper identifiers are private, and all their definitions/references
# are in this source stream. Shorten them without changing exported names,
# strings, source files, or the native primitive ABI.
private_names=sorted({t for t in tokens if t.startswith(b'%plot-')})
used=set(tokens); private_map={}
for i,name in enumerate(private_names):
    candidate=('%p'+format(i,'x')).encode('ascii')
    while candidate in used: candidate+=b'x'
    private_map[name]=candidate;used.add(candidate)
tokens=[private_map.get(t,t) for t in tokens]
minified=bytearray()
for token in tokens:
    if minified and minified[-1] not in b'()\"\'`,' and token[0] not in b'()\"\'`,':minified.append(32)
    minified.extend(token)
source=bytes(minified)+b'\0'
if len(source)>131072:
    raise SystemExit('Bootstrap source exceeds its 128 KiB REU reservation')
choices=[]
for minimum in (3,4):
    for lazy in (False,True):
        plain=compress(source,65535,minimum,lazy)
        assert decompress(plain,65535)==source
        packed=huffpack.compress(plain)
        assert huffpack.decompress(packed)==plain
        choices.append(packed)
plain=compress_optimized(source)
assert decompress(plain,65535)==source
packed=huffpack.compress(plain)
assert huffpack.decompress(packed)==plain
choices.append(packed)
out=min(choices,key=len)
if len(out)>65535: raise SystemExit('Packed bootstrap exceeds 64 KiB')
(ROOT/'build').mkdir(exist_ok=True)
(ROOT/'build/prelude.pack').write_bytes(out)
(ROOT/'build/prelude.source').write_bytes(source)
(ROOT/'build/prelude.size.inc').write_text(f'PRELUDE_SIZE = {len(source)}\n',encoding='ascii')
print(f'Bootstrap source: {len(source)} bytes -> {len(out)} packed bytes')
