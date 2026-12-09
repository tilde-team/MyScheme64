"""Exercise the blocking graphics viewer and verify exact RAM restoration.

The interpreter, REU DMA, VIC bitmap, ROM keyboard polling, and continuation
all execute in VICE. Only Scheme's CHROUT endpoint is captured for comparison.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path

from build_labels import read_labels
from vice_tests import (ROOT, STOP, STUB, CAPTURE, OUTPUT, OUTPUT_END,
                        capture_stub, initialize, quoted, run_vice, store, word)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--prg', type=Path, default=ROOT/'build/myscheme.prg')
    parser.add_argument('--labels', type=Path, default=ROOT/'build/myscheme.labels')
    parser.add_argument('--vice', type=Path, default=ROOT.parent/'GTK3VICE-3.10-win64/bin/x64sc.exe')
    parser.add_argument('--snapshot-from', type=Path)
    parser.add_argument('--work-dir', type=Path, default=ROOT/'build/vice-graphics-show')
    parser.add_argument('--json', type=Path, default=ROOT/'build/graphics-show-results.json')
    parser.add_argument('--timeout', type=float, default=300)
    options = parser.parse_args()
    work = options.work_dir.resolve()
    work.mkdir(parents=True, exist_ok=True)
    program_bytes = options.prg.read_bytes()
    digest = hashlib.sha256(program_bytes).hexdigest()
    labels = read_labels(options.labels)
    restored_pc = labels.get('gfx_show_restored', labels['gfx_high_ram_dma']-3)
    frozen = work/('program-'+digest[:16]+'.prg')
    frozen.write_bytes(program_bytes)
    (work/'input.labels').write_bytes(options.labels.read_bytes())
    if options.snapshot_from:
        stamp = options.snapshot_from/'initialized.sha256'
        if not stamp.exists() or stamp.read_text().strip() != digest:
            parser.error('snapshot and program hashes differ')
        snapshot = (options.snapshot_from/'initialized.vsf').resolve()
    else:
        snapshot = initialize(options.vice, frozen, labels, work, options.timeout)
    source = ('(graphics-clear! 0) (graphics-color! 1 6) '
              '(draw-line! 0 0 319 199) '
              '(draw-rectangle! 24 40 112 104) '
              '(graphics-text! 16 16 "Scheme graphics") '
              '(let ((answer (call/cc (lambda (return) (graphics-show!) (return 42))))) '
              '(list answer (graphics-pixel 0 0) (graphics-pixel 319 199)))')
    source_file = work/'source.prg'
    source_file.write_bytes(bytes(word(labels['TEST_BUFFER']))+source.encode('ascii')+b'\0')
    stub = [0xA9, labels['TEST_BUFFER'] & 255, 0x85, labels['src'],
            0xA9, labels['TEST_BUFFER'] >> 8, 0x85, labels['src']+1,
            0xA9, 0, 0x8D, *word(labels['interactive']),
            0x20, *word(labels['run_source']),
            0xAD, *word(labels['error_code']), 0xD0, 7,
            0xA9, 0, 0x85, labels['outmode'],
            0x20, *word(labels['pr_write']), 0x4C, *word(STOP)]
    before = work/'ram-before.prg'
    after = work/'ram-after.prg'
    output = work/'output.prg'
    error = work/'error.prg'
    image = work/'graphics.png'
    for name in ('ram-before.prg','ram-after.prg','output.prg','error.prg',
                 'graphics.png','vic-before.prg','vic-after.prg','cia-before.prg','cia-after.prg'):
        (work/name).unlink(missing_ok=True)
    commands = ['undump '+quoted(snapshot),
                'logname '+quoted(work/'monitor.log'), 'log on', 'delete',
                f'f ${OUTPUT:04x} ${OUTPUT_END:04x} 00',
                'load '+quoted(source_file)+' 0',
                store(CAPTURE,capture_stub()),
                store(labels['rom_putchar'],[0x4C,*word(CAPTURE)]),
                store(STUB,stub), 'r sp=$ff',
                f'break exec ${labels["gfx_show"]:04x}',
                f'break exec ${labels["gfx_show_wait"]:04x}',
                f'break exec ${restored_pc:04x}',
                f'break exec ${STOP:04x}', 'ignore 2 3', f'g ${STUB:04x}',
                'bank ram', 'save '+quoted(before)+' 0 $cc00 $ffff', 'bank cpu',
                'save '+quoted(work/'vic-before.prg')+' 0 $d011 $d021',
                'save '+quoted(work/'cia-before.prg')+' 0 $dd00 $dd02',
                'disable 1', 'g', 'screenshot '+quoted(image)+' 2',
                'disable 2', '> $0277 $0d', '> $00c6 $01', 'g',
                'bank ram', 'save '+quoted(after)+' 0 $cc00 $ffff', 'bank cpu',
                'save '+quoted(work/'vic-after.prg')+' 0 $d011 $d021',
                'save '+quoted(work/'cia-after.prg')+' 0 $dd00 $dd02',
                'disable 3', 'g',
                'save '+quoted(error)+f' 0 ${labels["error_code"]:04x} ${labels["error_code"]:04x}',
                'save '+quoted(output)+f' 0 ${OUTPUT:04x} ${OUTPUT_END:04x}', 'quit']
    script = work/'show.mon'
    script.write_text('\n'.join(commands)+'\n',encoding='ascii')
    launch_error = None
    try:
        run_vice(options.vice,script,work/'vice.log',options.timeout)
    except Exception as failure:
        launch_error = str(failure)
    results = []
    if all(p.exists() for p in (before,after,output,error)):
        a = before.read_bytes()[2:]
        b = after.read_bytes()[2:]
        results.append({'name':'viewer-restores-all-high-ram','passed':a==b,
                        'bytes':len(a), 'differences':sum(x!=y for x,y in zip(a,b))})
        va = (work/'vic-before.prg').read_bytes()[2:]
        vb = (work/'vic-after.prg').read_bytes()[2:]
        selected = ((0,0x7f),(4,255),(5,255),(7,255),(15,15),(16,15))
        ca = (work/'cia-before.prg').read_bytes()[2:]
        cb = (work/'cia-after.prg').read_bytes()[2:]
        restored = all((va[i]&mask)==(vb[i]&mask) for i,mask in selected)
        restored &= (ca[0]&3)==(cb[0]&3) and ca[2]==cb[2]
        results.append({'name':'viewer-restores-vic-and-cia','passed':bool(restored)})
        actual = output.read_bytes()[2:].rstrip(b'\0').decode('latin1').replace('\r','\n')
        code = error.read_bytes()[2]
        results.append({'name':'viewer-preserves-source-and-continuation',
                        'passed':code==0 and actual=='(42 1 1)', 'actual':actual,'error':code})
        results.append({'name':'viewer-produced-screenshot','passed':image.exists()})
    else:
        results.append({'name':'viewer-completed-checkpoints','passed':False,
                        'failure':launch_error or 'missing monitor results'})
    report = {'passed':sum(x['passed'] for x in results),'total':len(results),
              'program_sha256':digest, 'engine':'VICE x64sc / native 6510 / 16 MiB REU',
              'screenshot':str(image),'tests':results}
    options.json.parent.mkdir(parents=True,exist_ok=True)
    options.json.write_text(json.dumps(report,indent=2)+'\n')
    print(json.dumps(report,indent=2))
    return 0 if report['passed']==report['total'] else 1


if __name__ == '__main__':
    raise SystemExit(main())
