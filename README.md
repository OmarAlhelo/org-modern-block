# org-modern-block

Draws org-modern style brackets along the left edge of Org blocks:

```
* Heading
 ╭#+begin_src emacs-lisp
 │  (message "hi")
 ╰#+end_src
```

This is the block formatter from
[org-modern-indent](https://github.com/jdtsmith/org-modern-indent), extracted
into its own package. Unlike org-modern-indent, it does not use
`org-indent-mode`:

- Indented blocks (for example from `org-adapt-indentation`) get the bracket
  drawn over their leading spaces with a `display` property.
- Blocks flush with the left margin get the bracket as a `line-prefix`.
- Wrapped lines (`visual-line-mode`) continue the guide through `wrap-prefix`.

Its properties are stored under private names and aliased via
`char-property-alias-alist`, so it never overwrites or strips anyone else's
`display`/`line-prefix`/`wrap-prefix`. Don't combine it with `org-indent-mode`.

## Usage

```elisp
(use-package org-modern-block
  :straight (:local-repo "~/Repos/org-modern-block")
  :hook (org-mode . org-modern-block-mode))
```

The glyphs are set by `org-modern-block-begin`, `org-modern-block-guide` and
`org-modern-block-end` (default `"╭"`, `"│"`, `"╰"`), and styled with the
`org-modern-block-line` face.
A folded block's `#+begin` line gets `org-modern-block-folded` (default `"▸"`)
instead.

When point is on a block's `#+begin`/`#+end` line, that line's bracket is
hidden so you see the raw text; set `org-modern-block-reveal` to nil to
disable this.

## License

GPL-3.0-or-later (derived from org-modern-indent, © J.D. Smith).
