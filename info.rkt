#lang info
(define collection "t3")
(define version "0.9.3")
(define deps '("base"))
(define build-deps '("rackunit-lib" "scribble-lib" "racket-doc"))
(define scribblings '(("scribblings/t3.scrbl" () (library))))
(define pkg-desc "Reader and writer for the t3-form tree-structured text format")
(define license 'MIT)
