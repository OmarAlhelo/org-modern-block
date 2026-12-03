# org-block-brackets

Draws org-modern style brackets along the left edge of Org blocks:

```
* Heading
  ╭ #+begin_src emacs-lisp
  │   (message "hi")
  ╰ #+end_src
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
(use-package org-block-brackets
  :straight (:local-repo "~/Repos/org-block-brackets")
  :hook (org-mode . org-block-brackets-mode)
  :custom
  (org-block-brackets-begin "╭ ")
  (org-block-brackets-guide "│ ")
  (org-block-brackets-end   "╰ "))
```

Customize the glyphs' look with the `org-block-brackets-line` face.

## License

GPL-3.0-or-later (derived from org-modern-indent, © J.D. Smith).
