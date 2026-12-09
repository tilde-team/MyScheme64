#!/usr/bin/env python3
"""Extract independent Chibi R7RS checks for a documented exact16/ASCII profile.

The upstream test source and its BSD copyright notice remain in
tests/vendor/chibi. This tool never consults interpreter results. It preserves
the original expected expressions and test bodies, retaining lexical contexts
and statically needed preceding definitions/side effects. Excluded checks and
their source lines are recorded in chibi-profile-audit.json.
"""
from __future__ import annotations

import argparse
from bisect import bisect_right
from collections import Counter
from dataclasses import dataclass, field
from decimal import Decimal, InvalidOperation
from fractions import Fraction
from functools import lru_cache
import hashlib
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]
TEST_HEADS = {'test', 'test-values', 'test-error', 'test-assert',
              'test-read-error', 'test-write-syntax', 'test-numeric-syntax',
              'test-precision'}
DEFINITION_HEADS = {'define', 'define-values', 'define-syntax', 'define-record-type'}
OMITTED = {
    'char': '''char-alphabetic? char-numeric? char-whitespace? char-upper-case?
      char-lower-case? digit-value char-upcase char-downcase char-foldcase
      char-ci=? char-ci<? char-ci>? char-ci<=? char-ci>=? string-ci=? string-ci<?
      string-ci>? string-ci<=? string-ci>=? string-upcase string-downcase string-foldcase''',
    'complex': 'angle imag-part magnitude make-polar make-rectangular real-part',
    'inexact': 'acos asin atan cos exp finite? infinite? log nan? sin sqrt tan',
    'lazy': 'delay delay-force force make-promise promise?',
    'case-lambda': 'case-lambda',
    'file': '''call-with-input-file call-with-output-file delete-file file-exists?
      open-binary-input-file open-binary-output-file open-input-file open-output-file
      with-input-from-file with-output-to-file''',
    'load': 'load',
    'process-context': 'command-line emergency-exit exit get-environment-variable get-environment-variables',
    'time': 'current-jiffy current-second jiffies-per-second',
    'r5rs': 'scheme-report-environment null-environment exact->inexact inexact->exact',
    'cxr': '''caaaar caaadr caaar caadar caaddr caadr cadaar cadadr cadar caddar
      cadddr caddr cdaaar cdaadr cdaar cdadar cdaddr cdadr cddaar cddadr cddar
      cdddar cddddr cdddr''',
}
OPTIONAL_NAME = {name: library for library, names in OMITTED.items() for name in names.split()}
# The fixed export set from R7RS-small Appendix A, not from this interpreter.
BASE_EXPORTS = set('''* + - ... / < <= = => > >= _ abs and append apply assoc assq assv
begin binary-port? boolean=? boolean? bytevector bytevector-append bytevector-copy
bytevector-copy! bytevector-length bytevector-u8-ref bytevector-u8-set! bytevector?
caar cadr call-with-current-continuation call-with-port call-with-values call/cc
car case cdar cddr cdr ceiling char->integer char-ready? char<=? char<? char=?
char>=? char>? char? close-input-port close-output-port close-port complex?
cond cond-expand cons current-error-port current-input-port current-output-port
define define-record-type define-syntax define-values denominator do dynamic-wind
else eof-object eof-object? eq? equal? eqv? error error-object-irritants
error-object-message error-object? even? exact exact-integer-sqrt exact-integer?
exact? expt features file-error? floor floor-quotient floor-remainder floor/
flush-output-port for-each gcd get-output-bytevector get-output-string guard if
include include-ci inexact inexact? input-port-open? input-port? integer->char
integer? lambda lcm length let let* let*-values let-syntax let-values letrec
letrec* letrec-syntax list list->string list->vector list-copy list-ref list-set!
list-tail list? make-bytevector make-list make-parameter make-string make-vector
map max member memq memv min modulo negative? newline not null? number->string
number? numerator odd? open-input-bytevector open-input-string open-output-bytevector
open-output-string or output-port-open? output-port? pair? parameterize peek-char
peek-u8 port? positive? procedure? quasiquote quote quotient raise raise-continuable
rational? rationalize read-bytevector read-bytevector! read-char read-error?
read-line read-string read-u8 real? remainder reverse round set! set-car! set-cdr!
square string string->list string->number string->symbol string->utf8 string->vector
string-append string-copy string-copy! string-fill! string-for-each string-length
string-map string-ref string-set! string<=? string<? string=? string>=? string>?
string? substring symbol->string symbol=? symbol? syntax-error syntax-rules
textual-port? truncate truncate-quotient truncate-remainder truncate/ u8-ready?
unless unquote unquote-splicing utf8->string values vector vector->list
vector->string vector-append vector-copy vector-copy! vector-fill! vector-for-each
vector-length vector-map vector-ref vector-set! vector? when with-exception-handler
write-bytevector write-char write-string write-u8 zero?'''.split())


