;;; org-block-brackets.el --- Bracket-style borders for Org blocks -*- lexical-binding: t -*-

;; Copyright (C) 2022-2025  J.D. Smith
;; Copyright (C) 2026  Omar Alhelou

;; Author: Omar Alhelou
;; Package-Requires: ((emacs "29.1") (org "9.6"))
;; Version: 0.1.0
;; Keywords: convenience, outlines

;; This program is free software: you can redistribute it and/or modify
;; it under the terms of the GNU General Public License as published by
;; the Free Software Foundation, either version 3 of the License, or
;; (at your option) any later version.

;; This program is distributed in the hope that it will be useful,
;; but WITHOUT ANY WARRANTY; without even the implied warranty of
;; MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the GNU
;; General Public License for more details.

;; You should have received a copy of the GNU General Public License
;; along with this program.  If not, see <https://www.gnu.org/licenses/>.

;;; Commentary:

;; Draws org-modern style brackets along the left edge of Org blocks:
;;
;;   ╭ #+begin_src emacs-lisp
;;   │   (message "hi")
;;   ╰ #+end_src
;;
;; This is the block formatter of org-modern-indent
;; (https://github.com/jdtsmith/org-modern-indent), extracted on its
;; own and with the `org-indent-mode' dependency removed.  It draws the
;; brackets over the block's hard-space indentation (as produced by
;; `org-adapt-indentation'), and with a line prefix for blocks that are
;; flush with the left margin.  It is not meant to be combined with
;; `org-indent-mode'.

;;; Code:

(require 'org-element)
(require 'org-macs)
(eval-when-compile (require 'cl-lib))

(defvar jit-lock-start)
(defvar jit-lock-end)

;;;; Faces and options
(defgroup org-block-brackets nil
  "Bracket-style borders for Org blocks."
  :group 'org
  :prefix "org-block-brackets-")

(defface org-block-brackets-line
  '((t (:inherit org-meta-line :weight light)))
  "Face for the block brackets.")

(defcustom org-block-brackets-begin "╭"
  "String drawn at the start of a block's #+BEGIN line."
  :type 'string)

(defcustom org-block-brackets-guide "│"
  "String drawn at the start of each line in a block's body."
  :type 'string)

(defcustom org-block-brackets-end "╰"
  "String drawn at the start of a block's #+END line."
  :type 'string)

(defvar org-block-brackets--begin-re
  "\\([ \t]*\\)\\(#\\+\\)\\(?:begin\\|BEGIN\\)_\\S-")

;; We store our display/prefix strings under private properties, which
;; are aliased to the real ones through `char-property-alias-alist'.
;; That way we never clobber (or strip) anyone else's properties.
(defconst org-block-brackets--props
  '((display . org-block-brackets-display)
    (line-prefix . org-block-brackets-line-prefix)
    (wrap-prefix . org-block-brackets-wrap-prefix)))

;;;; Utility
(defsubst org-block-brackets--lbp (p &optional n)
  "Return the line beginning position N at point P."
  (save-excursion (goto-char p) (pos-bol n)))

(defun org-block-brackets--prefix (glyph indent)
  "Return GLYPH in the bracket face, padded to end at column INDENT.
The glyph starts at column INDENT-1, so that it replaces the last
indentation character before the block's text."
  (concat (propertize (make-string (max 0 (1- indent)) ?\s) 'face 'default)
          (propertize glyph 'face 'org-block-brackets-line)))

;;;; Finding blocks
(defsubst org-block-brackets--block-p (el)
  "Return non-nil if EL is an org block element."
  (when-let* ((el) (type (car el)))
    (memq type
          '(center-block comment-block dynamic-block
                         example-block export-block quote-block
                         special-block src-block verse-block))))

(defun org-block-brackets--block-at-point (&optional pos)
  "Return the org block element at POS, if any.
Considers both the element at point, and its parent.  Does not consider
affiliated content like title as part of the block."
  (let ((pos (or pos (point))))
    (when-let* ((element (org-element-at-point pos)))
      (when (or (org-block-brackets--block-p element)
                (org-block-brackets--block-p
                 (setq element (org-element-property :parent element))))
        (unless (< pos (org-element-property :post-affiliated element))
          element)))))

(defsubst org-block-brackets--block-beg-end (node)
  "Return a cons of NODE's (BEG . END).
BEG is at the beginning of the #+BEGIN line, and END is at the end of
the #+END line."
  (let* ((bbeg (org-element-property :post-affiliated node)) ; on #+begin
         (bend (save-excursion
                 (goto-char (org-element-property :end node))
                 (skip-chars-backward "\n\t ")
                 (point))))
    (cons bbeg bend)))

(defun org-block-brackets--walk-blocks (beg end fun)
  "Walk all org blocks intersecting the region from BEG..END.
FUN is called on each block with the beginning and end positions of the
block (at the beginning and end of the lines containing the header and
footer, respectively).  Note that the first block's beginning may lie
prior to BEG, and the last block's end my fall past END, if either only
partially overlaps the region."
  (save-match-data
    (org-with-wide-buffer
     (goto-char beg)
     (let ((node (org-block-brackets--block-at-point)) finished)
       (while (not finished)
         (when node
           (cl-destructuring-bind (bbeg . bend)
               (org-block-brackets--block-beg-end node)
             (funcall fun bbeg bend)
             (goto-char bend)
             (when (>= bend end) (setq finished t)))) ; last block
         (unless finished
           (if (re-search-forward org-block-brackets--begin-re end t)
               (setq node (org-block-brackets--block-at-point))
             (setq finished t))))))))

;;;; Drawing
(defun org-block-brackets--put (beg end prop value)
  "Set our alias of PROP to VALUE from BEG to END."
  (put-text-property beg (min end (point-max))
                     (alist-get prop org-block-brackets--props) value))

