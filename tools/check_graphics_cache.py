#!/usr/bin/env python3
"""Check native bitmap equivalence, span boundaries, and DMA cache coherence.

Both programs execute on the py65 NMOS 6502 with modeled REU transfers.
Cycle counts here exclude REU/VIC timing; VICE benchmarks provide timings.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import random
import time

from build_labels import read_labels
from test_scheme import Machine

ROOT=Path(__file__).resolve().parents[1]
FRAME=0xf20000
SIZE=8192

def digest(path):return hashlib.sha256(path.read_bytes()).hexdigest()

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--prg',type=Path,default=ROOT/'build/myscheme-native.prg')
    p.add_argument('--labels',type=Path,default=ROOT/'build/myscheme.labels')
    p.add_argument('--baseline-prg',type=Path,default=ROOT/'build/plot-speed-baseline-20261215/myscheme-native.prg')
    p.add_argument('--baseline-labels',type=Path,default=ROOT/'build/plot-speed-baseline-20261215/myscheme.labels')
    p.add_argument('--json',type=Path,default=ROOT/'build/graphics-cache-results.json')
    a=p.parse_args()
    old=Machine(a.baseline_prg.read_bytes(),read_labels(a.baseline_labels))
    new=Machine(a.prg.read_bytes(),read_labels(a.labels))
    machines=(old,new)
    records=[]
    started=time.monotonic()
    def record(name,**details):
        records.append(dict(name=name,passed=True,**details))
        print('PASS',name,flush=True)
    def setword(m,name,value):m.set_word(m.symbol(name),value&65535)
    def setbyte(m,name,value):m.mem[m.symbol(name)]=value
    def flush(m):
        if 'gfx_cache_flush' in m.labels:m.call('gfx_cache_flush')
    def reset(fill=0):
        for m in machines:
            m.call('gfx_init')
            m.reu[FRAME:FRAME+SIZE+32]=bytes([fill])*(SIZE+32)
    def equal():
        assert old.reu[FRAME:FRAME+SIZE+32]==new.reu[FRAME:FRAME+SIZE+32], 'bitmap or palette differs'
    def span(m,x0,x1,y,paint):
        for key,value in [('gfx_x0',x0),('gfx_x1',x1),('gfx_y',y)]:setword(m,key,value)
        setbyte(m,'gfx_paint',paint)
        m.call('gfx_hspan')
    def line(m,x0,y0,x1,y1,paint):
        for key,value in [('gfx_x0',x0),('gfx_y0',y0),('gfx_x1',x1),('gfx_y1',y1)]:setword(m,key,value)
        setbyte(m,'gfx_paint',paint)
        m.call('gfx_line_core',max_steps=12_000_000)
    def pixel(m,x,y,paint):
        setword(m,'gfx_x',x);setword(m,'gfx_y',y);setbyte(m,'gfx_paint',paint)
        m.call('gfx_putpixel')
    def read(m,x,y):
        setword(m,'gfx_x',x);setword(m,'gfx_y',y);m.call('gfx_getpixel')
        return m.cpu.a

    # Every start/end bit, same-byte/multiple-byte spans, last screen byte,
    # and character-row boundaries exercise VIC's non-linear layout.
    reset(0xa5)
    count=0
    for y in (0,7,8,63,64,199):
        for left in range(8):
            for right in range(8):
                x0=left+(256 if y==199 else 0)
                x1=right+(312 if y==199 else 24)
                for paint in (0,1):
                    for m in machines:span(m,x0,x1,y,paint)
                    flush(new);equal();count+=1
    record('all-span-bit-alignments-and-row-boundaries',comparisons=count)
    reset(0x69)
    for left in range(8):
        for right in range(left,8):
            for paint in (0,1):
                for m in machines:span(m,left,right,37,paint)
                flush(new);equal()
    record('single-byte-span-masks-preserve-neighbor-bits',comparisons=72)

    reset()
    before=[m.reu_transfers for m in machines]
    for m in machines:span(m,0,319,99,1);flush(m)
    equal()
    transfers=[m.reu_transfers-start for m,start in zip(machines,before)]
    assert transfers[0]==640 and transfers[1]==80,transfers
    record('full-width-span-coalesces-to-byte-transfers',baseline_dma=transfers[0],optimized_dma=transfers[1])

    reset()
    for m in machines:
        pixel(m,0,0,1)
        assert read(m,0,0)==1
        assert read(m,1,0)==0
        pixel(m,1,0,1)
        pixel(m,0,0,0)
        assert read(m,1,0)==1 and read(m,0,0)==0
        flush(m)
    equal()
    record('dirty-byte-read-after-write-and-erase')

    reset()
    for m in machines:
        for x,y in ((0,0),(319,199),(9,8),(256,64),(17,7),(18,7)):
            pixel(m,x,y,1)
        flush(m)
    equal()
    record('cache-misses-flush-old-address-before-new-load')

    # Palette setup reuses the shared DMA descriptor while a byte is dirty.
    reset()
    for m in machines:
        pixel(m,27,35,1)
        setbyte(m,'gfx_foreground',3);setbyte(m,'gfx_background',6)
        m.call('gfx_palette_fill')
        flush(m)
    equal()
    assert new.reu[FRAME+0x2000]==0x36
    record('cache-flush-restores-descriptor-after-palette-dma')

    reset()
    for m in machines:
        pixel(m,10,10,1)
        setbyte(m,'gfx_fill_byte',0xff)
        m.call('gfx_bitmap_fill')
        assert read(m,11,10)==1
        pixel(m,10,10,0)
        flush(m)
    equal()
    record('bitmap-clear-discards-stale-dirty-byte-and-invalidates-cache')

    reset(0x96)
    native_lines=[(0,0,319,0),(319,199,0,199),(-100,8,400,8),
                  (-32768,7,32767,7),(32767,199,-32768,199),
                  (-20,-1,500,-1),(-20,200,500,200),
                  (-32768,-32768,32767,-32768),
                  (-32768,32767,32767,32767)]
    for coords in native_lines:
        for paint in (0,1):
            for m in machines:line(m,*coords,paint);flush(m)
            equal()
    record('horizontal-line-fastpath-signed-clipping',comparisons=len(native_lines)*2)

    reset(0x35)
    rng=random.Random(647)
    count=0
    for _ in range(24):
        coords=tuple(rng.randrange(-40,360) if i%2==0 else rng.randrange(-25,225) for i in range(4))
        paint=rng.randrange(2)
        for m in machines:line(m,*coords,paint);flush(m)
        equal();count+=1
    record('sloped-lines-match-bresenham-reference',comparisons=count)

    reset()
    before=new.reu_transfers
    for x in range(8):pixel(new,x,0,1)
    # First read only; the final byte is held until the public boundary.
    assert new.reu_transfers-before==1
    new.call('gfx_finish')
    assert new.reu[FRAME]==255
    assert new.mem[new.symbol('gfx_cache_dirty')]==0
    assert new.reu_transfers-before==2
    record('public-draw-finish-commits-last-byte')

    report=dict(program_sha256=digest(a.prg),baseline_program_sha256=digest(a.baseline_prg),
                passed=len(records),total=len(records),
                engine='py65 NMOS6502 / assembled native graphics / modeled REU',
                timing_note='Cycle counts excluded: this model does not emulate VIC or DMA stalls.',
                seconds=round(time.monotonic()-started,3),tests=records)
    a.json.parent.mkdir(parents=True,exist_ok=True)
    a.json.write_text(json.dumps(report,indent=2)+'\n')
    print(f'{len(records)}/{len(records)} native graphics checks passed')
    return 0

if __name__=='__main__':raise SystemExit(main())
