from pathlib import Path
import sys,json,hashlib
base=Path(__file__).resolve().parent
root=base.parents[1]
sys.path.insert(0,str(root/'tools'))
from test_scheme import Machine,read_labels
program=(base/'myscheme.prg').read_bytes();labels=read_labels(base/'myscheme.labels');results=[]
for case in json.loads((root/'tests/numeric-read.json').read_text()):
 if not case['name'].startswith('read-'):continue
 m=Machine(program,labels);m.mem[1]=0x35
 for a in range(0x20,0xc0):m.mem[a]=0
 nil=labels['nil_value']
 for name in ['intern_head','global_env']:m.set_word(labels[name],nil)
 m.set_word(labels['vsp'],labels['STACK_BASE']);m.set_word(labels['free_head'],2)
 for i in range(1,513):
  nxt=2*(i+1) if i<512 else 0;address=0xfc0000+8*i;m.reu[address:address+8]=bytes([0,0,nxt&255,nxt>>8,0,0,0,0])
 source=case['source'].encode('ascii')+bytes([0]);addr=labels['TEST_BUFFER'];m.mem[addr:addr+len(source)]=source;m.set_word(labels['src'],addr);m.mem[labels['error_saved_sp']]=0xfd
 try:
  steps=m.call('rd_read',2000000);m.call('heap_flush',1000000);error=m.mem[labels['error_code']];row={'name':case['name'],'error':error,'instructions':steps}
  if case.get('error'):row['passed']=bool(error)
  else:
   handle=m.word(labels['val']);address=0xfc0000+handle*4;tag=m.reu[address];actual=int.from_bytes(m.reu[address+2:address+4],'little',signed=True);row.update(actual=actual,tag=tag,passed=(error==0 and tag==labels['T_INT'] and str(actual)==case['expect']))
 except Exception as e:row={'name':case['name'],'passed':False,'failure':str(e)}
 results.append(row);print(('PASS ' if row['passed'] else 'FAIL ')+case['name']+('' if row['passed'] else ': '+str(row)),flush=True)
report={'program_sha256':hashlib.sha256(program).hexdigest(),'passed':sum(x['passed'] for x in results),'total':len(results),'tests':results}
(base/'results.json').write_text(json.dumps(report,indent=2)+chr(10));print(report['passed'],'/',report['total']);raise SystemExit(0 if report['passed']==report['total'] else 1)
