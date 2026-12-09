; The clock runs independently of the KERNAL IRQ jiffy counter.
; Sample before invoking the thunk and before any timing-report output.
(define (time-call thunk)
  (let ((start (%time-sample)))
    (call-with-values thunk
      (lambda results
        (let ((elapsed (- (%time-sample) start)))
          (display "Elapsed: ")
          (display (number->decimal-string elapsed))
          (display " s")
          (newline))
        (apply values results)))))
(define-syntax time
  (syntax-rules ()
    ((_ expression) (time-call (lambda () expression)))))
(define %time-exports '(time time-call set-current-second! clock-set?))