@dataclass
class Node:
    kind: str
    start: int
    end: int
    value: str = ''
    children: list['Node'] = field(default_factory=list)


class Reader:
    """A source-preserving Scheme datum reader, independent of MyScheme64."""
    def __init__(self, text: str):
        self.text = text
        self.i = 0
        self.newlines = [-1] + [i for i, c in enumerate(text) if c == '\n']

    def line(self, node: Node) -> int:
        return bisect_right(self.newlines, node.start)

    def raw(self, node: Node) -> str:
        return self.text[node.start:node.end]

    def skip(self):
        s = self.text
        while self.i < len(s):
            if s[self.i].isspace():
                self.i += 1
            elif s[self.i] == ';':
                at = s.find('\n', self.i)
                self.i = len(s) if at < 0 else at + 1
            elif s.startswith('#|', self.i):
                self.i += 2
                depth = 1
                while depth:
                    if self.i >= len(s):
                        raise ValueError('Unterminated block comment')
                    if s.startswith('#|', self.i): depth += 1; self.i += 2
                    elif s.startswith('|#', self.i): depth -= 1; self.i += 2
                    else: self.i += 1
            elif s.startswith('#;', self.i):
                self.i += 2
                self.read()
            else:
                break

    def read(self) -> Node:
        self.skip()
        s = self.text
        a = self.i
        if a >= len(s): raise EOFError
        c = s[self.i]
        if c in "'`,":
            self.i += 1
            prefix = c
            if c == ',' and self.i < len(s) and s[self.i] == '@':
                prefix += '@'; self.i += 1
            child = self.read()
            return Node('prefix', a, child.end, prefix, [child])
        label = re.match(r'#\d+=', s[a:])
        if label:
            self.i += len(label[0]); child = self.read()
            return Node('prefix', a, child.end, label[0], [child])
        opening = re.match(r'#(?:u8)?\(', s[a:], re.I)
        if c == '(' or opening:
            self.i += len(opening[0]) if opening else 1
            kind = 'vector' if opening else 'list'
            children = []
            while True:
                self.skip()
                if self.i >= len(s): raise ValueError(f'Unclosed list at line {self.line(Node("", a, a))}')
                if s[self.i] == ')': self.i += 1; break
                children.append(self.read())
            return Node(kind, a, self.i, opening[0] if opening else '', children)
        if c == ')': raise ValueError(f'Unexpected close at {a}')
        if c in '"|':
            close = c
            self.i += 1
            while self.i < len(s):
                x = s[self.i]; self.i += 1
                if x == '\\': self.i += 1
                elif x == close: break
            else: raise ValueError(f'Unclosed string/identifier at {a}')
            return Node('string' if c == '"' else 'identifier', a, self.i, s[a:self.i])
        if s.startswith('#\\', a):
            self.i += 2
            if self.i < len(s): self.i += 1
            while self.i < len(s) and not s[self.i].isspace() and s[self.i] not in '()': self.i += 1
            return Node('char', a, self.i, s[a:self.i])
        while self.i < len(s) and not s[self.i].isspace() and s[self.i] not in '();\'`",': self.i += 1
        if self.i == a: raise ValueError(f'Unknown token at {a}')
        return Node('atom', a, self.i, s[a:self.i])

    def all(self):
        out = []
        while True:
            self.skip()
            if self.i >= len(self.text): return out
            out.append(self.read())


