"""Exercise native CIA2 TOD clocks with IRQs masked and controlled boundaries.

Every device write is an actual 6510 STA, not a monitor memory shortcut.
Clock registers are changed only in isolated VICE processes/snapshots.
"""
from __future__ import annotations
import argparse
import hashlib
import json
from pathlib import Path
import re
import os
import subprocess
import time
from build_labels import read_labels
from vice_tests import ROOT, initialize, quoted, run_vice, store, word

STUB, STOP, CAPTURE = 0xCE00, 0xCF50, 0xCF80

class Code:
    def __init__(self): self.data=[]; self.labels={}; self.fixups=[]
    def emit(self,*values): self.data.extend(values); return self
    def mark(self,name): self.labels[name]=len(self.data); return self
    def branch(self,opcode,target):
        self.data.extend((opcode,0));self.fixups.append((len(self.data)-1,target));return self
    def call(self,address): return self.emit(0x20,*word(address))
    def write(self,address,value): return self.emit(0xA9,value&255,0x8D,*word(address))
    def finish(self):
        for index,name in self.fixups:
            distance=self.labels[name]-index-1
            assert -128<=distance<=127
            self.data[index]=distance&255
        return self.data

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--prg',type=Path,default=ROOT/'build/myscheme.prg')
    p.add_argument('--labels',type=Path,default=ROOT/'build/myscheme.labels')
    p.add_argument('--vice',type=Path,default=ROOT.parent/'GTK3VICE-3.10-win64/bin/x64sc.exe')
    p.add_argument('--snapshot-from',type=Path)
    p.add_argument('--snapshot-ntsc-from',type=Path)
    p.add_argument('--work-dir',type=Path,default=ROOT/'build/vice-time-hardware')
    p.add_argument('--json',type=Path,default=ROOT/'build/time-hardware-results.json')
    p.add_argument('--timeout',type=float,default=600)
    a=p.parse_args();w=a.work_dir.resolve();w.mkdir(parents=True,exist_ok=True)
    program=a.prg.read_bytes();digest=hashlib.sha256(program).hexdigest();l=read_labels(a.labels)
    required=['time_init','time_poll','time_ticks','time_exhausted','time_current_jiffy','time_jiffies_per_second']
    for name in required:
        if name not in l:p.error('Missing timing label '+name)
    frozen=w/'input.prg';frozen.write_bytes(program);(w/'input.labels').write_bytes(a.labels.read_bytes())
    if a.snapshot_from:
        snapshot=a.snapshot_from.resolve()/'initialized.vsf'
        if snapshot.with_suffix('.sha256').read_text().strip()!=digest:p.error('Snapshot differs from PRG')
    else:snapshot=initialize(a.vice,frozen,l,w,a.timeout)
    ntsc_work=a.snapshot_ntsc_from.resolve() if a.snapshot_ntsc_from else w/'ntsc-initialized'
    ntsc_snapshot=ntsc_work/'initialized.vsf'
    def run_ntsc(script,log):
        args=[str(a.vice),'-default','-console','-warp','-ntsc','-power60',
              '-sounddev','dummy','-reu','-reusize','16384','-initbreak','ready',
              '-logfile',str(log),'-moncommands',str(script),'-limitcycles','0']
        startupinfo=None
        if os.name=='nt':
            startupinfo=subprocess.STARTUPINFO();startupinfo.dwFlags|=subprocess.STARTF_USESHOWWINDOW;startupinfo.wShowWindow=0
        process=subprocess.Popen(args,cwd=ROOT,startupinfo=startupinfo,
                creationflags=getattr(subprocess,'CREATE_NO_WINDOW',0))
        started=time.monotonic();notice=started
        try:
            while process.poll() is None:
                time.sleep(.2);now=time.monotonic()
                if now-notice>=15:print(f'NTSC VICE running ({now-started:.0f}s)',flush=True);notice=now
                if now-started>a.timeout:raise TimeoutError('NTSC VICE timed out')
        finally:
            if process.poll() is None:process.kill();process.wait()
        if process.returncode:raise RuntimeError('NTSC VICE exited '+str(process.returncode))
    def initialize_ntsc():
        ntsc_work.mkdir(parents=True,exist_ok=True);stamp=ntsc_snapshot.with_suffix('.sha256')
        if ntsc_snapshot.exists() and stamp.exists() and stamp.read_text().strip()==digest:return
        if a.snapshot_ntsc_from:p.error('Requested NTSC snapshot is missing or mismatched')
        status=ntsc_work/'status.prg';status.unlink(missing_ok=True)
        commands=['logname '+quoted(ntsc_work/'monitor.log'),'log on','load '+quoted(frozen)+' 0',
                  f'break exec ${l["init_runtime_done"]:04x}',f'g ${l["start"]:04x}',
                  'save '+quoted(status)+f' 0 ${l["error_code"]:04x} ${l["error_code"]:04x}',
                  'dump '+quoted(ntsc_snapshot),'quit']
        script=ntsc_work/'initialize.mon';script.write_text('\n'.join(commands)+'\n')
        print('Initializing native Scheme on NTSC / 60 Hz power',flush=True)
        run_ntsc(script,ntsc_work/'vice.log')
        if not status.exists() or status.read_bytes()[2]!=0:raise RuntimeError('NTSC initialization failed')
        stamp.write_text(digest+'\n')
    def start():return Code().emit(0x78,0xD8,0xA9,0x35,0x85,1)
    def init(code,pal=1):return code.write(0x02A6,pal).call(l['time_init'])
    def ticks(code,value):
        for i in range(4):code.write(l['time_ticks']+i,value>>(8*i))
        return code
    def tod(code,hour,minute,second,tenth,freeze=True):
        # Original 6526 silicon (and VICE) flips AM/PM when writing hour12.
        written_hour=hour^0x80 if hour&0x7F==0x12 else hour
        code.emit(0xAD,0x0F,0xDD,0x29,0x7F,0x8D,0x0F,0xDD)
        for address,value in [(0xDD0B,written_hour),(0xDD0A,minute),(0xDD09,second),(0xDD08,tenth)]:code.write(address,value)
        if freeze:code.write(0xDD0B,written_hour)
        return code
    def save_registers(code):
        return code.emit(0x8D,*word(CAPTURE),0x8E,*word(CAPTURE+1),0x8C,*word(CAPTURE+2),0x08,0x68,0x8D,*word(CAPTURE+3))
    def integer_result(code,routine):
        return code.call(l[routine]).emit(0xA5,l['val'],0x85,l['obj'],0xA5,l['val']+1,0x85,l['obj']+1).call(l['pm_get_integer'])
    def busy(code):
        code.write(CAPTURE+31,15).mark('outer').emit(0xA0,0).mark('middle').emit(0xA2,0).mark('inner').emit(0xCA).branch(0xD0,'inner').emit(0x88).branch(0xD0,'middle').emit(0xCE,*word(CAPTURE+31)).branch(0xD0,'outer')
        return code
    cases=[]
    for pal in (1,0):
        code=start().write(0xDD0E,0x2A|(0 if pal else 0x80)).write(0xDD0F,0x82)
        init(code,pal)
        cases.append(dict(name='init-preserves-controls-'+('PAL' if pal else 'NTSC'),code=code,
                          check='controls',pal=pal))
    for pal in (1,0):
        code=init(start(),pal);busy(code).call(l['time_poll'])
        cases.append(dict(name='TOD-advances-under-SEI-'+('PAL' if pal else 'NTSC'),code=code,
                          ntsc=not pal,check='advance'))
    for name,before,after in [
        ('BCD-minute-rollover',(0x12,0,0x59,9),(0x12,1,0,1)),
        ('AM-to-PM-noon',(0x11,0x59,0x59,9),(0x92,0,0,1)),
        ('midnight-rollover',(0x91,0x59,0x59,9),(0x12,0,0,1)),
    ]:
        code=init(start());tod(code,*before).call(l['time_poll']);ticks(code,0);tod(code,*after).call(l['time_poll'])
        cases.append(dict(name=name,code=code,check='ticks',expected=2))
    code=init(start());tod(code,0x12,0,0,0).call(l['time_poll']);ticks(code,0);tod(code,0x12,0,1,2).call(l['time_poll'])
    # Fill ZP only after initialization; a bare time_poll must preserve it.
    code.emit(0xA2,0x9F,0xA9,0xA7).mark('fill-zp').emit(0x95,0x20,0xCA,0xE0,0xFF).branch(0xD0,'fill-zp')
    code.emit(0xA9,0x5A,0xA2,0xA5,0xA0,0x3C,0x38,0x78,0xD8,0xB8).call(l['time_poll']);save_registers(code)
    cases.append(dict(name='stable-read-preserves-registers-and-ZP',code=code,check='abi',expected=12))
    code=init(start());tod(code,0x12,0,0,0).call(l['time_poll']);ticks(code,327679);integer_result(code,'time_current_jiffy')
    cases.append(dict(name='jiffy-floor-at-exact16-maximum',code=code,check='integer',expected=32767))
    code=init(start());tod(code,0x12,0,0,0).call(l['time_poll']);ticks(code,327680);code.call(l['time_current_jiffy'])
    cases.append(dict(name='jiffy-overflow-signals-restriction',code=code,check='restriction'))
    code=init(start());tod(code,0x12,0,0,0).call(l['time_poll']);ticks(code,0xFFFFFFFF);tod(code,0x12,0,0,2).call(l['time_poll'])
    cases.append(dict(name='counter-overflow-is-sticky',code=code,check='exhausted'))
    groups={False:[],True:[]}
    for i,case in enumerate(cases):
        d=w/f'case-{i:02d}';d.mkdir(exist_ok=True);case['directory']=d
        for filename in ('ticks.prg','exhausted.prg','controls.prg','turbo.prg','registers.prg','integer.prg','zp.prg'):
            (d/filename).unlink(missing_ok=True)
        ntsc=bool(case.get('ntsc'));commands=groups[ntsc]
        commands += ['undump '+quoted(ntsc_snapshot if ntsc else snapshot),'delete','logname '+quoted(d/'monitor.log'),'log on']
        code=case['code'];code.emit(0x4C,*word(STOP));data=code.finish()
        assert STUB+len(data)<STOP,(case['name'],len(data))
        commands += [store(STUB,data),f'f ${CAPTURE:04x} ${CAPTURE+31:04x} 00','r sp=$ff',f'break exec ${STOP:04x}']
        if case['check']=='restriction':commands.append(f'break exec ${l["sys_error"]:04x}')
        commands += [f'g ${STUB:04x}','r',
            'save '+quoted(d/'ticks.prg')+f' 0 ${l["time_ticks"]:04x} ${l["time_ticks"]+3:04x}',
            'save '+quoted(d/'exhausted.prg')+f' 0 ${l["time_exhausted"]:04x} ${l["time_exhausted"]:04x}',
            'save '+quoted(d/'controls.prg')+' 0 $dd0e $dd0f',
            'save '+quoted(d/'turbo.prg')+' 0 $d031 $d031',
            'save '+quoted(d/'registers.prg')+f' 0 ${CAPTURE:04x} ${CAPTURE+3:04x}',
            'save '+quoted(d/'integer.prg')+f' 0 ${l["num"]:04x} ${l["num"]+1:04x}',
            'save '+quoted(d/'zp.prg')+' 0 $0020 $00bf','log off']
    launch_error=None
    try:
        commands=groups[False]+['quit'];script=w/'hardware-pal.mon';script.write_text('\n'.join(commands)+'\n',encoding='ascii')
        run_vice(a.vice,script,w/'vice-pal.log',a.timeout)
        print('PAL hardware checkpoints completed',flush=True)
        initialize_ntsc()
        commands=groups[True]+['quit'];script=w/'hardware-ntsc.mon';script.write_text('\n'.join(commands)+'\n',encoding='ascii')
        run_ntsc(script,w/'vice-ntsc.log')
    except Exception as error:launch_error=str(error)
    results=[]
    for case in cases:
        row={'name':case['name'],'passed':False};d=case['directory']
        try:
            count=int.from_bytes((d/'ticks.prg').read_bytes()[2:6],'little')
            exhausted=(d/'exhausted.prg').read_bytes()[2]
            controls=(d/'controls.prg').read_bytes()[2:]
            register=(d/'registers.prg').read_bytes()[2:]
            integer=int.from_bytes((d/'integer.prg').read_bytes()[2:4],'little',signed=True)
            monitor=(d/'monitor.log').read_text(errors='replace')
            regs=re.findall(r'^\.;([0-9a-fA-F]{4})\s+([0-9a-fA-F]{2})\s',monitor,re.M)
            pc,value=(int(s,16) for s in regs[-1])
            kind=case['check'];okay=pc==STOP
            if kind=='controls':okay &= controls==bytes((0x2A|(0x80 if case['pal'] else 0),0x82))
            # About five seconds of 6510 work; these bounds allow VIC stalls
            # but reject the 5/6 or 6/5 rate from a wrong mains divider.
            elif kind=='advance':okay &= 48<=count<=58
            elif kind=='ticks':okay &= count==case['expected']
            elif kind=='abi':okay &= count==case['expected'] and register[:3]==bytes((0x5A,0xA5,0x3C)) and register[3]&0xCF==5 and (d/'zp.prg').read_bytes()[2:]==bytes([0xA7])*160
            elif kind=='integer':okay &= integer==case['expected']
            elif kind=='restriction':okay=pc==l['sys_error'] and value==l['ERR_UNSUPPORTED']
            elif kind=='exhausted':okay &= exhausted!=0
            # Ordinary VICE's turbo register must remain unavailable/unmodified.
            okay &= (d/'turbo.prg').read_bytes()[2]==0xFF
            row.update(passed=bool(okay),ticks=count,exhausted=exhausted,pc=pc,a=value)
            if not okay:row.update(controls=list(controls),registers=list(register),integer=integer)
        except Exception as error:row['failure']=launch_error or str(error)
        results.append(row);print(('PASS ' if row['passed'] else 'FAIL ')+row['name'],flush=True)
    report={'program_sha256':digest,'engine':'VICE x64sc / actual CIA2 TOD, 6510, PAL+NTSC / 16 MiB REU',
            'passed':sum(r['passed'] for r in results),'total':len(results),'tests':results}
    a.json.parent.mkdir(parents=True,exist_ok=True);a.json.write_text(json.dumps(report,indent=2)+'\n')
    print(json.dumps({k:v for k,v in report.items() if k!='tests'},indent=2))
    return 0 if report['passed']==report['total'] else 1

if __name__=='__main__':raise SystemExit(main())
