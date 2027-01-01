#lang scribble/manual
@(require (for-label racket/base racket/contract racket/port t3))

@title{t3-form: Tree-Structured Text}
@defmodule[t3]
@table-of-contents[]

t3-form is a lightweight surface syntax for S-expression lists. It uses
physical lines and TAB indentation to express a tree, with dot lines
for adding data directly to a parent list. Version 0.9.3 defines the core
format; this package implements it using the Racket datum reader.
No evaluation, type system, macro system, or application vocabulary is
imposed by the format.

@section{Installation and Quick Start}

Install from GitHub using @tt{raco pkg install --auto https://github.com/h-shigeta/t3.git}.
Then import the collection:

@racketblock[
(require t3)
(define source "foo a\n\tbar b\n\t. c\n")
(define forest (read-t3 (open-input-string source)))
]
The value of @racket[forest] is @racketresult['((foo a (bar b) c))].

@racketblock[
(call-with-output-string
 (lambda (out) (write-t3 forest out)))
]
This produces @racketresult["foo a (bar b) c\n"].

@section{Format Guide}

In the examples below, @tt{⇥} represents one actual TAB character.
Do not type the arrow itself or replace TABs with spaces.

@subsection{Normal Lines and Indentation}
A normal line contains one or more datums and creates a list. Every
leading TAB increases the indentation depth by one. A depth-zero
normal line creates a new top-level form. A deeper line creates a list
inside its parent.

@verbatim|{
foo a
⇥bar b
⇥baz c
}|

The forest is @racketresult['((foo a (bar b) (baz c)))].
Parenthesized Racket datums may also occur inline; a line containing
only @tt{(foo a)} still adds an outer list.

@subsection{Dot Lines}
A dot followed by one or more ASCII spaces and one or more datums
appends those datums directly to the parent, rather than creating a
child list. Its depth is one greater than the parent depth.

@verbatim|{
foo a
⇥bar b
⇥. c
}|

The forest is @racketresult['((foo a (bar b) c))].
A top-level dot line is invalid in this version.

@subsection{Implicit Intermediate Lists}
If indentation skips levels, missing parent lists are inserted.
Returning to a shallower depth closes deeper contexts.

@verbatim|{
a
⇥b
⇥⇥⇥c
}|
The forest is @racketresult['((a (b ((c)))))].

A dot line does not open a new context. Thus:

@verbatim|{
foo
⇥bar
⇥. x
⇥⇥baz
}|
The forest is @racketresult['((foo (bar) x ((baz))))], not a tree
in which @racket[baz] is added to the previously closed @racket[bar].

@subsection{Documents and Lexical Rules}
A document consists of zero or more top-level lists in order. An empty
document produces @racketresult['()]. Top-level atoms and empty lists
are not directly representable, although nested empty lists and inline
datums are allowed.

@itemlist[
 @item{Input is UTF-8. LF and CRLF line endings are accepted.}
 @item{Indentation uses TAB characters only. Separate datums using ASCII spaces.
 TABs inside string literals, quoted symbols, or comments are allowed.}
 @item{Blank lines and semicolon-only comment lines are ignored.
 A semicolon outside a quoted datum begins a line comment.}
 @item{Datums must be complete within one physical line. Multiline
 strings, lists, block comments, and datum comments are not supported.
 Single-line block and datum comments follow the Racket reader.}
 @item{Reader extensions such as @tt{#lang}, @tt{#reader}, and
 compiled code are not accepted. Datum reading accepts Racket graph
 notation; syntax-object reading does not.}
]

@section{Reader and Writer Reference}

@defproc[(read-t3 [in input-port? (current-input-port)]
                  [#:source source any/c (object-name in)])
         (listof (and/c pair? list?))]{
 Reads all remaining input and returns a list of nonempty proper lists
 representing the top-level forms. The port remains open. The optional
 source becomes the source name in diagnostics.}

@defproc[(read-t3-syntax [in input-port? (current-input-port)]
                         [#:source source any/c (object-name in)])
         (listof syntax?)]{
 Reads the document into a list of syntax objects, with source
 locations on individual datums and synthesized list wrappers. It
 does not introduce binding scopes. Use @racket[syntax->datum] on
 each element to recover the datum forest.

 @racketblock[
 (define forms
   (read-t3-syntax (open-input-string "foo a\n\tbar b")
                   #:source 'example.t3))
 (map syntax->datum forms)
 ]
 The final expression produces @racketresult['((foo a (bar b)))].
 Source positions and line numbers are one-based; columns are
 zero-based with TAB stops every eight columns.}

@defproc[(write-t3 [forest (listof (and/c pair? list?))]
                   [out output-port? (current-output-port)])
         void?]{
 Writes a normalized representation of a datum forest to @racket[out].
 Each top-level form is emitted on one physical line, without outer
 parentheses; nested datums use Racket's @racket[write] representation.
 An empty forest yields no output.

 The writer validates the entire representation by reading it back
 before writing any output. Values that are unreadable, require
 multiple physical lines, or cannot be round-tripped with @racket[equal?]
 are rejected. Original layout, comments, source locations, and
 reference-sharing identity are not preserved.}

@section{Diagnostics}

@defstruct*[(exn:fail:t3 exn:fail:read) ([code symbol?])
            #:transparent]{
 The transparent exception type raised for t3-form read errors.
 It extends @racket[exn:fail:read], so
 @racket[exn:fail:read-srclocs] provides source locations and
 @racket[exn:fail:t3-code] provides a symbolic error code.}

@tabular[#:style 'boxed
 (list (list @bold{Code} @bold{Meaning})
       (list @racket['E001] "First normal line is not at depth zero.")
       (list @racket['E002] "Invalid indentation whitespace.")
       (list @racket['E003] "Malformed datum, invalid UTF-8, or empty dot line.")
       (list @racket['E004] "Dot line has no parent list.")
       (list @racket['E005] "A datum is incomplete at the end of a physical line.")
       (list @racket['E006] "TAB occurs between datums."))]

For example:

@racketblock[
(with-handlers ([exn:fail:t3? exn:fail:t3-code])
  (read-t3 (open-input-string "foo\tbar")))
]
This produces @racketresult['E006].

@section{Related Work}

Several Scheme Requests for Implementation (SRFIs) explore related
indentation-sensitive S-expression notations:

@itemlist[
 @item{@hyperlink["https://srfi.schemers.org/srfi-49/"]{SRFI 49:
 Indentation-sensitive syntax (I-expressions)} (2005) uses indentation
 to express nested structure.}
 @item{@hyperlink["https://srfi.schemers.org/srfi-110/"]{SRFI 110:
 Sweet-expressions (t-expressions)} (2013) combines indentation with
 infix and conventional function-call notation from SRFI 105.}
 @item{@hyperlink["https://srfi.schemers.org/srfi-119/"]{SRFI 119:
 Wisp} (2015) uses a small set of additional syntax elements, including
 dot-prefixed continuation lines, which are particularly similar to
 t3-form's dot lines.}
]

t3-form is a separate, general-purpose tree-structured data format, not
an implementation of or a compatibility layer for these SRFIs. It uses
TAB-only indentation, creates a list for every normal physical line
(even a singleton), and appends datums directly to the parent with dot
lines. Datums must fit on one physical line in version 0.9.3. Evaluation,
infix notation, and application-specific semantics are left to the
consuming language.

@section{Scope and Development}

This manual describes t3-form 0.9.3 and the current Racket
implementation. The core format is intended to be independent of an
evaluation language, but this release relies on Racket for lexical
interpretation. It is not a @tt{#lang} implementation.

The source code and this manual are maintained together in
@tt{t3.org}. The @hyperlink["https://github.com/h-shigeta/t3"]{repository}
includes the Japanese format specification and tests. The generated
Scribble source is included in the package, so installing the package
does not require Emacs.

The project is distributed under the MIT License.