def head(n: Node) -> str:
    return n.children[0].value if n.kind == 'list' and n.children and n.children[0].kind == 'atom' else ''


def identifier(n: Node) -> bool:
    if n.kind == 'identifier': return True
    if n.kind != 'atom' or not n.value or n.value == '.': return False
    return not (n.value[0].isdigit() or n.value[0]=='#' or
                re.match(r'^[+-]?(?:\d|\.\d)', n.value))


def symbols(n: Node) -> set[str]:
    if n.kind in ('atom', 'identifier'):
        return {n.value} if n.value != '.' else set()
    return set().union(*(symbols(x) for x in n.children)) if n.children else set()


def definitions(n: Node) -> set[str]:
    h = head(n)
    ch = n.children
    if h in ('define', 'define-syntax') and len(ch) > 1:
        return {ch[1].children[0].value if ch[1].kind == 'list' else ch[1].value}
    if h == 'define-values' and len(ch) > 1: return symbols(ch[1])
    if h == 'define-record-type' and len(ch) > 3:
        names = {ch[1].value, ch[2].children[0].value, ch[3].value}
        for f in ch[4:]: names.update(x.value for x in f.children[1:])
        return names
    if h == 'begin': return set().union(*(definitions(x) for x in ch[1:])) if len(ch) > 1 else set()
    return set()


def body_refs(nodes: list[Node], bound: set[str], assignments=False) -> set[str]:
    local = bound | set().union(*(definitions(x) for x in nodes)) if nodes else bound
    return set().union(*(refs(x, local, assignments) for x in nodes)) if nodes else set()


def refs(n: Node, bound=frozenset(), assignments=False) -> set[str]:
    if n.kind in ('atom', 'identifier'):
        return set() if assignments or n.value in bound or not identifier(n) else {n.value}
    if n.kind in ('string', 'char'): return set()
    if n.kind == 'prefix':
        if n.value == "'": return set()
        if n.value == '`':
            def unquotes(x):
                if x.kind == 'prefix' and x.value in (',', ',@'): return refs(x.children[0], bound, assignments)
                return set().union(*(unquotes(c) for c in x.children)) if x.children else set()
            return unquotes(n.children[0])
        return refs(n.children[0], bound, assignments)
    if n.kind == 'vector': return set()  # a literal datum
    h = head(n); ch = n.children
    if h == 'quote': return set()
    if h in ('define', 'define-syntax') and len(ch) > 2:
        target = ch[1]
        if target.kind == 'list':
            return body_refs(ch[2:], set(bound) | symbols(target), assignments)
        return refs(ch[2], set(bound) | {target.value}, assignments)
    if h == 'define-record-type': return set()
    if h == 'define-values': return refs(ch[2], bound, assignments)
    if h == 'lambda' and len(ch) > 2:
        return body_refs(ch[2:], set(bound) | symbols(ch[1]), assignments)
    if h in ('let', 'let*', 'letrec', 'letrec*', 'let-values', 'let*-values', 'let-syntax', 'letrec-syntax'):
        k = 2 if len(ch) > 2 and ch[1].kind == 'atom' else 1
        bindings = ch[k].children
        names = set().union(*(symbols(b.children[0]) for b in bindings)) if bindings else set()
        here = set(bound)
        if h in ('letrec', 'letrec*', 'letrec-syntax'): here |= names
        result = set()
        for b in bindings:
            if len(b.children) > 1: result |= refs(b.children[1], here, assignments)
            if h in ('let*', 'let*-values'): here |= symbols(b.children[0])
        if k == 2: names.add(ch[1].value)
        return result | body_refs(ch[k+1:], set(bound) | names, assignments)
    if h == 'syntax-rules':
        k = 2 if len(ch) > 1 and ch[1].kind == 'atom' else 1
        literal = symbols(ch[k]); ellipsis = ch[1].value if k == 2 else '...'
        out = set()
        for rule in ch[k+1:]:
            if len(rule.children) != 2: continue
            pattern, template = rule.children
            variables = symbols(pattern) - literal - {'_', ellipsis}
            out |= refs(template, set(bound) | variables, assignments)
        return out
    if h == 'set!' and len(ch) > 2:
        result = refs(ch[2], bound, assignments)
        if assignments and ch[1].value not in bound: result.add(ch[1].value)
        return result
    if h == 'begin': return body_refs(ch[1:], set(bound), assignments)
    return set().union(*(refs(x, bound, assignments) for x in ch)) if ch else set()


