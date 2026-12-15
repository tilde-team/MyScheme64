; Counts are sampled before native/profile and public-report allocation.
; A full profile is (total used free collections type0 ... type34 unknown).
(define (%heap-types s)
  (map cons
    '(pairs exact-integers symbols strings booleans nulls primitives closures
      characters eof unspecified environments text-chunks continuations
      multiple-values parameters errors control-packets winders vectors
      bytevectors ports records record-types reserved-25 reserved-26
      reserved-27 reserved-28 reserved-29 syntax identifiers locations
      core-syntax inexact-reals unknown)
    (list-tail s 5)))
(define (heap-total-bytes) (* 8.0 (heap-total-cells)))
(define (heap-free-bytes) (* 8.0 (heap-free-cells)))
(define (heap-used-bytes) (* 8.0 (heap-used-cells)))
(define (heap-by-type) (%heap-types (%heap-profile)))
(define (heap-stats)
  (let ((s (%heap-profile)))
    (list (cons 'total-cells (car s))
          (cons 'used-cells (cadr s))
          (cons 'free-cells (caddr s))
          (cons 'total-bytes (* 8.0 (car s)))
          (cons 'used-bytes (* 8.0 (cadr s)))
          (cons 'free-bytes (* 8.0 (caddr s)))
          (cons 'cell-bytes 8)
          (cons 'collections (car (cdddr s)))
          (cons 'by-type (%heap-types s)))))
(define %heap-exports
  '(heap-stats heap-by-type heap-total-cells heap-free-cells heap-used-cells
    heap-total-bytes heap-free-bytes heap-used-bytes gc-count gc))
