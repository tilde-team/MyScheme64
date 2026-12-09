; Shapes built on the native clipped raster and the inexact numeric library.
(define (%gfx-paint option)
  (if (and (or (null? option) (null? (cdr option)))
           (or (null? option) (and (exact-integer? (car option))
                                  (<= 0 (car option) 1))))
      (if (null? option) 1 (car option)) (error "graphics: paint must be 0 or 1")))
(define (draw-rectangle! x0 y0 x1 y1 . option)
  (let ((p (%gfx-paint option)))
    (draw-line! x0 y0 x1 y0 p) (draw-line! x1 y0 x1 y1 p)
    (draw-line! x1 y1 x0 y1 p) (draw-line! x0 y1 x0 y0 p)))
(define graphics-rectangle draw-rectangle!)
(define (%gfx-coordinate x)
  (exact (round (max -32768.0 (min 32767.0 x)))))
(define (%gfx-dot x y p)
  (let ((x (round x)) (y (round y)))
    (if (and (<= 0 x 319) (<= 0 y 199))
        (draw-point! (exact x) (exact y) p))))
(define (%gfx-axis-range c r size)
  (cons (exact (max 0 (min size (ceiling (- c r)))))
        (exact (max -1 (min (- size 1) (floor (+ c r)))))))
(define (%gfx-ellipse cx cy rx ry p fill)
  (if (not (and (exact-integer? cx) (exact-integer? cy)
                (exact-integer? rx) (exact-integer? ry) (>= rx 0) (>= ry 0)))
      (error "graphics: ellipse requires integer center and nonnegative radii"))
  (let ((cx (inexact cx)) (cy (inexact cy))
        (rx (inexact rx)) (ry (inexact ry)))
    (cond ((and (= rx 0) (= ry 0)) (%gfx-dot cx cy p))
          ((= rx 0) (draw-line! (%gfx-coordinate cx) (%gfx-coordinate (- cy ry))
                               (%gfx-coordinate cx) (%gfx-coordinate (+ cy ry)) p))
          ((= ry 0) (draw-line! (%gfx-coordinate (- cx rx)) (%gfx-coordinate cy)
                               (%gfx-coordinate (+ cx rx)) (%gfx-coordinate cy) p))
          (else
            (let ((rows (%gfx-axis-range cy ry 200))
                  (columns (%gfx-axis-range cx rx 320)))
              (let row ((y (car rows)))
                (if (<= y (cdr rows))
                    (let* ((q (/ (- y cy) ry))
                           (extent (* rx (sqrt (max 0.0 (- 1.0 (* q q))))))
                           (left (round (- cx extent))) (right (round (+ cx extent))))
                      (if fill
                          (if (and (<= left 319) (>= right 0))
                              (draw-line! (exact (max 0 left)) y
                                          (exact (min 319 right)) y p))
                          (begin (%gfx-dot left y p) (%gfx-dot right y p)))
                      (row (+ y 1)))))
              ; Sweep both axes: flat ellipses retain a connected outline,
              ; and filled ellipses include those same rounded boundary pixels.
              (let column ((x (car columns)))
                (if (<= x (cdr columns))
                    (let* ((q (/ (- x cx) rx))
                           (extent (* ry (sqrt (max 0.0 (- 1.0 (* q q))))))
                           (top (round (- cy extent))) (bottom (round (+ cy extent))))
                      (if fill
                          (if (and (<= top 199) (>= bottom 0))
                              (draw-line! x (exact (max 0 top))
                                          x (exact (min 199 bottom)) p))
                          (begin (%gfx-dot x top p) (%gfx-dot x bottom p)))
                      (column (+ x 1))))))))))
(define (draw-ellipse! cx cy rx ry . option)
  (%gfx-ellipse cx cy rx ry (%gfx-paint option) #f))
(define (fill-ellipse! cx cy rx ry . option)
  (%gfx-ellipse cx cy rx ry (%gfx-paint option) #t))
(define (draw-circle! cx cy radius . option)
  (%gfx-ellipse cx cy radius radius (%gfx-paint option) #f))
(define (fill-circle! cx cy radius . option)
  (%gfx-ellipse cx cy radius radius (%gfx-paint option) #t))
(define draw-oval! draw-ellipse!)
(define fill-oval! fill-ellipse!)
(define graphics-circle draw-circle!)
(define graphics-fill-circle fill-circle!)
(define graphics-ellipse draw-ellipse!)
(define graphics-fill-ellipse fill-ellipse!)
(define %graphics-exports
  '(graphics-on! graphics-off! graphics-open graphics-close graphics-show!
    graphics-clear! graphics-clear graphics-color! graphics-width graphics-height
    graphics-pixel draw-point! graphics-point draw-line! graphics-line
    draw-rectangle! graphics-rectangle fill-rectangle! graphics-fill-rectangle
    graphics-fill-triangle! fill-triangle!
    draw-circle! fill-circle! draw-ellipse! fill-ellipse! draw-oval! fill-oval!
    graphics-circle graphics-fill-circle graphics-ellipse graphics-fill-ellipse
    flood-fill! graphics-text! graphics-text turbo-supported? turbo! turbo-mode
    turbo-enable! ultimate-turbo-supported? ultimate-turbo!))