def checks(n: Node) -> list[Node]:
    h = head(n)
    if h in TEST_HEADS: return [n]
    if h in DEFINITION_HEADS or h in ('quote', 'syntax-rules') or n.kind == 'prefix': return []
    return [x for child in n.children for x in checks(child)]


def numeric_reason(atom: str) -> str | None:
    s = atom.lower()
    if s in ('+inf.0', '-inf.0', '+nan.0', '-nan.0'):
        return 'non-finite/inexact number outside exact-integer profile'
    exact = None; base = 10
    while s.startswith('#') and len(s) >= 2:
        p, s = s[1], s[2:]
        if p == 'i': exact = False
        elif p == 'e': exact = True
        elif p in 'bodx': base = {'b': 2, 'o': 8, 'd': 10, 'x': 16}[p]
    if s in ('+inf.0', '-inf.0', '+nan.0', '-nan.0'):
        return 'non-finite/inexact number outside exact-integer profile'
    if s in ('+i', '-i'): return 'complex numeric notation outside exact-integer profile'
    if not (re.match(r'^[+-]?(?:\d|\.\d)', s) or
            (base == 16 and re.match(r'^[+-]?[a-f]', s))): return None
    if exact is False: return 'inexact number outside exact-integer profile'
    if '@' in s: return 'polar numeric notation outside exact-integer profile'
    if s.endswith('i'):
        return 'complex numeric notation outside exact-integer profile'
    try:
        if base != 10:
            if '/' in s:
                a, b = s.split('/'); number = Fraction(int(a, base), int(b, base))
            else: number = Fraction(int(s, base))
        elif '/' in s: number = Fraction(s)
        elif any(c in s for c in '.esfdl'):
            if exact is not True: return 'inexact number outside exact-integer profile'
            number = Fraction(Decimal(re.sub('[sfdl]', 'e', s)))
        else: number = Fraction(int(s))
    except (ValueError, ZeroDivisionError, InvalidOperation): return None
    if number.denominator != 1: return 'non-integral rational outside exact-integer profile'
    if not -32768 <= number.numerator <= 32767: return 'exact integer outside signed16 range'
    return None


