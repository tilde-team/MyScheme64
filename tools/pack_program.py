"""Wrap native 6510 code and Scheme bootstrap in one REU-loading PRG."""
from pathlib import Path
import argparse,hashlib,json,subprocess,os
from lzpack import compress,compress_optimized,decompress
import huffpack
from build_labels import read_labels

ROOT=Path(__file__).resolve().parents[1]
def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output',type=Path,default=ROOT/'build')
    parser.add_argument('--assembler',type=Path,default=ROOT.parent/'64tass-1.60.3243/64tass.exe')
    parser.add_argument('--ultimate-turbo-index',type=int,default=15,choices=range(-1,16),
                        help='Request this startup speed on exposed Ultimate registers (default: 15; -1 disables).')
    parser.add_argument('--program-name',default='myscheme.prg')
    args=parser.parse_args(); out=args.output.resolve(); out.mkdir(exist_ok=True,parents=True)
    if Path(args.program_name).name!=args.program_name or not args.program_name.endswith('.prg'):
        parser.error('--program-name must be a PRG filename without directories')
    stem=Path(args.program_name).stem
    native=(out/'myscheme-native.prg').read_bytes(); payload=native[2:]
    load=int.from_bytes(native[:2],'little'); labels=read_labels(out/'myscheme.labels')
    native_limit=labels.get('heap_cache',0xc000)
    if load+len(payload)>native_limit:
        raise SystemExit(f'Resident native code overlaps work RAM at ${native_limit:04X}')
    choices=[]
    for minimum in (3,4):
        for lazy in (False,True):
            plain=compress(payload,65535,minimum,lazy)
            assert decompress(plain,65535)==payload
            packed=huffpack.compress(plain)
            assert huffpack.decompress(packed)==plain
            choices.append(packed)
    plain=compress_optimized(payload)
    assert decompress(plain,65535)==payload
    optimized=huffpack.compress(plain)
    assert huffpack.decompress(optimized)==plain
    choices.append(optimized)
    packed=min(choices,key=len)
    scheme=(ROOT/'build/prelude.pack').read_bytes()
    (out/'native.pack').write_bytes(packed)
    if out!=ROOT/'build': (out/'prelude.pack').write_bytes(scheme)
    def quote(path): return '"'+os.path.relpath(path,out).replace('\\','/')+'"'
    assembly=(f'NATIVE_LOAD = ${load:x}\nNATIVE_START = ${labels["start"]:x}\n'
              f'NATIVE_SIZE = {len(payload)}\nPACKED_NATIVE_SIZE = {len(packed)}\n'
              f'PACKED_SCHEME_SIZE = {len(scheme)}\nULTIMATE_TURBO_INDEX = {args.ultimate_turbo_index}\n.cpu "6502"\n.enc "ascii"\n.cdef 0,127,0\n'
              '.include '+quote(ROOT/'loader.asm')+'\n'
              'packed_native: .binary '+quote(out/'native.pack')+'\n'
              'packed_scheme: .binary '+quote(out/'prelude.pack')+'\n'
              'loader_end:\n.cerror * > $d000,"Packed PRG crosses the C64 I/O area"\n')
    source=out/(stem+'-loader.asm');source.write_text(assembly,encoding='ascii')
    subprocess.run([str(args.assembler),'-a','-B','-C','--cbm-prg',
                    '-l',str(out/(stem+'-loader.labels')),'-L',str(out/(stem+'-loader.list')),
                    '-o',str(out/args.program_name),str(source)],check=True,cwd=ROOT)
    program=(out/args.program_name).read_bytes()
    metadata=dict(format='MyScheme REU loader 2',program_sha256=hashlib.sha256(program).hexdigest(),
                  native_sha256=hashlib.sha256(native).hexdigest(),native_bytes=len(native),
                  native_packed_bytes=len(packed),prelude_packed_bytes=len(scheme),
                  program_bytes=len(program),native_end=load+len(payload),
                  ultimate_startup_turbo_index=args.ultimate_turbo_index)
    (out/(stem+'-image.json')).write_text(json.dumps(metadata,indent=2)+'\n')
    print(f'Native image {len(payload)} -> {len(packed)} packed; PRG {len(program)} bytes')
if __name__=='__main__': main()
