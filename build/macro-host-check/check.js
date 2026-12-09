const fs=require('fs'),B=require('./node_modules/biwascheme');
class Id{constructor(name,env){this.name=name;this.env=env}toString(){return '#<id>'}}
const env={parent:null,bindings:new Map()};
function name(x){while(x instanceof Id)x=x.name;return x}
function binding(e,x){for(let p=e;p;p=p.parent)if(p.bindings.has(x))return p.bindings.get(x);if(x instanceof Id)return binding(x.env,x.name);if(e===env&&B.isSymbol(x)&&(Object.hasOwn(B.TopEnv,x.name)||Object.hasOwn(B.CoreEnv,x.name))){const b=new B.Pair(x,B.TopEnv[x.name]??B.CoreEnv[x.name]);env.bindings.set(x,b);return b}return false}
B.define_libfunc('%identifier?',1,1,a=>B.isSymbol(a[0])||a[0]instanceof Id);
B.define_libfunc('%identifier-symbol',1,1,a=>name(a[0]));
B.define_libfunc('%identifier',2,2,a=>new Id(a[0],a[1]));
B.define_libfunc('%current-environment',0,0,a=>env);
B.define_libfunc('%binding',2,2,a=>binding(a[0],a[1]));
B.define_libfunc('%gensym',0,0,a=>B.gensym());
B.define_libfunc('%new-environment',1,1,a=>({parent:a[0]||null,bindings:new Map()}));
B.define_libfunc('%bind-in!',3,3,a=>{a[2].bindings.set(a[0],new B.Pair(a[0],a[1]));return B.undef});
B.define_libfunc('%alias-in!',3,3,a=>{a[2].bindings.set(a[0],a[1]);return B.undef});
function ev(s){let err,result;new B.Interpreter(e=>{err=e}).evaluate(s,r=>result=r);if(err)throw err;return result}
for(const n of ['library.scm','library_extra.scm','macros.scm','libraries.scm']){try{ev(fs.readFileSync('../../'+n,'utf8'));console.log('loaded',n)}catch(e){console.error('LOADERROR',n,e);process.exit(1)}}
const scenarios=[
 ['simple','(() ((_ x) (+ x 2)))','(m 40)','42'],
 ['ellipsis','(() ((_ x ...) (list x ...)))','(m 1 2 3)','(1 2 3)'],
 ['zero','(() ((_ x ...) (list x ...)))','(m)','()'],
 ['dotted',"(() ((_ a . xs) 'xs))",'(m 0 1 2 3)','(1 2 3)'],
 ['nonfinal','((end) ((_ x ... end y) (list (list x ...) y)))','(m 1 2 end 42)','((1 2) 42)'],
 ['nested','(() ((_ ((x ...) ...)) (list (list x ...) ...)))','(m ((1 2) () (3 4)))','((1 2) () (3 4))'],
 ['flat',"(() ((_ ((x ...) ...)) '(x ... ...)))",'(m ((1 2) () (3 4)))','(1 2 3 4)'],
 ['custom','(::: () ((_ x :::) (list x :::)))','(m 20 22)','(20 22)'],
 ['vector-pattern','(() ((_ #(x ...)) (list x ...)))','(m #(1 2 3))','(1 2 3)'],
 ['vector-template','(() ((_ x ...) #(x ...)))','(m 20 42)','#(20 42)'],
 ['literal-ellipsis','((...) ((_ x ...) 42))','(m 0 ...)','42'],
 ['dotted-repeat',"(() ((_ x ... . tail) (list '(x ...) 'tail)))",'(m 1 2 3)','((1 2 3) ())'],
 ['improper-repeat',"(() ((_ x ... . tail) (list '(x ...) 'tail)))",'(m 1 2 . 3)','((1 2) 3)'],
 ['suffix-dotted-repeat',"(() ((_ x ... last . tail) (list '(x ...) 'last 'tail)))",'(m 1 2 3)','((1 2) 3 ())']];