def profile_reasons(nodes: list[Node]) -> list[str]:
    reasons = set()
    all_refs = set().union(*(refs(n) for n in nodes))
    for name in all_refs:
        if name in OPTIONAL_NAME: reasons.add(f'optional (scheme {OPTIONAL_NAME[name]}) omitted: {name}')
    def number(n):
        if n.kind == 'atom':
            s = n.value.lower(); base = 10
            exact = None
            while s.startswith('#') and len(s) >= 2:
                p, s = s[1], s[2:]
                if p == 'i': return None
                if p == 'e': exact = True
                elif p in 'bodx': base = {'b':2,'o':8,'d':10,'x':16}[p]
            try:
                if base != 10:
                    if '/' in s:
                        a,b=s.split('/'); return Fraction(int(a,base),int(b,base))
                    return Fraction(int(s,base))
                if any(c in s for c in '.esfdl'):
                    return Fraction(Decimal(re.sub('[sfdl]','e',s))) if exact else None
                return Fraction(s)
            except (ValueError, ZeroDivisionError, InvalidOperation): return None
        h = head(n)
        if h not in ('+', '-', '*', '/', 'expt'): return None
        values = [number(x) for x in n.children[1:]]
        if any(x is None for x in values): return None
        try:
            if h == '+': return sum(values,Fraction(0))
            if h == '*':
                total=Fraction(1)
                for x in values: total*=x
                return total
            if h == '-':
                if not values:return None
                if len(values)==1:return -values[0]
                return values[0]-sum(values[1:],Fraction(0))
            if h == '/':
                if not values:return None
                total=values[0] if len(values)>1 else Fraction(1)
                for x in (values[1:] if len(values)>1 else values):total/=x
                return total
            if len(values)==2 and values[1].denominator==1 and abs(values[1])<=4096:
                return values[0]**int(values[1])
        except (ZeroDivisionError, ValueError, OverflowError): pass
        return None

    def visit(n, quoted=False):
        if any(ord(c) > 127 for c in n.value): reasons.add('non-ASCII character/identifier outside character repertoire')
        if n.kind == 'atom':
            why = numeric_reason(n.value)
            if why: reasons.add(why)
        if n.kind in ('char', 'string', 'identifier'):
            for match in re.finditer(r'\\+x([0-9a-f]+)', n.value, re.I):
                if int(match[1], 16) > 127: reasons.add('character escape outside ASCII repertoire')
        if n.kind == 'char' and n.value.lower().startswith('#\\x'):
            try:
                if int(n.value[3:], 16) > 127: reasons.add('character escape outside ASCII repertoire')
            except ValueError: pass
        if not quoted:
            value=number(n) if n.kind=='list' else None
            if value is not None:
                if value.denominator!=1:reasons.add('constant arithmetic produces a non-integral rational')
                elif not -32768<=value.numerator<=32767:reasons.add('constant arithmetic exceeds signed16 range')
            if head(n)=='inexact':reasons.add('inexact conversion outside exact-integer profile')
            if head(n) == 'integer->char' and len(n.children) == 2:
                value=number(n.children[1])
                if value is not None and value>127:reasons.add('character construction outside ASCII repertoire')
        if head(n) == 'scheme' and len(n.children) > 1:
            name = n.children[1].value
            if name in OMITTED: reasons.add(f'optional (scheme {name}) omitted')
        child_quoted = quoted or n.kind=='vector' or (n.kind=='prefix' and n.value=="'") or head(n)=='quote'
        for child in n.children: visit(child,child_quoted)
    for n in nodes: visit(n)
    return sorted(reasons)


