;;; org-modern-block.el --- Bracket-style borders for Org blocks -*- lexical-binding: t -*-

;; Copyright (C) 2022-2025  J.D. Smith
;; Copyright (C) 2026  Omar Alhelou

;; Author: Omar Alhelou
;; Homepage: https://github.com/OmarAlhelo/org-modern-block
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
;;    ╭#+begin_src emacs-lisp
;;    │  (message "hi")
;;    ╰#+end_src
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
(require 'org-fold)
(eval-when-compile (require 'cl-lib))

(defvar jit-lock-start)
(defvar jit-lock-end)

;;;; Faces and options
(defgroup org-modern-block nil
  "Bracket-style borders for Org blocks."
  :group 'org
  :prefix "org-modern-block-")

(defface org-modern-block-line
  '((t (:inherit org-meta-line :weight light)))
  "Face for the block brackets.")

(defcustom org-modern-block-begin "╭"
  "String drawn at the start of a block's #+BEGIN line."
  :type 'string)

(defcustom org-modern-block-guide "│"
  "String drawn at the start of each line in a block's body."
  :type 'string)

(defcustom org-modern-block-end "╰"
  "String drawn at the start of a block's #+END line."
  :type 'string)

(defcustom org-modern-block-folded "•"
  "String drawn at the start of a folded block's #+BEGIN line."
  :type 'string)

(defcustom org-modern-block-reveal t
  "Non-nil means hide the bracket on the #+BEGIN/#+END line at point."
  :type 'boolean)

(defvar org-modern-block--begin-re
  "\\([ \t]*\\)\\(#\\+\\)\\(?:begin\\|BEGIN\\)_\\S-")

;; We store our display/prefix strings under private properties, which
;; are aliased to the real ones through `char-property-alias-alist'.
;; That way we never clobber (or strip) anyone else's properties.
(defconst org-modern-block--props
  '((display . org-modern-block-display)
    (line-prefix . org-modern-block-line-prefix)
    (wrap-prefix . org-modern-block-wrap-prefix)))

;;;; Utility
(defsubst org-modern-block--lbp (p &optional n)
  "Return the line beginning position N at point P."
  (save-excursion (goto-char p) (pos-bol n)))

(defun org-modern-block--prefix (glyph indent)
  "Return GLYPH in the bracket face, padded to end at column INDENT.
The glyph starts at column INDENT-1, so that it replaces the last
indentation character before the block's text."
  (concat (propertize (make-string (max 0 (1- indent)) ?\s) 'face 'default)
          (propertize glyph 'face 'org-modern-block-line)))

;;;; Finding blocks
(defsubst org-modern-block--block-p (el)
  "Return non-nil if EL is an org block element."
  (when-let* ((el) (type (car el)))
    (memq type
          '(center-block comment-block dynamic-block
                         example-block export-block quote-block
                         special-block src-block verse-block))))

(defun org-modern-block--block-at-point (&optional pos)
  "Return the org block element at POS, if any.
Considers both the element at point, and its parent.  Does not consider
affiliated content like title as part of the block."
  (let ((pos (or pos (point))))
    (when-let* ((element (org-element-at-point pos)))
      (when (or (org-modern-block--block-p element)
                (org-modern-block--block-p
                 (setq element (org-element-property :parent element))))
        (unless (< pos (org-element-property :post-affiliated element))
          element)))))

(defsubst org-modern-block--block-beg-end (node)
  "Return a cons of NODE's (BEG . END).
BEG is at the beginning of the #+BEGIN line, and END is at the end of
the #+END line."
  (let* ((bbeg (org-element-property :post-affiliated node)) ; on #+begin
         (bend (save-excursion
                 (goto-char (org-element-property :end node))
                 (skip-chars-backward "\n\t ")
                 (point))))
    (cons bbeg bend)))

(defun org-modern-block--walk-blocks (beg end fun)
  "Walk all org blocks intersecting the region from BEG..END.
FUN is called on each block with the beginning and end positions of the
block (at the beginning and end of the lines containing the header and
footer, respectively).  Note that the first block's beginning may lie
prior to BEG, and the last block's end my fall past END, if either only
partially overlaps the region."
  (save-match-data
    (org-with-wide-buffer
     (goto-char beg)
     (let ((node (org-modern-block--block-at-point)) finished)
       (while (not finished)
         (when node
           (cl-destructuring-bind (bbeg . bend)
               (org-modern-block--block-beg-end node)
             (funcall fun bbeg bend)
             (goto-char bend)
             (when (>= bend end) (setq finished t)))) ; last block
         (unless finished
           (if (re-search-forward org-modern-block--begin-re end t)
               (setq node (org-modern-block--block-at-point))
             (setq finished t))))))))

;;;; Drawing
(defvar-local org-modern-block--revealed nil
  "Marker at the #+BEGIN/#+END line drawn without its bracket.
See `org-modern-block-reveal'.")

(defun org-modern-block--put (beg end prop value)
  "Set our alias of PROP to VALUE from BEG to END."
  (put-text-property beg (min end (point-max))
                     (alist-get prop org-modern-block--props) value))

(defun org-modern-block--clear (beg end)
  "Remove all our properties from BEG to END."
  (remove-text-properties
   beg end (cl-loop for (_ . alias) in org-modern-block--props
                    append (list alias nil))))

(defun org-modern-block--draw-line (indent glyph)
  "Draw GLYPH at the start of the line at point.
INDENT is the block's indentation: when positive, GLYPH is displayed over
that many leading spaces, otherwise it is added as a line prefix."
  (let* ((bol (point))
         (next (1+ (pos-eol)))
         (guide (org-modern-block--prefix org-modern-block-guide indent)))
    (org-modern-block--put bol next 'wrap-prefix guide)
    (cond
     ((and org-modern-block--revealed   ; leave the revealed line bare
           (eql bol (marker-position org-modern-block--revealed))))
     ((= indent 0)
      (org-modern-block--put bol next 'line-prefix glyph))
     ((>= (current-indentation) indent)
      (org-modern-block--put bol (+ bol indent) 'display glyph))
     ((looking-at-p "[ \t]*$")          ; blank line
      ;; Note: we must not reuse strings for blank line display, as
      ;; emacs consolidates stretches of chars with identical display
      ;; property (even multiple newlines).  `guide' is fresh per line.
      (org-modern-block--put bol next 'display (concat guide "\n"))))))

(defun org-modern-block--draw-block (beg end)
  "Draw brackets for the block from BEG to END.
BEG and END are on the block's #+BEGIN and #+END lines, respectively."
  (save-excursion
    (goto-char beg)
    ;; Org flushes font-lock at the #+BEGIN line when (un)folding a
    ;; block, so we get redrawn whenever this changes.
    (let* ((indent (current-indentation))
           (folded (org-fold-folded-p (pos-eol) 'block))
           (begin (org-modern-block--prefix
                   (if folded org-modern-block-folded org-modern-block-begin)
                   indent))
           (end-prefix (org-modern-block--prefix org-modern-block-end indent))
           (beg-bol (pos-bol))
           (end-bol (org-modern-block--lbp end)))
      (goto-char beg-bol)
      (while (progn
               (org-modern-block--draw-line
                indent
                (cond ((= (point) beg-bol) begin)
                      ((= (point) end-bol) end-prefix)
                      (t (org-modern-block--prefix
                          org-modern-block-guide indent))))
               (and (< (point) end-bol) (zerop (forward-line))))))))

(defun org-modern-block--fontify (beg end)
  "Redraw the brackets of all blocks intersecting BEG..END.
Registered with `jit-lock-register'."
  (org-with-wide-buffer
   (with-silent-modifications
     (let (blocks)
       (org-modern-block--walk-blocks
        beg end (lambda (bbeg bend) (push (cons bbeg bend) blocks)))
       (setq blocks (nreverse blocks))
       (org-modern-block--clear
        (org-modern-block--lbp (min beg (or (caar blocks) beg)))
        (org-modern-block--lbp (max end (or (cdar (last blocks)) end)) 2))
       (pcase-dolist (`(,bbeg . ,bend) blocks)
         (org-modern-block--draw-block bbeg bend))))))

;;;; Tracking changes to block structure
(defvar-local org-modern-block--damaged nil
  "Extent (BEG . END-MARKER) of blocks whose header or footer is changing.")

(defun org-modern-block--touches-line-p (pos beg end)
  "Return non-nil if BEG..END intersects the line containing POS."
  (and (<= beg (org-modern-block--lbp pos 2))
       (>= end (org-modern-block--lbp pos))))

(defun org-modern-block--before-change (beg end)
  "Record blocks whose #+BEGIN or #+END line BEG..END is about to change.
Such a change can alter the block's extent or indentation, so the whole
block must be redrawn afterwards."
  (org-modern-block--walk-blocks
   beg end
   (lambda (bbeg bend)
     (when (or (org-modern-block--touches-line-p bbeg beg end)
               (org-modern-block--touches-line-p bend beg end))
       (let ((old org-modern-block--damaged)
             (bend (org-modern-block--lbp bend 2)))
         (setq org-modern-block--damaged
               (cons (min bbeg (or (car old) bbeg))
                     (copy-marker (max bend (or (cdr old) bend)) t)))
         (when old (set-marker (cdr old) nil)))))))

(defun org-modern-block--extend-region (_beg _end _old-len)
  "Extend the jit-lock region over any damaged blocks.
Added to `jit-lock-after-change-extend-region-functions'."
  (when-let* ((damaged org-modern-block--damaged))
    (setq jit-lock-start (min jit-lock-start (car damaged))
          jit-lock-end (max jit-lock-end (cdr damaged)))
    (set-marker (cdr damaged) nil)
    (setq org-modern-block--damaged nil)))

;;;; Revealing the line at point
(defun org-modern-block--edge-line-p ()
  "Return non-nil if point is on the #+BEGIN or #+END line of a block."
  (save-excursion
    (beginning-of-line)
    (and (let ((case-fold-search t))
           (looking-at-p "[ \t]*#\\+\\(?:begin\\|end\\)_"))
         (org-modern-block--block-at-point))))

(defun org-modern-block--reveal ()
  "Hide the bracket on the block header/footer line at point.
Restores the bracket on the previously revealed line, if point left it.
Added to `post-command-hook'."
  (with-demoted-errors "org-modern-block: %S"
    (let ((old (marker-position org-modern-block--revealed))
          (new (and org-modern-block-reveal
                    (org-modern-block--edge-line-p)
                    (pos-bol))))
      (unless (eql old new)
        (set-marker org-modern-block--revealed new)
        (dolist (bol (list old new))
          (when bol
            (org-modern-block--fontify bol (org-modern-block--lbp bol 2))))))))

;;;; Mode
;;;###autoload
(define-minor-mode org-modern-block-mode
  "Draw org-modern style brackets along the left edge of Org blocks."
  :global nil
  :group 'org-modern-block
  (org-with-wide-buffer
   (with-silent-modifications
     (org-modern-block--clear (point-min) (point-max))))
  (if org-modern-block-mode
      (progn
        (setq-local char-property-alias-alist
                    (copy-tree char-property-alias-alist))
        (pcase-dolist (`(,prop . ,alias) org-modern-block--props)
          (cl-pushnew alias (alist-get prop char-property-alias-alist)))
        (add-hook 'before-change-functions
                  #'org-modern-block--before-change nil t)
        (add-hook 'jit-lock-after-change-extend-region-functions
                  #'org-modern-block--extend-region nil t)
        (setq org-modern-block--revealed (make-marker))
        (add-hook 'post-command-hook #'org-modern-block--reveal nil t)
        (jit-lock-register #'org-modern-block--fontify))
    (jit-lock-unregister #'org-modern-block--fontify)
    (remove-hook 'before-change-functions
                 #'org-modern-block--before-change t)
    (remove-hook 'jit-lock-after-change-extend-region-functions
                 #'org-modern-block--extend-region t)
    (remove-hook 'post-command-hook #'org-modern-block--reveal t)
    (setq org-modern-block--revealed nil)
    (kill-local-variable 'char-property-alias-alist)))

(provide 'org-modern-block)
;;; org-modern-block.el ends here
