from pathlib import Path
import hashlib,json,subprocess,sys,time
sys.path.insert(0,str(Path('tools').resolve()))
from build_labels import read_labels
from vice_tests import run_vice,quoted
root=Path.cwd(); build=root/'build'; work=build/'vice-basic-loader-interim';work.mkdir(exist_ok=True)
prg=(build/'myscheme.prg').read_bytes();digest=hashlib.sha256(prg).hexdigest()
program=work/('program-'+digest[:16]+'.prg');program.write_bytes(prg)
labels=read_labels(build/'myscheme.labels')
(work/'program.labels').write_bytes((build/'myscheme.labels').read_bytes())
commands=['logname '+quoted(work/'monitor.log'),'log on',f'break exec ${labels["start"]:04x}',f'break exec ${labels["getchar"]:04x}','g','r','m $0100 $01ff','m $0801 $0815','delete 1','g','r','save '+quoted(work/'error.prg')+f' 0 ${labels["error_code"]:04x} ${labels["error_code"]:04x}','save '+quoted(work/'screen.prg')+' 0 $0400 $07e7','screenshot '+quoted(work/'screen.png')+' 2','quit']
script=work/'loader.mon';script.write_text('\n'.join(commands)+'\n',encoding='ascii')
vice=root.parent/'GTK3VICE-3.10-win64/bin/x64sc.exe'
args=[str(vice),'-default','-console','-warp','-sounddev','dummy','-reu','-reusize','16384','-autostartprgmode','1','-autostart',str(program),'-initbreak','ready','-logfile',str(work/'vice.log'),'-moncommands',str(script),'-limitcycles','2000000000']
import os
startup=None
if os.name=='nt':
 startup=subprocess.STARTUPINFO();startup.dwFlags|=subprocess.STARTF_USESHOWWINDOW;startup.wShowWindow=subprocess.SW_HIDE
p=subprocess.Popen(args,cwd=root,startupinfo=startup,creationflags=getattr(subprocess,'CREATE_NO_WINDOW',0));start=time.monotonic()
while p.poll() is None:
 try:p.wait(timeout=15)
 except subprocess.TimeoutExpired:
  print('Actual BASIC autostart running',round(time.monotonic()-start),'seconds',flush=True)
  if time.monotonic()-start>360:p.kill();p.wait();raise
report={'program_sha256':digest,'engine':'VICE x64sc / actual BASIC autostart PRG mode 1 / 16 MiB REU','exit_code':p.returncode,'seconds':round(time.monotonic()-start,3),'first_entry':labels['start'],'first_keyboard_request':labels['getchar'],'checks':[]}
monitor=(work/'monitor.log').read_text(errors='replace') if (work/'monitor.log').exists() else ''
print(monitor[-2400:])
if (work/'screen.prg').exists():
 raw=(work/'screen.prg').read_bytes()[2:]
 text=''.join(chr((c&0x3f)+64) if (c&0x3f)<32 else chr(c&0x7f) for c in raw)
 print('\n'.join(text[i:i+40].rstrip() for i in range(0,len(text),40)))
 report['screen_text']=text
 report['error_code']=(work/'error.prg').read_bytes()[2]
 report['passed']=int(report['error_code']==0 and 'MYSCHEME64' in text.upper())
 report['checks']=['BASIC/autostart reaches SYS 2064 entry','complete native bootstrap reaches first keyboard request','unmodified ROM output renders banner and prompt']
else:report['passed']=0
report['total']=1
(work/'results.json').write_text(json.dumps(report,indent=2)+'\n')
print(json.dumps({k:v for k,v in report.items() if k!='screen_text'},indent=2))
sys.exit(0 if report['passed'] else 1)
