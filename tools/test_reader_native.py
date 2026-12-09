"""Run the native reader/writer without evaluating the Scheme bootstrap."""
from pathlib import Path
import hashlib
import json
from test_scheme import Machine,read_labels
root=Path(__file__).resolve().parents[1]
p=root/'build'
labels=read_labels(p/'myscheme.labels')
program=(p/'myscheme.prg').read_bytes()
template=Machine(program,labels)
template.call('heap_init')
template.call('runtime_init',100_000_000)
template.call('lookup_cache_init')
template.call('ctl_init')
template.set_word(labels['vsp'],labels['STACK_BASE'])
template.call('rd_reset');template.call('pr_reset')
state={'memory':template.mem[:],'reu':bytes(template.reu),
       'registers':{n:getattr(template.cpu,n) for n in ('a','x','y','p','sp')}}
cases=json.loads((root/'tests/reader-extra.json').read_text())
passed=0
results=[]
for case in cases:
    m=Machine(program,labels,state)
    data=case['source'].encode('ascii')+b'\0'
    base=labels['TEST_BUFFER'];m.mem[base:base+len(data)]=data
    m.set_word(labels['src'],base)
    m.mem[labels['error_saved_sp']]=(m.cpu.sp-2)&255
    m.call('rd_read',30_000_000)
    error=m.mem[labels['error_code']]
    actual=''
    if not error:
        m.mem[labels['graph_shared']]=1
        m.call('pr_write',30_000_000)
        actual=m.decoded_output()
    good=bool(error) if case.get('error') else not error and actual==case['expect']
    passed+=good
    results.append(dict(name=case['name'], passed=good, actual=actual, error=error))
    print(('PASS' if good else 'FAIL'),case['name'],repr(actual),f'error={error}',flush=True)
print(f'{passed}/{len(cases)} native reader/writer tests passed')
(p/'reader-native-results.json').write_text(json.dumps(dict(
    program_sha256=hashlib.sha256(program).hexdigest(),
    engine='py65 NMOS 6502 / assembled reader and graph writer / modeled 16 MiB REU',
    passed=passed,total=len(cases),tests=results),indent=2)+'\n',encoding='utf-8')
raise SystemExit(passed!=len(cases))
