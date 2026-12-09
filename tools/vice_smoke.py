"""Boot the real PRG under VICE with 16 MiB REU and collect monitor evidence."""
from pathlib import Path
import hashlib
import json
import subprocess
import sys
import time

from build_labels import read_labels

root = Path(__file__).resolve().parents[1]
vice = root.parent / "GTK3VICE-3.10-win64/bin/x64sc.exe"
labels = read_labels(root / "build/myscheme.labels")
build = root / "build"
def quoted(path):
    return '"' + str(path).replace('\\', '/') + '"'

reu_source = b'(reu-u8-set! 479 32767 42) (reu-u8-ref 479 32767)\0'
def word(value):
    return [value & 255, value >> 8]
stub = [0xA9, 0, 0x85, labels['src'], 0xA9, 0xF0, 0x85, labels['src'] + 1,
        0x20, *word(labels['run_source']), 0x4C, *word(labels['repl'])]
def store(address, values):
    return f'> ${address:04x} ' + ' '.join(f'${byte:02x}' for byte in values)

# Playback resumes after each execution breakpoint. These calls exercise ROM
# keyboard input, screen output, banking and IRQ workspace, absent in py65.
commands = [
    'logname ' + quoted(build / "vice-monitor.log"),
    'log on',
    'load ' + quoted(build / "myscheme.prg") + ' 0',
    f'break exec ${labels["getchar"]:04x}',
    f'g ${labels["start"]:04x}',
    'delete 1',
    '> $0277 $28 $2b $20 $32 $30 $20 $32 $32 $29 $0d',
    '> $00c6 $0a',
    f'break exec ${labels["repl"]:04x}',
    'g',
    f'm $c100 $c12f',
    store(0xF000, reu_source),
    store(0xCF00, stub),
    'g $cf00',
    f'm ${labels["error_code"]:04x} ${labels["error_code"]:04x}',
    'save ' + quoted(build / "vice-smoke-error.prg") + f' 0 ${labels["error_code"]:04x} ${labels["error_code"]:04x}',
    'save ' + quoted(build / "vice-screen.prg") + ' 0 $0400 $07e7',
    'screenshot ' + quoted(build / "vice-screen.png") + ' 2',
    'quit',
]
script = build / "vice-smoke.mon"
script.write_text('\n'.join(commands) + '\n', encoding='ascii')
for old_result in ('vice-screen.prg', 'vice-screen.png', 'vice-monitor.log', 'vice-smoke-error.prg'):
    (build / old_result).unlink(missing_ok=True)
args = [str(vice), '-default', '-console', '-warp', '-sounddev', 'dummy',
        '-reu', '-reusize', '16384', '-initbreak', 'ready',
        '-logfile', str(build / 'vice-smoke.log'),
        '-moncommands', str(script), '-limitcycles', '2000000000']
started = time.monotonic()
try:
    process = subprocess.Popen(args, cwd=root,
                               creationflags=getattr(subprocess, 'CREATE_NO_WINDOW', 0))
    while process.poll() is None:
        try:
            process.wait(timeout=15)
        except subprocess.TimeoutExpired:
            print(f'VICE ROM smoke check running ({time.monotonic()-started:.0f}s)', flush=True)
            if time.monotonic()-started > 300:
                process.kill()
                process.wait()
                raise
except subprocess.TimeoutExpired:
    sys.exit('VICE smoke check timed out; inspect build/vice-smoke.log')
screen = build / 'vice-screen.prg'
if not screen.exists():
    sys.exit('VICE did not reach the result breakpoint; inspect build/vice-smoke.log')
data = screen.read_bytes()[2:]
text = ''.join(chr((c & 0x3f) + 64) if (c & 0x3f) < 32 else chr(c & 0x7f) for c in data)
print('\n'.join(text[i:i+40].rstrip() for i in range(0, len(text), 40)))
if text.count('42') != 2:
    sys.exit('VICE screen did not contain both keyboard and REU answers of 42')
if (build / 'vice-smoke-error.prg').read_bytes()[2] != 0:
    sys.exit('Native REU evaluation signaled an error')
report = {'program_sha256': hashlib.sha256((build / 'myscheme.prg').read_bytes()).hexdigest(),
          'engine': 'VICE x64sc / actual C64 ROM / 16 MiB REU',
          'passed': 1, 'total': 1,
          'checks': ['full startup', 'ROM screen-editor keyboard input',
                     'evaluation', 'ROM screen output', 'public REU last byte $EFFFFF'],
          'seconds': round(time.monotonic()-started, 3)}
(build / 'vice-smoke-results.json').write_text(json.dumps(report, indent=2)+'\n', encoding='utf-8')
print('VICE boot, ROM keyboard input, evaluation, screen output and REU $efffff passed.')
