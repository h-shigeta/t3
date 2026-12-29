# t3-form 0.9.3

[日本語のREADME](README.ja.md) · [Format specification (Japanese)](t3-form-spec-v0.9.3.md)

**t3-form** is a lightweight, S-expression-compatible text format for
tree-structured data. Physical lines, TAB indentation, and dot lines
express list structure without requiring parentheses around every list.
It does not prescribe evaluation, types, or application-specific semantics.

For example, the following t3-form document:

```text
article
	title "Hello"
	tags
		. racket data
```

represents the S-expression `(article (title "Hello") (tags racket data))`.
Indentation must use actual TAB characters, not spaces.

This release provides a Racket reader and writer based on the Racket
datum reader. It is designed to serve as a data format as well as a
surface syntax for languages built on S-expressions.

## Install

Install directly from GitHub:

```sh
raco pkg install --auto https://github.com/h-shigeta/t3.git
```

Or, from a local checkout:

```sh
raco pkg install --auto --name t3 --copy .
```

## Quick start

```racket
#lang racket
(require t3)

(define source "foo a\n\tbar b\n\t. c\n")
(define forest (read-t3 (open-input-string source)))
;; '((foo a (bar b) c))

(call-with-output-string
 (lambda (out) (write-t3 forest out)))
;; "foo a (bar b) c\n"
```

A document represents a sequence of top-level lists (a forest).
A normal line creates a list; its indentation selects its parent.
A dot line appends datums to the parent without creating another list.
Individual datums must fit on a single physical line.

## API and documentation

- `read-t3`: read a forest of Racket datums.
- `read-t3-syntax`: read a list of syntax objects with source locations.
- `write-t3`: write a forest in a normalized, one-line-per-form representation.
- `exn:fail:t3?` and `exn:fail:t3-code`: identify t3-form read errors.

The full English manual is written in Scribble. After installation,
run `raco docs t3` to open the documentation. For an HTML build in the
checkout after installation:

```sh
raco scribble --html --dest doc scribblings/t3.scrbl
```

The writer preserves representable datum structure, not original whitespace,
comments, or source locations. The 0.9.3 reader does not support multiline
datums or top-level atoms.

## Development

The literate source is `t3.org`. It generates `t3.rkt`, this README,
and `scribblings/t3.scrbl`. The generated files are committed so users
do not need Emacs to install the package.

```sh
emacs --batch -Q --eval "(require 'org)" --eval "(require 'ob-tangle)" --eval '(org-babel-tangle-file "t3.org")'
raco test t3.rkt tests/smoke.rkt
```

See [VALIDATION.md](VALIDATION.md) for the initial release test results.

## License

[MIT License](LICENSE)
