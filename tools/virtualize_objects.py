"""Route explicit object-cell accesses through the native REU cache ABI."""
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
POINTERS = ['val','obj','arg1','arg2','tmp','tmp2','expr','env','args','proc',
            'ev1','ev2','ev3','ev4','ev5','ev6','rd_ptr','pr_ptr',
            'rt_work','rt_candidate','rt_object','rt_name','rt_symbol','rt_tail','rt_read',
            'pm_a','pm_b','pm_c','pm_d','pm_list','pm_tail','pm_root','pm_tmp']
RAW = {'src','strptr','vsp','rt_scan'}
pattern = re.compile(r'^(\s*)(lda|sta|cmp|adc|sbc|and|ora|eor)\s+\((\w+)\),y(\s*(?:;.*)?)$',re.I)
for name in sys.argv[1:]:
    path = ROOT / name
    result = []
    label = ''
    for line in path.read_text(encoding='utf-8').splitlines():
        match_label = re.match(r'^(\w+):',line)
        if match_label:
            label = match_label[1]
        match = pattern.match(line)
        if match:
            indent, op, pointer, comment = match.groups()
            raw = pointer in RAW or (name=='main.asm' and pointer!='val')
            raw |= name=='evaluator.asm' and label=='ev_syntax_loop'
            raw |= name=='printer.asm' and label=='pr_literal'
            raw |= name=='reader.asm' and label=='rd_char_name_compare'
            raw |= '; RAW' in comment
            if not raw:
                if pointer not in POINTERS:
                    raise SystemExit(f'Unclassified pointer {pointer} in {name}: {line}')
                line = f'{indent}#h{op.lower()} {pointer}{comment}'
        result.append(line)
    path.write_text('\n'.join(result)+'\n',encoding='utf-8')

if not (ROOT/'heap_access.inc').exists():
    lines = ['; Generated REU object access macros. Public registers/flags obey the replaced instruction.']
    for op in ('lda','sta'):
        lines += [f'h{op} .macro pointer']
        for i,pointer in enumerate(POINTERS):
            lines += [f'    {".if" if i==0 else ".elsif"} \\pointer == {pointer}',
                      f'        jsr heap_{"read" if op=="lda" else "write"}_{pointer}']
        lines += ['    .else','        .error "Unsupported REU pointer register"','    .endif','.endmacro']
    for op in ('cmp','adc','sbc','and','ora','eor'):
        lines += [f'h{op} .macro pointer','    sta heap_operand_a','    #hlda \\pointer',
                  '    sta heap_operand_b','    lda heap_operand_a',f'    {op} heap_operand_b','.endmacro']
    (ROOT/'heap_access.inc').write_text('\n'.join(lines)+'\n',encoding='utf-8')
    stubs = ['; Native entry stubs generated for the public/private pointer registers.']
    for pointer in POINTERS:
        for mode in ('read','write'):
            stubs += [f'heap_{mode}_{pointer}:','    php']
            if mode=='write':
                stubs += ['    sta heap_write_byte']
            stubs += [f'    lda {pointer}','    sta heap_request',f'    lda {pointer}+1',
                      '    sta heap_request+1',f'    jmp heap_{mode}_common']
    (ROOT/'heap_stubs.inc').write_text('\n'.join(stubs)+'\n',encoding='utf-8')
