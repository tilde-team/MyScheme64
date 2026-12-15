"""Measure frozen plotting workloads in real VICE and compare complete frames.

Each case restores a matching initialized 16 MiB REU snapshot, runs its
untimed setup, then measures the CPU cycles for parsing/evaluating `source`.
The timed interval includes flushing an optional native graphics cache.
It excludes startup, scene preparation/sampling specified in setup, output
serialization, framebuffer extraction, and waiting for a viewer keypress.
These PAL VICE cycles are not physical Ultimate turbo wall-clock timings.
"""
from __future__ import annotations

import argparse
from concurrent.futures import ThreadPoolExecutor
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import threading
import time

from build_labels import read_labels
from vice_tests import ROOT, initialize, quoted, store, word

STUB=0xCF00
STOP=0xCF50
FRAME_START=0x1000
FRAME_BYTES=8192+1024
PROCESSES={}
PROCESS_LOCK=threading.Lock()


def sha(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def snapshot_cpu(path: Path) -> dict:
    """Read VICE's uint64 CLOCK; Windows monitor STOPWATCH truncates to 32 bits.

    VSF 2.0 headers contain a 19-byte magic, two version bytes and a 16-byte
    machine name, followed optionally by a 21-byte VICE version record.
    Module headers contain a 16-byte name, major/minor bytes and a uint32
    total module length. MAINCPU 1.4 and MAINC64CPU 1.5 begin with CLOCK64,
    four eight-bit A/X/Y/SP registers and the sixteen-bit PC.
    """
    data=path.read_bytes()
    if data[:19]!=b'VICE Snapshot File\x1a' or data[19:21]!=bytes([2,0]):
        raise ValueError('Unsupported VICE snapshot header: '+str(path))
    position=37
    if data[position:position+13]==b'VICE Version\x1a':position+=21
    while position+22<=len(data):
        name=data[position:position+16].split(b'\0',1)[0]
        version=tuple(data[position+16:position+18])
        length=int.from_bytes(data[position+18:position+22],'little')
        if length<22 or position+length>len(data):
            raise ValueError('Invalid snapshot module length: '+str(path))
        if (name,version) in ((b'MAINCPU',(1,4)),(b'MAINC64CPU',(1,5))):
            payload=data[position+22:position+length]
            if len(payload)<15:raise ValueError('Truncated CPU module')
            return dict(clock=int.from_bytes(payload[:8],'little'),
                        pc=int.from_bytes(payload[12:14],'little'),
                        module=name.decode('ascii'),version=list(version))
        position+=length
    raise ValueError('Supported C64 CPU module missing: '+str(path))


def run(vice: Path, script: Path, logfile: Path, timeout: float) -> int:
    args=[str(vice),'-default','-pal','-console','-warp','-sounddev','dummy',
          '-reu','-reusize','16384','-initbreak','ready','-logfile',str(logfile),
          '-moncommands',str(script),'-limitcycles','0']
    startupinfo=None
    if os.name=='nt':
        startupinfo=subprocess.STARTUPINFO()
        startupinfo.dwFlags|=subprocess.STARTF_USESHOWWINDOW
        startupinfo.wShowWindow=subprocess.SW_HIDE
    with subprocess.Popen(args,cwd=ROOT,startupinfo=startupinfo,
                          creationflags=getattr(subprocess,'CREATE_NO_WINDOW',0)) as process:
        with PROCESS_LOCK:PROCESSES[process.pid]=process
        try:
            return process.wait(timeout=timeout)
        except subprocess.TimeoutExpired:
            process.kill()
            process.wait()
            raise TimeoutError(f'VICE exceeded {timeout:g}s; see {logfile}')
        finally:
            with PROCESS_LOCK:PROCESSES.pop(process.pid,None)


def stub(labels: dict, flush: bool) -> list[int]:
    code=[0x78,0xD8,0xA9,0x35,0x85,1,
          0xA9,labels['TEST_BUFFER']&255,0x85,labels['src'],
          0xA9,labels['TEST_BUFFER']>>8,0x85,labels['src']+1,
          0xA9,0,0x8D,*word(labels['interactive']),
          0x20,*word(labels['run_source'])]
    if flush and 'gfx_cache_flush' in labels:
        code += [0x20,*word(labels['gfx_cache_flush'])]
    return code+[0x4C,*word(STOP)]


def frame_stub() -> list[int]:
    # Execute the transfer command on the emulated CPU: a monitor register
    # write alone schedules REU DMA without advancing the emulated machine.
    code=[]
    for index,value in enumerate([0,0x10,0,0,0xF2,0,0x24,0,0]):
        code += [0xA9,value,0x8D,*word(0xDF02+index)]
    return code+[0xA9,0x91,0x8D,0x01,0xDF,0x4C,*word(STOP)]


def compare_row(result: dict, previous: dict) -> None:
    for key in ('source_sha256','setup_sha256'):
        if result[key]!=previous[key]:raise ValueError('Benchmark inputs changed: '+key)
    result['checks']['framebuffer_matches_baseline']=result['framebuffer_sha256']==previous['framebuffer_sha256']
    result['checks']['setup_collection_observed_in_both_builds']=(
        result['setup_explicit_gc'] and previous['setup_explicit_gc'] and
        result['setup_garbage_collections']>0 and previous['setup_garbage_collections']>0)
    cycles=result['cycles']
    result.update(baseline_cycles=previous['cycles'],speedup=previous['cycles']/cycles,
                  fewer_cycles_percent=100*(previous['cycles']-cycles)/previous['cycles'],
                  baseline_garbage_collections=previous['garbage_collections'],
                  baseline_setup_garbage_collections=previous['setup_garbage_collections'],
                  baseline_free_cells_before=previous['free_cells_before'],
                  baseline_free_cells_after=previous['free_cells_after'])
    frames=[]
    for row in (result,previous):
        path=Path(row['frame_file'])
        if path.is_file():
            frame=path.read_bytes()[2:]
            if len(frame)!=FRAME_BYTES or sha(frame)!=row['framebuffer_sha256']:
                raise ValueError('Captured framebuffer changed: '+str(path))
            frames.append(frame)
    if len(frames)==2:
        result['different_bitmap_bits']=sum((a^b).bit_count() for a,b in zip(frames[0][:8192],frames[1][:8192]))
    result['passed']=all(result['checks'].values())


def add_comparison(report: dict, baseline: dict, path: Path) -> None:
    report.update(baseline_program_sha256=baseline['program_sha256'],
                  baseline_report_sha256=sha(path.read_bytes()),
                  total_baseline_cycles=sum(r['baseline_cycles'] for r in report['tests']),
                  total_candidate_cycles=sum(r['cycles'] for r in report['tests']))
    report['aggregate_speedup']=report['total_baseline_cycles']/report['total_candidate_cycles']


def compare_saved(candidate_path: Path, baseline_path: Path, output: Path) -> int:
    report=json.loads(candidate_path.read_text(encoding='utf-8-sig'))
    baseline=json.loads(baseline_path.read_text(encoding='utf-8-sig'))
    for key in ('suite_sha256','engine','timing_scope','cycle_counter'):
        if report[key]!=baseline[key]:raise ValueError('Comparison reports differ: '+key)
    if 'uint64' not in report['cycle_counter']:raise ValueError('Require verified uint64 clocks')
    if [r['name'] for r in report['tests']] != [r['name'] for r in baseline['tests']]:
        raise ValueError('Comparison reports select different workloads')
    for data in (report,baseline):
        if data['passed']!=data['total']:raise ValueError('An input report contains failures')
        for row in data['tests']:
            if row['clock64_after']-row['clock64_before']!=row['cycles']:
                raise ValueError('Clock delta does not match measured cycles')
    for result,previous in zip(report['tests'],baseline['tests']):
        compare_row(result,previous)
        print(f'{"PASS" if result["passed"] else "FAIL"} {result["name"]}: '+
              f'{result["cycles"]:,} cycles; {result["speedup"]:.3f}x',flush=True)
    report['passed']=sum(row['passed'] for row in report['tests'])
    report['source_candidate_report_sha256']=sha(candidate_path.read_bytes())
    add_comparison(report,baseline,baseline_path)
    output.parent.mkdir(parents=True,exist_ok=True)
    output.write_text(json.dumps(report,indent=2)+'\n',encoding='utf-8')
    return 0 if report['passed']==report['total'] else 1


def case_run(options, case: dict, index: int, snapshot: Path, labels: dict,
             baseline: dict | None) -> dict:
    directory=options.work_dir/f'{index:02d}-{case["name"]}'
    directory.mkdir(parents=True,exist_ok=True)
    for key in ('setup','source'):
        data=case[key].encode('ascii')
        if b'\0' in data or len(data)>4095:
            raise ValueError(f'{case["name"]} {key} exceeds the embedding source buffer')
        (directory/(key+'.prg')).write_bytes(bytes(word(labels['TEST_BUFFER']))+data+b'\0')
    if labels['free_count'] != labels['gc_count']+2:
        raise ValueError('GC/free counters no longer form the expected four-byte block')
    commands=['logname '+quoted(directory/'monitor.log'),'log on',
              'undump '+quoted(snapshot),'delete',f'break exec ${STOP:04x}',
              'save '+quoted(directory/'initial-counters.prg')+
                f' 0 ${labels["gc_count"]:04x} ${labels["free_count"]+1:04x}',
              store(labels['rom_putchar'],[0x60]),
              'load '+quoted(directory/'setup.prg')+' 0',
              store(STUB,stub(labels,True)),'r sp=$ff',f'g ${STUB:04x}',
              'save '+quoted(directory/'setup-error.prg')+
                f' 0 ${labels["error_code"]:04x} ${labels["error_code"]:04x}',
              'save '+quoted(directory/'before.prg')+
                f' 0 ${labels["gc_count"]:04x} ${labels["free_count"]+1:04x}',
              'load '+quoted(directory/'source.prg')+' 0',
              store(STUB,stub(labels,True)), 'r sp=$ff',f'r pc=${STUB:04x}','r',
              'dump '+quoted(directory/'clock-before.vsf'),
              f'g ${STUB:04x}','r','dump '+quoted(directory/'clock-after.vsf'),
              'save '+quoted(directory/'after.prg')+
                f' 0 ${labels["gc_count"]:04x} ${labels["free_count"]+1:04x}',
              'save '+quoted(directory/'error.prg')+
                f' 0 ${labels["error_code"]:04x} ${labels["error_code"]:04x}',
              'save '+quoted(directory/'value.prg')+
                f' 0 ${labels["val"]:04x} ${labels["val"]+1:04x}',
              # Full bitmap plus palette. Native code is overwritten only after
              # all timed work/results are finished; the next case restores VSF.
              store(0xCF80,frame_stub()),'r sp=$ff','g $cf80',
              'save '+quoted(directory/'frame.prg')+' 0 $1000 $33ff','quit']
    script=directory/'benchmark.mon'
    script.write_text('\n'.join(commands)+'\n',encoding='ascii')
    (directory/'monitor.log').unlink(missing_ok=True)
    for name in ('setup-error.prg','initial-counters.prg','before.prg','after.prg','error.prg','value.prg','frame.prg',
                 'clock-before.vsf','clock-after.vsf'):
        (directory/name).unlink(missing_ok=True)
    status=run(options.vice,script,directory/'vice.log',options.timeout)
    log=(directory/'monitor.log').read_text(errors='replace')
    rows=[(int(pc,16),int(cycles)) for pc,cycles in
          re.findall(r'^\.;([0-9a-f]{4})[^\n]*?\s(\d+)\s*$',log,re.M|re.I)]
    if len(rows)!=2 or [pc for pc,_ in rows] != [STUB,STOP]:
        raise RuntimeError(f'Unexpected timing checkpoints: {rows}; see {directory}')
    def payload(name):return (directory/name).read_bytes()[2:]
    frame=payload('frame.prg')
    before=payload('before.prg');after=payload('after.prg');initial=payload('initial-counters.prg')
    error=payload('error.prg')[0]
    setup_error=payload('setup-error.prg')[0]
    value=int.from_bytes(payload('value.prg'),'little')
    bits=sum(byte.bit_count() for byte in frame[:8192])
    bitmap=bytes(frame[(y//8)*320+column*8+y%8]
                 for y in range(200) for column in range(40))
    (directory/'bitmap.pbm').write_bytes(b'P4\n320 200\n'+bitmap)
    clock_before=snapshot_cpu(directory/'clock-before.vsf')
    clock_after=snapshot_cpu(directory/'clock-after.vsf')
    cycles=clock_after['clock']-clock_before['clock']
    checks=dict(vice_exit_ok=status==0,setup_no_error=setup_error==0,
                workload_no_error=error==0,returned_true=value==labels['true_value'],
                full_frame_captured=len(frame)==FRAME_BYTES,positive_cycles=cycles>0,
                clock_snapshot_pcs_match=clock_before['pc']==STUB and clock_after['pc']==STOP,
                monitor_low32_matches=(clock_before['clock']&0xffffffff)==rows[0][1] and
                                      (clock_after['clock']&0xffffffff)==rows[1][1],
                expected_bitmap_activity=(bits>0)==case['expect_bitmap_nonzero'])
    result=dict(name=case['name'],cycles=cycles,
                clock64_before=clock_before['clock'],clock64_after=clock_after['clock'],
                monitor32_before=rows[0][1],monitor32_after=rows[1][1],
                clock_module=clock_before['module'],clock_module_version=clock_before['version'],
                source_sha256=sha(case['source'].encode('ascii')),
                setup_sha256=sha(case['setup'].encode('ascii')),
                framebuffer_sha256=sha(frame),bitmap_sha256=sha(frame[:8192]),
                palette_sha256=sha(frame[8192:]),bitmap_set_bits=bits,
                frame_file=str(directory/'frame.prg'),error=error,setup_error=setup_error,
                setup_explicit_gc=case.get('setup_explicit_gc',False),
                setup_garbage_collections=(int.from_bytes(before[:2],'little')-
                                           int.from_bytes(initial[:2],'little'))&65535,
                free_cells_at_restore=int.from_bytes(initial[2:4],'little'),
                garbage_collections=(int.from_bytes(after[:2],'little')-
                                     int.from_bytes(before[:2],'little'))&65535,
                free_cells_before=int.from_bytes(before[2:4],'little'),
                free_cells_after=int.from_bytes(after[2:4],'little'),checks=checks)
    if baseline is not None:
        compare_row(result,baseline[case['name']])
    result['passed']=all(checks.values())
    (directory/'result.json').write_text(json.dumps(result,indent=2)+'\n',encoding='utf-8')
    print(f'{"PASS" if result["passed"] else "FAIL"} {case["name"]}: {cycles:,} cycles'+
          (f'; {result["speedup"]:.3f}x' if baseline else ''),flush=True)
    return result


def main() -> int:
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--prg',type=Path)
    parser.add_argument('--labels',type=Path)
    parser.add_argument('--vice',type=Path,default=ROOT.parent/'GTK3VICE-3.10-win64/bin/x64sc.exe')
    parser.add_argument('--suite',type=Path,default=ROOT/'tests/plotting-benchmarks.json')
    parser.add_argument('--snapshot-from',type=Path)
    parser.add_argument('--compare',type=Path)
    parser.add_argument('--result-from',type=Path,
                        help='Compare a completed uint64 candidate report with --compare; no emulation rerun')
    parser.add_argument('--case',help='Regular expression selecting benchmark names')
    parser.add_argument('--work-dir',type=Path)
    parser.add_argument('--json',type=Path,required=True)
    parser.add_argument('--timeout',type=float,default=1800)
    parser.add_argument('--jobs',type=int,default=3,choices=range(1,7),
                        help='Independent VICE instances; cycle measurements do not use host duration')
    options=parser.parse_args()
    if options.result_from:
        if not options.compare:parser.error('--result-from requires --compare')
        return compare_saved(options.result_from,options.compare,options.json)
    if not options.prg or not options.labels or not options.work_dir:
        parser.error('Measurement requires --prg, --labels and --work-dir')
    options.work_dir=options.work_dir.resolve();options.work_dir.mkdir(parents=True,exist_ok=True)
    options.vice=options.vice.resolve()
    program=options.prg.read_bytes();digest=sha(program)
    labels=read_labels(options.labels)
    frozen=options.work_dir/'input.prg';frozen.write_bytes(program)
    (options.work_dir/'input.labels').write_bytes(options.labels.read_bytes())
    suite_data=options.suite.read_bytes()
    (options.work_dir/'suite.json').write_bytes(suite_data)
    cases=json.loads(suite_data.decode('utf-8-sig'))
    if len({c['name'] for c in cases})!=len(cases):parser.error('Duplicate benchmark names')
    if options.case:cases=[c for c in cases if re.search(options.case,c['name'])]
    if not cases:parser.error('No matching benchmark cases')
    if not all(c.get('setup_explicit_gc') and c['setup'].rstrip().endswith('(gc)') for c in cases):
        parser.error('Canonical benchmark setup must end with explicit untimed (gc)')
    if options.snapshot_from:
        snapshot=options.snapshot_from.resolve()/'initialized.vsf'
        stamp=snapshot.with_suffix('.sha256')
        if not snapshot.exists() or not stamp.exists() or stamp.read_text().strip()!=digest:
            parser.error('Initialized snapshot does not match frozen PRG')
    else:
        snapshot=initialize(options.vice,frozen,labels,options.work_dir,options.timeout)
    previous=None
    if options.compare:
        baseline=json.loads(options.compare.read_text(encoding='utf-8-sig'))
        if baseline['suite_sha256']!=sha(suite_data):parser.error('Baseline benchmark suite differs')
        if baseline['passed']!=baseline['total']:parser.error('Baseline includes failed measurements')
        previous={case['name']:case for case in baseline['tests']}
        if any(c['name'] not in previous for c in cases):parser.error('Baseline missing selected cases')
    started=time.monotonic()
    executor=ThreadPoolExecutor(max_workers=options.jobs)
    try:
        pending=[executor.submit(case_run,options,c,i,snapshot,labels,previous)
                 for i,c in enumerate(cases)]
        results=[future.result() for future in pending]
    except BaseException:
        with PROCESS_LOCK:
            for process in PROCESSES.values():
                if process.poll() is None:process.kill()
        raise
    finally:
        executor.shutdown(wait=True,cancel_futures=True)
    report=dict(program_sha256=digest,labels_sha256=sha(options.labels.read_bytes()),
                suite_sha256=sha(suite_data),snapshot_sha256=sha(snapshot.read_bytes()),
                engine='VICE x64sc / PAL 6510 cycles / 16 MiB REU',
                cycle_counter='VICE snapshot CPU module uint64 CLOCK; PCs and monitor low32 verified',
                timing_scope='Frozen workload source parsing/evaluation plus native cache flush, after explicit untimed setup collection; excludes setup, bootstrap, output, extraction and viewer wait.',
                untimed_setup_collection=True,
                physical_Ultimate_measured=False,native_flush_label=labels.get('gfx_cache_flush'),
                case_selector=options.case,
                passed=sum(r['passed'] for r in results),total=len(results),tests=results,
                host_seconds=round(time.monotonic()-started,3))
    if options.compare:
        add_comparison(report,baseline,options.compare)
    options.json.parent.mkdir(parents=True,exist_ok=True)
    options.json.write_text(json.dumps(report,indent=2)+'\n',encoding='utf-8')
    print(f'{report["passed"]}/{report["total"]} benchmark cases passed; {options.json}',flush=True)
    return 0 if report['passed']==report['total'] else 1


if __name__=='__main__':sys.exit(main())