@dataclass
class Event:
    node: Node
    index: int
    section: str
    defines: set[str]
    reads: set[str]
    writes: set[str]
    function: bool
    tests: list[Node]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--input', type=Path, default=ROOT/'tests/vendor/chibi/r7rs-tests.scm')
    parser.add_argument('--output', type=Path, default=ROOT/'tests/chibi-profile.json')
    parser.add_argument('--audit', type=Path, default=ROOT/'tests/chibi-profile-audit.json')
    args = parser.parse_args()
    source = args.input.read_text(encoding='utf-8')
    reader = Reader(source); forms = reader.all(); events = []; section = 'R7RS'; macro_names = set()
    for n in forms:
        h = head(n)
        if h == 'test-begin':
            section = n.children[1].value[1:-1] if len(n.children) > 1 else section
            continue
        if h in ('import', 'test-end'): continue
        defined = definitions(n)
        function = h == 'define-syntax' or (h == 'define' and len(n.children) > 2 and
                   (n.children[1].kind == 'list' or head(n.children[2]) == 'lambda'))
        if h in macro_names and h not in TEST_HEADS:
            defined |= {x.value for x in n.children[1:] if identifier(x)}
        if h == 'define-syntax': macro_names |= defined
        events.append(Event(n, len(events), section, defined, refs(n), refs(n, assignments=True), function, checks(n)))

    definitions_by_name = {}
    for event in events:
        for name in event.defines:
            definitions_by_name.setdefault(name, []).append(event.index)

    @lru_cache(None)
    def last_definition(name, before):
        candidates = definitions_by_name.get(name, [])
        k = bisect_right(candidates, before-1)-1
        return events[candidates[k]] if k >= 0 else None

    def effects(e, before, seen=None):
        seen = set() if seen is None else seen
        if e.index in seen: return set()
        seen.add(e.index); result = set(e.writes)
        for name in e.reads:
            d = last_definition(name, before)
            if d and d.function: result |= effects(d, before, seen)
        return result

    @lru_cache(None)
    def event_effects(index, before):
        return frozenset(effects(events[index], before))

    writers_by_name = {}
    for event in events:
        # Defining a function does not execute its body. Its side effects are
        # instead attributed to preceding test/setup calls of that function.
        writes = event.defines | (set() if head(event.node) in DEFINITION_HEADS else set(event_effects(event.index, event.index)))
        for name in writes:
            writers_by_name.setdefault(name, []).append(event.index)

    def dependencies(target):
        selected = set(); expanded = set()
        def require(name, before, definition_only=False):
            if name in TEST_HEADS:return
            candidates = (definitions_by_name if definition_only else writers_by_name).get(name, [])
            k = bisect_right(candidates, before-1)-1
            if k < 0: return
            event = events[candidates[k]]; key = (event.index, before)
            if key in expanded: return
            expanded.add(key); selected.add(event.index)
            at = before if event.function else event.index
            for dep in event.reads - event.defines: require(dep, at)
            for dep in event.writes - event.reads - event.defines: require(dep, event.index, True)
        for dep in target.reads-TEST_HEADS: require(dep, target.index)
        for dep in target.writes - target.reads: require(dep, target.index, True)
        return [events[i] for i in sorted(selected) if i != target.index]

    def check_expression(n):
        h = head(n); ch = n.children[1:]; raw = reader.raw
        if h == 'test':
            expected, expr = ch[-2:]
            return f'(equal? {raw(expected)} {raw(expr)})', raw(expr), [raw(expected)]
        if h == 'test-values':
            expected, expr = ch[-2:]
            return ('(equal? (call-with-values (lambda () '+raw(expected)+') list) '
                    '(call-with-values (lambda () '+raw(expr)+') list))'), raw(expr), [raw(expected)]
        if h in ('test-error', 'test-read-error'):
            expr = raw(ch[-1]) if h == 'test-error' else '(read (open-input-string '+raw(ch[-1])+'))'
            return f'(guard (%chibi-exn (else #t)) {expr} #f)', f'(guard (%chibi-exn (else #t)) {expr} #f)', ['an exception']
        if h == 'test-assert':
            expr = raw(ch[-1]); return f'(if {expr} #t #f)', expr, ['a true value']
        if h == 'test-write-syntax':
            expected, expr = ch
            actual = '(let ((%chibi-out (open-output-string))) (write '+raw(expr)+' %chibi-out) (get-output-string %chibi-out))'
            return '(equal? '+raw(expected)+' '+actual+')', actual, [raw(expected)]
        if h == 'test-numeric-syntax':
            text, expected, *alternatives = ch
            accepted = '(list '+' '.join(raw(x) for x in [text, *alternatives])+')'
            code = ('(let* ((%chibi-z (read (open-input-string '+raw(text)+'))) '
                    '(%chibi-out (open-output-string)) '
                    '(%chibi-repr (begin (write %chibi-z %chibi-out) (get-output-string %chibi-out)))) '
                    '(and (equal? '+raw(expected)+' (values %chibi-z)) '
                    '(if (member %chibi-repr '+accepted+') #t #f)))')
            return code, code, [raw(expected), 'written representation in '+accepted]
        raise ValueError('Unhandled test helper '+h)

    def transform(n, flag=None):
        if head(n) in TEST_HEADS:
            if head(n) == 'test-precision': return '(begin)'
            expr, setup, _ = check_expression(n)
            return f'(if {expr} #t (set! {flag} #f))' if flag else setup
        if head(n) in DEFINITION_HEADS or n.kind == 'prefix': return reader.raw(n)
        out = reader.raw(n)
        for child in reversed(n.children):
            out = out[:child.start-n.start]+transform(child, flag)+out[child.end-n.start:]
        return out

    cases = []; audit = []; category = Counter()
    for event in events:
        if not event.tests: continue
        setup = dependencies(event)
        why = profile_reasons([e.node for e in setup] + [event.node])
        if any(head(n) == 'test-precision' for n in event.tests):
            why.append('inexact round-trip precision helper outside exact-integer profile')
        line = reader.line(event.node); name = f'chibi-L{line:04d}'
        flag = f'%chibi-ok-L{line}'
        source_case = '\n'.join(transform(e.node) for e in setup)
        if source_case: source_case += '\n'
        source_case += f'(let (({flag} #t)) {transform(event.node, flag)} {flag})'
        if len(source_case.encode('ascii', errors='replace')) > 4095:
            why.append('test harness source buffer exceeds 4095 bytes; coverage gap, not a profile waiver')
        record = {
            'case': name, 'section': event.section,
            'upstream_lines': [reader.line(n) for n in event.tests],
            'upstream_spans': [{'line': reader.line(n), 'end_line': reader.line(Node('',n.end-1,n.end))}
                               for n in event.tests],
            'upstream_helpers': [{'name':head(n), 'definition_line':reader.line(d.node)}
                                 for n in event.tests
                                 if (d:=last_definition(head(n),event.index)) is not None],
            'setup_lines': [reader.line(e.node) for e in setup],
            'expected_expressions': [x for n in event.tests if head(n) != 'test-precision' for x in check_expression(n)[2]],
            'status': 'profile-skipped' if why else 'included', 'reasons': sorted(set(why)),
        }
        audit.append(record)
        if why:
            for reason in set(why): category[reason] += 1
            continue
        cases.append({'name': name, 'source': source_case, 'expect': '#t',
                      'max_steps': 500_000_000, 'upstream': 'chibi/r7rs-tests.scm',
                      'upstream_lines': record['upstream_lines'], 'section': event.section,
                      'expected_expressions': record['expected_expressions'], 'setup_lines': record['setup_lines']})
    args.output.write_text(json.dumps(cases, indent=2, ensure_ascii=True)+'\n', encoding='utf-8')
    report = {
        'upstream': 'https://github.com/ashinn/chibi-scheme/blob/master/tests/r7rs-tests.scm',
        'upstream_sha256': hashlib.sha256(args.input.read_bytes()).hexdigest(),
        'license': 'BSD-3-Clause; retain tests/vendor/chibi/COPYING and the unmodified upstream source',
        'copyright': 'Copyright (c) 2009-2021 Alex Shinn. All rights reserved.',
        'profile': {'integer_range': [-32768, 32767], 'characters': 'ASCII',
                    'libraries': ['scheme base', 'scheme read', 'scheme write', 'scheme eval', 'scheme repl'],
                    'optional_libraries_omitted': sorted(OMITTED)},
        'policy': 'Static source/profile classification only. Interpreter pass/fail results are never used by this extractor.',
        'groups': len(audit), 'included_groups': len(cases),
        'included_assertion_sites': sum(len(x['upstream_lines']) for x in audit if x['status'] == 'included'),
        'assertion_sites_note': 'Counts source-level test/helper invocation sites. Numeric-syntax helpers compare both the value and its written representation; loops can execute an assertion site more than once.',
        'profile_skipped_groups': len(audit)-len(cases), 'skip_reasons': dict(sorted(category.items())),
        'base_exports_source': 'https://standards.scheme.org/corrected-r7rs/r7rs-Z-H-10.html',
        'base_export_count': len(BASE_EXPORTS),
        'base_export_mentions_note': 'Source mentions are a coverage aid, not proof that every operation or semantic rule is tested.',
        'checks': audit,
    }
    mentions=set()
    for case in cases:
        for form in Reader(case['source']).all():mentions |= symbols(form)&BASE_EXPORTS
    report['included_base_export_mentions']=sorted(mentions)
    report['base_exports_without_source_mentions']=sorted(BASE_EXPORTS-mentions)
    args.audit.write_text(json.dumps(report, indent=2, ensure_ascii=True)+'\n', encoding='utf-8')
    print(f'{len(cases)}/{len(audit)} upstream groups included; {report["included_assertion_sites"]} assertion sites')
    print(f'Audit: {args.audit}')


if __name__ == '__main__':
    main()