for(const[n,s,f,want]of scenarios){try{const ast=ev(`(%syntax->datum (%macro-expand '${s} '${f} (%current-environment) (%current-environment)))`),text=B.to_write(ast),got=B.to_write(ev(text));console.log(got===want?'PASS':'FAIL',n,'expanded',text,'actual',got)}catch(e){console.log('ERROR',n,String(e))}}
for(const[n,f,want]of [['case',"(case 2 ((1) 0) ((2 3) 42) (else -1))",'42'],['do',"(do ((i 0 (+ i 1))) ((= i 42) i))",'42'],['letrec*',"(letrec* ((a 20) (b (+ a 22))) b)",'42'],['values',"(let-values (((a b) (values 20 22))) (+ a b))",'42']]){try{const ast=ev(`(%syntax->datum (%derived-expand '${f} (%current-environment)))`),text=B.to_write(ast),got=B.to_write(ev(text));console.log(got===want?'PASS':'FAIL',n,'expanded',text,'actual',got)}catch(e){console.log('ERROR',n,String(e))}}
ev(`(define (%make-record-type name fields) (vector name fields))
(define (%make-record type fields) (cons type fields))
(define (%record? x type) (and (pair? x) (eq? (car x) type)))
(define (%record-ref x type i) (if (%record? x type) (list-ref (cdr x) i) (error "record type")))
(define (%record-set! x type i v) (if (%record? x type) (set-car! (list-tail (cdr x) i) v) (error "record type")))`);
const derived=new Set(['case','do','letrec*','define-values','let-values','let*-values','parameterize','guard','define-record-type','cond-expand']);
function expand(x){if(!B.isPair(x))return x;if(B.isSymbol(x.car)&&x.car.name==='quote')return x;if(B.isSymbol(x.car)&&derived.has(x.car.name)){x=ev(`(%syntax->datum (%derived-expand '${B.to_write(x)} (%current-environment)))`);return expand(x)}return new B.Pair(expand(x.car),expand(x.cdr))}
for(const c of JSON.parse(fs.readFileSync('../../tests/derived.json','utf8'))){if(/guard|parameter/.test(c.name))continue;try{const ast=ev(`'(begin ${c.source})`),text=B.to_write(expand(ast)),got=B.to_write(ev(text));console.log(got===c.expect?'HOSTPASS':'HOSTFAIL',c.name,got)}catch(e){console.log(c.error?'HOSTPASS':'HOSTERROR',c.name,String(e))}}
ev(`(define (make-parameter initial . converters)
 (let ((convert (if (null? converters) (lambda (x) x) (car converters))))
  (let ((value (convert initial)))
   (lambda args (if (null? args) value
    (if (eq? (car args) '%convert) (convert (cadr args))
     (if (eq? (car args) '%set) (set! value (cadr args)) (set! value (convert (car args))))))))))
(define (%parameter-convert p v) (p '%convert v))
(define (%parameter-set! p v) (p '%set v))`);
ev(`(define %host-append append) (define (append . xs) (if (null? xs) '() (apply %host-append xs)))`);
for(const c of JSON.parse(fs.readFileSync('../../tests/derived.json','utf8'))){if(!/parameter/.test(c.name))continue;try{const ast=ev(`'(begin ${c.source})`),text=B.to_write(expand(ast)),got=B.to_write(ev(text));console.log(got===c.expect?'HOSTPASS':'HOSTFAIL',c.name,got)}catch(e){console.log('HOSTERROR',c.name,String(e))}}
B.define_libfunc('%eval-in',2,2,a=>{const f=a[0],e=a[1];if(B.isPair(f)&&name(f.car).name==='define'){const n=f.cdr.car,v=f.cdr.cdr.car;e.bindings.set(n,new B.Pair(n,v));return B.undef}return false});
try{ev('(%register-builtins)');ev("(%library-define '((host basic) (export answer) (import (scheme base)) (begin (define answer 42))))");console.log('HOST LIBRARY RESULT',B.to_write(ev("(%import-set '(host basic))")))}catch(e){console.log('HOST LIBRARY ERROR',String(e))}
for(const s of ['(only (host basic) answer)','(except (host basic) answer)','(prefix (host basic) p:)','(rename (host basic) (answer result))','(prefix (only (host basic) answer) p:)']){try{console.log('HOST IMPORT',s,B.to_write(ev(`(%import-set '${s})`)))}catch(e){console.log('HOST IMPORT ERROR',s,String(e))}}
