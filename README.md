# org-modern-block

Bracket-style borders for Org blocks, in the style of
[org-modern](https://github.com/minad/org-modern), without the rest of
org-modern and without `org-indent-mode`.

```
* Heading
 ╭#+begin_src emacs-lisp
 │  (message "hi")
 │
 │  (message "bye")
 ╰#+end_src

 •#+begin_src emacs-lisp…        ← a folded block
```

## What it does

`org-modern-block-mode` draws a bracket along the left edge of every Org block
(`src`, `example`, `quote`, `verse`, `center`, `export`, `comment`, special and
dynamic blocks):

- `╭` on the `#+begin_…` line, `│` on each body line (blank lines included),
  and `╰` on the `#+end_…` line.
- Folded blocks get `•` on their `#+begin_…` line instead.
- When point is on a block's `#+begin_…`/`#+end_…` line, that line's glyph is
  hidden so you can see and edit the raw text. It comes back when point leaves
  the line.
- Wrapped lines (`visual-line-mode`) continue the `│` guide.

It is display-only: the buffer text is never changed.

### How it draws

- **Indented blocks** (for example, blocks under a heading with
  `org-adapt-indentation` set to `t`) get the glyph drawn over their leading
  spaces with a `display` property. The glyph ends where the text starts, so
  lines don't shift, and nothing moves when a glyph is hidden or shown.
- **Blocks flush with the left margin** get the glyph added in front of the line
  with `line-prefix`, which pushes that line's text one column to the right.

Its text properties are stored under private names and mapped to `display`,
`line-prefix` and `wrap-prefix` through a buffer-local
`char-property-alias-alist`. So it never overwrites or removes those
properties when another package or Org itself sets them.

## How it differs from the originals

This package started as an extraction of the block formatter from
[org-modern-indent](https://github.com/jdtsmith/org-modern-indent) by J.D.
Smith, which in turn imitates the block style of
[org-modern](https://github.com/minad/org-modern) by Daniel Mendler.

| | org-modern | org-modern-indent | org-modern-block |
|---|---|---|---|
| Scope | Styles headings, lists, tables, tags, timestamps, agenda, blocks… | Blocks only | Blocks only |
| Block style | Fringe bitmaps and prettified `#+begin`/`#+end` names | `╭ │ ╰` brackets | `╭ │ ╰` brackets |
| Needs `org-indent-mode` | No (fringe style is turned off under it) | Yes | No, and not meant to be combined with it |
| Brackets on flush-left blocks | n/a | Only with `org-indent-mode` | Yes, via `line-prefix` |
| Folded block glyph | No | No | Yes (`•`) |
| Hides the glyph on the line at point | No | No | Yes |

In more detail, compared with org-modern-indent:

- **No `org-indent-mode` dependency.** org-modern-indent only switches on from
  `org-indent-mode`'s setup hook and draws its brackets into org-indent's line
  prefixes. org-modern-block works on hard-space indentation
  (`org-adapt-indentation`) and on flush-left blocks. All of the code that
  interfaced with org-indent is gone.
- **Redrawing goes through jit-lock.** Brackets are drawn as part of normal
  on-screen fontification. Editing a block's `#+begin`/`#+end` line, which can
  change the block's extent or indentation, redraws the whole block. Typing
  inside a block only redraws the lines you changed.
- **Non-destructive properties.** All three properties are aliased, as
  described above. org-modern-indent aliases only `display`.
- **Extra features:** the folded-block glyph, hiding the glyph on the line at
  point, and `wrap-prefix` guides for wrapped lines.

Use org-modern-indent instead if you use `org-indent-mode`. If you want the
rest of org-modern's styling, org-modern-block works alongside org-modern as
long as you turn off org-modern's own block styling (see below).

## Installation

Requires Emacs 29.1+ and Org 9.6+.

### With `use-package` and `:vc` (Emacs 30+)

```elisp
(use-package org-modern-block
  :vc (:url "https://github.com/OmarAlhelo/org-modern-block")
  :hook (org-mode . org-modern-block-mode))
```

### With straight.el

```elisp
(use-package org-modern-block
  :straight (:host github :repo "OmarAlhelo/org-modern-block")
  :hook (org-mode . org-modern-block-mode))
```

### Manually

Clone the repository, then:

```elisp
(add-to-list 'load-path "/path/to/org-modern-block")
(require 'org-modern-block)
(add-hook 'org-mode-hook #'org-modern-block-mode)
```

### Recommended Org settings

The brackets look best on indented blocks, which is what you get under
headings with:

```elisp
(setq org-adapt-indentation t)
```

Don't enable `org-indent-mode` (or `org-startup-indented`) alongside this
package. If you also use org-modern, turn off its block styling so the two
don't overlap:

```elisp
(setq org-modern-block-fringe nil
      org-modern-block-name nil)
```

## Customization

| Option | Default | Description |
|---|---|---|
| `org-modern-block-begin` | `"╭"` | Glyph on the `#+begin_…` line |
| `org-modern-block-guide` | `"│"` | Glyph on each body line |
| `org-modern-block-end` | `"╰"` | Glyph on the `#+end_…` line |
| `org-modern-block-folded` | `"•"` | Glyph on a folded block's `#+begin_…` line |
| `org-modern-block-reveal` | `t` | Hide the glyph on the `#+begin_…`/`#+end_…` line at point |

The glyphs are drawn with the `org-modern-block-line` face, which inherits from
`org-meta-line`.

Keep glyphs one column wide so lines don't shift. A wider glyph such as `"╭ "`
adds a gap before the text, but then indented lines shift when the glyph is
hidden or shown.

```elisp
(use-package org-modern-block
  :vc (:url "https://github.com/OmarAlhelo/org-modern-block")
  :hook (org-mode . org-modern-block-mode)
  :custom
  (org-modern-block-folded "▸")
  (org-modern-block-reveal nil)
  :custom-face
  (org-modern-block-line ((t (:inherit shadow)))))
```

## Development note

This package was developed with the help of an AI coding assistant (Claude, by
Anthropic). The assistant extracted the relevant code from org-modern-indent,
adapted it, and implemented the new features under the author's direction.

## Credits and license

Based on [org-modern-indent](https://github.com/jdtsmith/org-modern-indent),
© 2022–2025 J.D. Smith, and inspired by
[org-modern](https://github.com/minad/org-modern) by Daniel Mendler.

Licensed under the GNU General Public License v3.0 or later, the same as
org-modern-indent. See [LICENSE](LICENSE).