(defun org-block-brackets--clear (beg end)
  "Remove all our properties from BEG to END."
  (remove-text-properties
   beg end (cl-loop for (_ . alias) in org-block-brackets--props
                    append (list alias nil))))

(defun org-block-brackets--draw-line (indent glyph)
  "Draw GLYPH at the start of the line at point.
INDENT is the block's indentation: when positive, GLYPH is displayed over
that many leading spaces, otherwise it is added as a line prefix."
  (let* ((bol (point))
         (next (1+ (pos-eol)))
         (guide (org-block-brackets--prefix org-block-brackets-guide indent)))
    (org-block-brackets--put bol next 'wrap-prefix guide)
    (cond
     ((= indent 0)
      (org-block-brackets--put bol next 'line-prefix glyph))
     ((>= (current-indentation) indent)
      (org-block-brackets--put bol (+ bol indent) 'display glyph))
     ((looking-at-p "[ \t]*$")          ; blank line
      ;; Note: we must not reuse strings for blank line display, as
      ;; emacs consolidates stretches of chars with identical display
      ;; property (even multiple newlines).  `guide' is fresh per line.
      (org-block-brackets--put bol next 'display (concat guide "\n"))))))

(defun org-block-brackets--draw-block (beg end)
  "Draw brackets for the block from BEG to END.
BEG and END are on the block's #+BEGIN and #+END lines, respectively."
  (save-excursion
    (goto-char beg)
    (let* ((indent (current-indentation))
           (begin (org-block-brackets--prefix org-block-brackets-begin indent))
           (end-prefix (org-block-brackets--prefix org-block-brackets-end indent))
           (beg-bol (pos-bol))
           (end-bol (org-block-brackets--lbp end)))
      (goto-char beg-bol)
      (while (progn
               (org-block-brackets--draw-line
                indent
                (cond ((= (point) beg-bol) begin)
                      ((= (point) end-bol) end-prefix)
                      (t (org-block-brackets--prefix
                          org-block-brackets-guide indent))))
               (and (< (point) end-bol) (zerop (forward-line))))))))

(defun org-block-brackets--fontify (beg end)
  "Redraw the brackets of all blocks intersecting BEG..END.
Registered with `jit-lock-register'."
  (org-with-wide-buffer
   (with-silent-modifications
     (let (blocks)
       (org-block-brackets--walk-blocks
        beg end (lambda (bbeg bend) (push (cons bbeg bend) blocks)))
       (setq blocks (nreverse blocks))
       (org-block-brackets--clear
        (org-block-brackets--lbp (min beg (or (caar blocks) beg)))
        (org-block-brackets--lbp (max end (or (cdar (last blocks)) end)) 2))
       (pcase-dolist (`(,bbeg . ,bend) blocks)
         (org-block-brackets--draw-block bbeg bend))))))

;;;; Tracking changes to block structure
(defvar-local org-block-brackets--damaged nil
  "Extent (BEG . END-MARKER) of blocks whose header or footer is changing.")

(defun org-block-brackets--touches-line-p (pos beg end)
  "Return non-nil if BEG..END intersects the line containing POS."
  (and (<= beg (org-block-brackets--lbp pos 2))
       (>= end (org-block-brackets--lbp pos))))

(defun org-block-brackets--before-change (beg end)
  "Record blocks whose #+BEGIN or #+END line BEG..END is about to change.
Such a change can alter the block's extent or indentation, so the whole
block must be redrawn afterwards."
  (org-block-brackets--walk-blocks
   beg end
   (lambda (bbeg bend)
     (when (or (org-block-brackets--touches-line-p bbeg beg end)
               (org-block-brackets--touches-line-p bend beg end))
       (let ((old org-block-brackets--damaged)
             (bend (org-block-brackets--lbp bend 2)))
         (setq org-block-brackets--damaged
               (cons (min bbeg (or (car old) bbeg))
                     (copy-marker (max bend (or (cdr old) bend)) t)))
         (when old (set-marker (cdr old) nil)))))))

(defun org-block-brackets--extend-region (_beg _end _old-len)
  "Extend the jit-lock region over any damaged blocks.
Added to `jit-lock-after-change-extend-region-functions'."
  (when-let* ((damaged org-block-brackets--damaged))
    (setq jit-lock-start (min jit-lock-start (car damaged))
          jit-lock-end (max jit-lock-end (cdr damaged)))
    (set-marker (cdr damaged) nil)
    (setq org-block-brackets--damaged nil)))

;;;; Mode
;;;###autoload
(define-minor-mode org-block-brackets-mode
  "Draw org-modern style brackets along the left edge of Org blocks."
  :global nil
  :group 'org-block-brackets
  (org-with-wide-buffer
   (with-silent-modifications
     (org-block-brackets--clear (point-min) (point-max))))
  (if org-block-brackets-mode
      (progn
        (setq-local char-property-alias-alist
                    (copy-tree char-property-alias-alist))
        (pcase-dolist (`(,prop . ,alias) org-block-brackets--props)
          (cl-pushnew alias (alist-get prop char-property-alias-alist)))
        (add-hook 'before-change-functions
                  #'org-block-brackets--before-change nil t)
        (add-hook 'jit-lock-after-change-extend-region-functions
                  #'org-block-brackets--extend-region nil t)
        (jit-lock-register #'org-block-brackets--fontify))
    (jit-lock-unregister #'org-block-brackets--fontify)
    (remove-hook 'before-change-functions
                 #'org-block-brackets--before-change t)
    (remove-hook 'jit-lock-after-change-extend-region-functions
                 #'org-block-brackets--extend-region t)
    (kill-local-variable 'char-property-alias-alist)))

(provide 'org-block-brackets)
;;; org-block-brackets.el ends here
