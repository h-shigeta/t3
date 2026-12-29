#lang racket

(require racket/list
         racket/port
         racket/string)

(provide read-t3
         read-t3-syntax
         write-t3
         (struct-out exn:fail:t3))

(struct exn:fail:t3 exn:fail:read (code) #:transparent)

(define current-source (make-parameter #f))
(define current-line-text (make-parameter #f))

(define (fail-t3 code detail loc)
  (define normalized
    (srcloc (or (srcloc-source loc) (current-source))
            (srcloc-line loc)
            (srcloc-column loc)
            (srcloc-position loc)
            (srcloc-span loc)))
  (define text (current-line-text))
  (raise
   (exn:fail:t3
    (format "~a at ~a:~a:~a: ~a~a"
            code
            (or (srcloc-source normalized) "<input>")
            (or (srcloc-line normalized) "?")
            (or (srcloc-column normalized) "?")
            detail
            (if text (format "\n  ~a" text) ""))
    (current-continuation-marks)
    (list normalized)
    code)))

(define (port-location port [span 1])
  (define-values (line col pos) (port-next-location port))
  (srcloc (current-source) line col pos span))

(define (reader-error-location e port)
  (define locs (exn:fail:read-srclocs e))
  (if (pair? locs) (car locs) (port-location port)))

(define (reject-tab ch port src line col pos)
  (fail-t3 'E006 "TAB is not allowed between datums"
           (srcloc src line col pos 1)))

(define (reject-space ch port src line col pos)
  (fail-t3 'E003 "use an ASCII space between datums"
           (srcloc src line col pos 1)))

(define t3-readtable
  (apply make-readtable
         (make-readtable #f #\tab 'terminating-macro reject-tab)
         (append-map
          (lambda (n)
            (list (integer->char n) 'terminating-macro reject-space))
          (append '(10 11 12 13 133 160 5760)
                  (range 8192 8203)
                  '(8232 8233 8239 8287 12288)))))

(struct parsed-line (depth dot? datums loc end) #:transparent)

(define (leading-count s pred)
  (let loop ([i 0])
    (if (and (< i (string-length s)) (pred (string-ref s i)))
        (loop (add1 i))
        i)))

(define (line-port text loc)
  (define p (open-input-string text (current-source)))
  (port-count-lines! p)
  (set-port-next-location! p (srcloc-line loc)
                           (srcloc-column loc)
                           (srcloc-position loc))
  p)

(define (read-datums p syntax-mode?)
  (let loop ([rev '()] [first-loc #f] [end #f])
    (define before (port-location p))
    (define v
      (with-handlers
          ([exn:fail:t3? raise]
           [exn:fail:read:eof?
            (lambda (e)
              (fail-t3 'E005 (exn-message e)
                       (reader-error-location e p)))]
           [exn:fail:read?
            (lambda (e)
              (fail-t3 'E003 (exn-message e)
                       (reader-error-location e p)))])
        (if syntax-mode?
            (read-syntax (current-source) p)
            (read p))))
    (if (eof-object? v)
        (values (reverse rev) first-loc end)
        (let* ([start (if syntax-mode?
                          (or (syntax-position v)
                              (srcloc-position before))
                          (srcloc-position before))]
               [span (and syntax-mode? (syntax-span v))]
               [here (if syntax-mode?
                         (srcloc (syntax-source v)
                                 (syntax-line v)
                                 (syntax-column v)
                                 start span)
                         before)]
               [last (if (and start span)
                         (+ start span)
                         (srcloc-position (port-location p)))])
          (loop (cons v rev) (or first-loc here) last)))))

(define (parse-line text loc syntax-mode?)
  (define n (string-length text))
  (define whitespace (leading-count text char-whitespace?))
  (cond
    ;; Blank and ; comment-only lines never change the context.
    [(or (= whitespace n)
         (char=? (string-ref text whitespace) #\;))
     #f]
    [else
     (define depth (leading-count text (lambda (c) (char=? c #\tab))))
     (define p (line-port text loc))
     (for ([_ (in-range depth)]) (read-char p))
     (when (< depth whitespace)
       (fail-t3 'E002 "indentation must consist only of TAB characters"
                (port-location p)))
     (define start (port-location p))
     (define next
       (and (< (add1 depth) n) (string-ref text (add1 depth))))
     (define dot?
       (and (char=? (string-ref text depth) #\.)
            (or (not next) (char=? next #\space) (char=? next #\;))))
     (when (and (char=? (string-ref text depth) #\.)
                next (char=? next #\tab))
       (read-char p)
       (fail-t3 'E006 "dot must be followed by an ASCII space"
                (port-location p)))
     (when dot?
       (read-char p)
       (let skip-space ()
         (when (eqv? (peek-char p) #\space)
           (read-char p)
           (skip-space))))
     (define-values (datums first-loc end)
       (read-datums p syntax-mode?))
     (cond
       [(null? datums)
        (if dot?
            (fail-t3 'E003 "dot line requires at least one datum" start)
            #f)]
       [else
        (parsed-line depth dot? datums
                     (if dot? start first-loc)
                     end)])]))

(define (decode-line bytes loc)
  (define text
    (with-handlers ([exn:fail?
                     (lambda (_)
                       (fail-t3 'E003 "invalid UTF-8 input" loc))])
      (bytes->string/utf-8 bytes #f)))
  ;; read-bytes-line with 'linefeed leaves the CR of CRLF.
  (if (string-suffix? text "\r")
      (substring text 0 (sub1 (string-length text)))
      text))

(struct frame (depth loc end reversed) #:mutable)

(define (frame-add! f datums end)
  (for ([v (in-list datums)])
    (set-frame-reversed! f (cons v (frame-reversed f))))
  (when end
    (set-frame-end! f (max end (or (frame-end f) end)))))

(define (frame-value f syntax-mode?)
  (define datums (reverse (frame-reversed f)))
  (if syntax-mode?
      (let* ([loc (frame-loc f)]
             [start (srcloc-position loc)]
             [end (frame-end f)]
             [span (and start end (- end start))])
        (datum->syntax
         #f datums
         (srcloc (srcloc-source loc)
                 (srcloc-line loc)
                 (srcloc-column loc)
                 start span)))
      datums))

(define (read-forest in source syntax-mode?)
  (call-with-default-reading-parameterization
   (lambda () (read-forest/default in source syntax-mode?))))

(define (read-forest/default in source syntax-mode?)
  (port-count-lines! in)
  (parameterize ([current-source source]
                 [current-readtable t3-readtable]
                 [read-accept-reader #f]
                 [read-accept-lang #f]
                 [read-accept-compiled #f]
                 [read-accept-graph #t]
                 [read-syntax-accept-graph #f]
                 [read-case-sensitive #t]
                 [read-accept-bar-quote #t]
                 [read-square-bracket-as-paren #t]
                 [read-curly-brace-as-paren #t])
    (define root (frame -1 #f #f '()))
    (define stack (list root))
    (define seen-normal? #f)

    (define (close-top!)
      (define f (car stack))
      (set! stack (cdr stack))
      (frame-add! (car stack)
                  (list (frame-value f syntax-mode?))
                  (frame-end f)))

    (define (insert! p)
      (define d (parsed-line-depth p))
      (define loc (parsed-line-loc p))
      (define dot? (parsed-line-dot? p))
      (when (and dot? (or (zero? d) (not seen-normal?)))
        (fail-t3 'E004 "dot line has no parent list" loc))
      (when (and (not dot?) (not seen-normal?) (positive? d))
        (fail-t3 'E001 "first normal line must have depth 0" loc))
      (unless dot?
        (set! seen-normal? #t))
      ;; Close siblings and all deeper contexts.
      (let close ()
        (when (>= (frame-depth (car stack)) d)
          (close-top!)
          (close)))
      ;; Open the missing intermediate lists.
      (for ([level (in-range (add1 (frame-depth (car stack))) d)])
        (set! stack (cons (frame level loc #f '()) stack)))
      (if dot?
          (frame-add! (car stack)
                      (parsed-line-datums p)
                      (parsed-line-end p))
          (let ([f (frame d loc #f '())])
            (frame-add! f (parsed-line-datums p) (parsed-line-end p))
            (set! stack (cons f stack)))))

    (let loop ()
      (define loc (port-location in))
      (define raw (read-bytes-line in 'linefeed))
      (cond
        [(eof-object? raw)
         (let close ()
           (unless (eq? (car stack) root)
             (close-top!)
             (close)))
         (reverse (frame-reversed root))]
        [else
         (define text (decode-line raw loc))
         (parameterize ([current-line-text text])
           (define p (parse-line text loc syntax-mode?))
           (when p (insert! p)))
         (loop)]))))

(define (read-t3 [in (current-input-port)]
                 #:source [source (object-name in)])
  (read-forest in source #f))

(define (read-t3-syntax [in (current-input-port)]
                        #:source [source (object-name in)])
  (read-forest in source #t))

(define (write-t3 forest [out (current-output-port)])
  (unless (and (list? forest)
               (andmap (lambda (f) (and (pair? f) (list? f))) forest))
    (raise-argument-error 'write-t3
                          "list of nonempty proper lists"
                          forest))

  (define (invalid-output reason)
    (raise-arguments-error 'write-t3
                           "forest cannot be represented in t3-form"
                           "reason" reason))

  (define (render datum)
    (define s
      (parameterize ([print-graph #t]
                     [print-unreadable #f]
                     [print-reader-abbreviations #f])
        (with-handlers ([exn:fail?
                         (lambda (e) (invalid-output (exn-message e)))])
          (call-with-output-string
           (lambda (p) (write datum p))))))
    (when (or (string-contains? s "\n") (string-contains? s "\r"))
      (invalid-output "a datum requires more than one physical line"))
    s)

  (define output
    (apply string-append
           (for/list ([form (in-list forest)])
             (string-append (string-join (map render form) " ") "\n"))))
  (define reread
    (with-handlers ([exn:fail:t3?
                     (lambda (e) (invalid-output (exn-message e)))])
      (read-t3 (open-input-string output) #:source 'writer-validation)))
  (unless (equal? reread forest)
    (invalid-output "read/write round trip does not preserve the datum"))
  (display output out)
  (void))

(module+ test
  (require rackunit)

  (define (parse s)
    (read-t3 (open-input-string s) #:source 'test.cosmos))

  (define (parse-syntax s)
    (read-t3-syntax (open-input-string s) #:source 'test.cosmos))

  (define (emit d)
    (call-with-output-string (lambda (out) (write-t3 d out))))

  (define (error-code? code)
    (lambda (e)
      (and (exn:fail:t3? e) (eq? (exn:fail:t3-code e) code))))

  (define cases
    (list
     (cons "foo a" '((foo a)))
     (cons "foo a\n\tbar b" '((foo a (bar b))))
     (cons "foo a\n\t. b c" '((foo a b c)))
     (cons "foo a\n\tbar b\n\t. c" '((foo a (bar b) c)))
     (cons "foo\n\tbar a\n\t\t. b" '((foo (bar a b))))
     (cons "a\n\tb\n\t\t\tc" '((a (b ((c))))))
     (cons "foo\n\t\t\tbar\n\t\t. x" '((foo (((bar)) x))))
     (cons "foo\n\tbar\n\t. x\n\t\tbaz" '((foo (bar) x ((baz)))))
     (cons "foo\nbar" '((foo) (bar)))
     (cons "foo ()" '((foo ())))
     (cons "(foo a)" '(((foo a))))
     (cons "" '())
     (cons " \t\n ; comment\n\t\t; comment\n" '())
     (cons "foo\n\tbar\n\n; comment\n \t; comment\n\t\tbaz"
           '((foo (bar (baz)))))
     (cons "foo\r\n\tbar\r\n" '((foo (bar))))
     (cons "foo\n\t. x\n\t. y\n\tbar\n\t. z"
           '((foo x y (bar) z)))
     (cons "foo\n\t\t. x" '((foo (x))))
     (cons "foo .foo ... |.|" '((foo .foo ... |.|)))
     (cons "foo \"a\tb\" |a\tb| ;\tignored"
           (list (list 'foo "a\tb" (string->symbol "a\tb"))))
     (cons "foo #| comment\t |# a #;ignored b" '((foo a b)))
     (cons "f a b\nf (a b)" '((f a b) (f (a b))))
     (cons "def a <- (f x)\ndef b = x * x"
           '((def a <- (f x)) (def b = x * x)))
     (cons "morph (f x) : Morph (Option Int) -> Int\n\t. x"
           '((morph (f x) : Morph (Option Int) -> Int x)))
     (cons (string-append
            "morph (value-or-zero x) : Morph (Option Int) -> Int\n"
            "\tmatch x\n\t\t(Some v)\n\t\t\t. v\n"
            "\t\tNone\n\t\t\t. 0")
           '((morph (value-or-zero x) : Morph (Option Int) -> Int
                    (match x ((Some v) v) (None 0)))))
     (cons "macro repeat #:op (as)\n\tpattern\n\t\t_ n as i\n\t\t\t. body ...\n\t\tfor ([i (in-range 0 n)])\n\t\t\t. body ..."
           '((macro repeat #:op (as)
                    (pattern (_ n as i body ...)
                             (for ((i (in-range 0 n))) body ...)))))
     (cons "fn area (x)\n\t= x * x"
           '((fn area (x) (= x * x))))))

  (for ([c (in-list cases)])
    (define src (car c))
    (define expected (cdr c))
    (check-equal? (parse src) expected src)
    (check-equal? (map syntax->datum (parse-syntax src)) expected src)
    (check-equal? (parse (emit expected)) expected src))

  (define bad-cases
    '((E001 . "\tfoo")
      (E002 . " foo")
      (E002 . "foo\n\t bar")
      (E002 . "foo\n \tbar")
      (E003 . "foo )")
      (E003 . "foo\n\t.")
      (E003 . "foo\n\t. ; no datum")
      (E003 . "foo\n\t. #;ignored")
      (E004 . ". a")
      (E004 . "\t. a")
      (E004 . "foo\n. a")
      (E005 . "foo (bar")
      (E005 . "foo \"unterminated")
      (E005 . "foo (bar\n\tbaz)")
      (E006 . "foo\tbar")
      (E006 . "foo (a\tb)")
      (E006 . "foo\n\t.\tx")
      (E006 . "foo\t; comment")))
  (for ([c (in-list bad-cases)])
    (check-exn (error-code? (car c)) (lambda () (parse (cdr c))))
    (check-exn (error-code? (car c)) (lambda () (parse-syntax (cdr c)))))

  (check-exn (error-code? 'E003)
             (lambda () (read-t3 (open-input-bytes #"\377"))))
  (check-exn (error-code? 'E003)
             (lambda () (parse "#reader racket/base x")))

  ;; Entire indentation-built parent spans its descendants.
  (define forest (parse-syntax "foo a\n\tbar b\n\t. c\nnext\n"))
  (define top (car forest))
  (define sub (list-ref (syntax->list top) 2))
  (define tail (list-ref (syntax->list top) 3))
  (check-equal? (syntax-source top) 'test.cosmos)
  (check-equal? (syntax-line top) 1)
  (check-equal? (syntax-column top) 0)
  (check-equal? (syntax-position top) 1)
  (check-equal? (syntax-span top) 17)
  (check-equal? (syntax-line sub) 2)
  (check-equal? (syntax-column sub) 8)
  (check-equal? (syntax-position sub) 8)
  (check-equal? (syntax-span sub) 5)
  (check-equal? (syntax-line tail) 3)
  (check-equal? (syntax-position tail) 17)
  (check-equal? (syntax-line (cadr forest)) 4)

  (define implicit
    (cadr (syntax->list (car (parse-syntax "foo\n\t\tbar")))))
  (check-equal? (syntax-line implicit) 2)
  (check-equal? (syntax-span implicit) 3)
  (check-equal? (syntax-line (cadr (parse-syntax "foo\r\nbar"))) 2)
  (define japanese (car (parse-syntax "名前 42")))
  (check-equal? (syntax-span japanese) 5)
  (check-equal? (syntax-position (cadr (syntax->list japanese))) 4)

  ;; Ambient reader flags cannot change the t3 grammar.
  (parameterize ([read-case-sensitive #f] [read-accept-dot #f])
    (check-equal? (parse "Foo (a . b)") '((Foo (a . b)))))

  (with-handlers ([exn:fail:t3?
                   (lambda (e)
                     (define loc (car (exn:fail:read-srclocs e)))
                     (check-equal? (exn:fail:t3-code e) 'E002)
                     (check-equal? (srcloc-source loc) 'test.cosmos)
                     (check-equal? (srcloc-line loc) 2))])
    (parse "foo\n\t bar")
    (fail "expected indentation error"))

  (check-equal? (emit '((foo a (bar b) c) (next ())))
                "foo a (bar b) c\nnext ()\n")
  (check-equal? (emit '()) "")

  (define complex
    (list (list 'fn 'numeric? 'register! 'type->syntax 'field-count
                '|.| '... '#:op "日本語\n\"\\\t"
                #\tab #t 3/4 1+2i '(a . b) '#(a b) '()
                (string->symbol "a b") (string->symbol "x\ty"))))
  (check-equal? (parse (emit complex)) complex)

  ;; Validation must not partially write invalid input.
  (for ([invalid (in-list (list 'atom '(()) '(atom)
                                '((ok) ()) '((a . b))
                                (list (list (lambda () 1)))
                                (list (list (gensym 'name)))) )])
    (define out (open-output-string))
    (check-exn exn:fail? (lambda () (write-t3 invalid out)))
    (check-equal? (get-output-string out) ""))

  ;; Seeded structural round trips: mixed lists, atoms and empty lists.
  (define (random-datum depth)
    (if (and (positive? depth) (zero? (random 3)))
        (for/list ([_ (in-range (random 4))])
          (random-datum (sub1 depth)))
        (list-ref (list 'a '... '|.| 0 -9 #t "x\ny" '() '#:op)
                  (random 9))))
  (parameterize ([current-pseudo-random-generator
                  (make-pseudo-random-generator)])
    (random-seed 93)
    (for ([_ (in-range 100)])
      (define d
        (for/list ([_ (in-range (random 5))])
          (for/list ([_ (in-range (add1 (random 5)))])
            (random-datum 4))))
      (check-equal? (parse (emit d)) d))))
