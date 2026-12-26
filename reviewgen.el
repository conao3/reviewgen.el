;;; reviewgen.el --- Draft code review comments  -*- lexical-binding: t; -*-

;; Copyright (C) 2020  Naoya Yamashita

;; Author: Naoya Yamashita <conao3@gmail.com>
;; Version: 0.0.1
;; Keywords: tools
;; Package-Requires: ((emacs "25.1"))
;; URL: https://github.com/conao3/reviewgen.el

;; This program is free software: you can redistribute it and/or modify
;; it under the terms of the GNU General Public License as published by
;; the Free Software Foundation, either version 3 of the License, or
;; (at your option) any later version.

;; This program is distributed in the hope that it will be useful,
;; but WITHOUT ANY WARRANTY; without even the implied warranty of
;; MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
;; GNU General Public License for more details.

;; You should have received a copy of the GNU General Public License
;; along with this program.  If not, see <http://www.gnu.org/licenses/>.

;;; Commentary:

;; Use M-x reviewgen in a file buffer to draft a Markdown review comment.
;; Select a region to quote it, or use a prefix argument to also quote
;; the saved file's Git diff against HEAD.


;;; Code:

(require 'cl-lib)
(require 'subr-x)
(require 'vc-git)

(defgroup reviewgen nil
  "Draft code review comments from templates."
  :prefix "reviewgen-"
  :group 'tools
  :link '(url-link :tag "GitHub" "https://github.com/conao3/reviewgen.el"))

(defcustom reviewgen-templates
  '(("Clarify intent" . "Could you explain why this change is needed?")
    ("Add a test" . "Could you add a test for this case?")
    ("Extract a helper" . "Could you extract this logic into a helper?"))
  "Pairs of template names and comment text."
  :type '(alist :key-type (string :tag "Name")
                :value-type (string :tag "Comment")))

(defcustom reviewgen-diff-scope 'head
  "Changes to include when a review draft quotes a Git diff.
The value `head' compares the saved file to HEAD, `staged' compares
the index to HEAD, and `unstaged' compares the saved file to the index."
  :type '(choice (const :tag "Staged and unstaged changes against HEAD" head)
                 (const :tag "Staged changes only" staged)
                 (const :tag "Unstaged changes only" unstaged)))

(defun reviewgen--validate-templates ()
  "Signal a user error if `reviewgen-templates' is not usable."
  (unless reviewgen-templates
    (user-error "Configure at least one review comment template"))
  (unless (condition-case nil
              (cl-list-length reviewgen-templates)
            (wrong-type-argument nil))
    (user-error "Review comment templates must be a list of pairs"))
  (dolist (template reviewgen-templates)
    (unless (and (consp template)
                 (stringp (car template))
                 (not (string-empty-p (car template)))
                 (stringp (cdr template)))
      (user-error "Each review template needs a non-empty name and string comment text"))))

(defun reviewgen--backticks (text minimum)
  "Return a fence longer than any backtick run in TEXT and at least MINIMUM."
  (save-match-data
    ;; Shorter runs cannot lengthen the fence, so skip them.
    (let ((pattern (concat (make-string minimum ?`) "+"))
          (fence-length minimum)
          (offset 0))
      (while (string-match pattern text offset)
        (setq offset (match-end 0)
              fence-length
              (max fence-length (1+ (- offset (match-beginning 0))))))
      (make-string fence-length ?`))))

(defun reviewgen--code-block (text &optional language)
  "Return TEXT as a Markdown code block, optionally tagged with LANGUAGE."
  (let ((fence (reviewgen--backticks text 3)))
    (concat fence language "\n" text
            (unless (string-suffix-p "\n" text) "\n")
            fence "\n")))

(defun reviewgen--git-diff (root file)
  "Return the Git diff in ROOT for relative FILE.
Use `reviewgen-diff-scope' to choose the changes to include."
  (let* ((scope reviewgen-diff-scope)
         (args (pcase scope
                 ('head '("HEAD"))
                 ('staged '("--cached"))
                 ('unstaged nil)
                 (_ (user-error "Unknown Git diff scope: %S"
                                scope))))
         (stderr (make-temp-file "reviewgen-git-")))
    (unwind-protect
        (with-temp-buffer
          (let* ((default-directory root)
                 (status
                  (condition-case nil
                      (apply #'process-file "git" nil (list t stderr) nil
                             "--literal-pathspecs" "diff" "--no-color"
                             "--no-ext-diff" "--no-textconv"
                             (append args (list "--" file)))
                    (file-missing (user-error "Git is unavailable")))))
            (unless (equal status 0)
              (let ((diagnostic
                     (with-temp-buffer
                       (insert-file-contents stderr)
                       (string-trim (buffer-string)))))
                (user-error "Git diff failed: %s"
                            (if (string-empty-p diagnostic)
                                (format "process status %s" status)
                              diagnostic))))
            (when (= (point-min) (point-max))
              (user-error "No %s for this file"
                          (pcase scope
                            ('staged "staged Git diff")
                            ('unstaged "unstaged Git diff")
                            (_ "saved Git diff against HEAD"))))
            (buffer-string)))
      (delete-file stderr))))

;;;###autoload
(defun reviewgen (start end &optional include-diff)
  "Draft a review comment quoting the region between START and END.
Interactively, quote the active region or the current line.  With a
prefix argument INCLUDE-DIFF, also quote the saved file's Git diff
using `reviewgen-diff-scope'.  Select text from `reviewgen-templates'."
  (interactive
   (if (use-region-p)
       (list (region-beginning) (region-end) current-prefix-arg)
     (list (line-beginning-position) (line-end-position) current-prefix-arg)))
  (unless buffer-file-name
    (user-error "Review comments require a file buffer"))
  (reviewgen--validate-templates)
  (let* ((first-pos (min start end))
         (last-pos (max start end))
         (root (vc-git-root buffer-file-name))
         (file (if root (file-relative-name buffer-file-name root)
                 (or (file-remote-p buffer-file-name 'localname)
                     buffer-file-name)))
         (excerpt (buffer-substring-no-properties first-pos last-pos))
         (location
          (save-restriction
            (widen)
            (let ((first (line-number-at-pos first-pos))
                  (last (line-number-at-pos
                         (if (< first-pos last-pos) (1- last-pos) last-pos))))
              (if (= first last)
                  (format "%s:%d" file first)
                (format "%s:%d-%d" file first last)))))
         (location (replace-regexp-in-string "[\n\r]" " " location))
         (fence (reviewgen--backticks location 1))
         (diff (when include-diff
                 (unless root
                   (user-error "This file is outside a Git worktree"))
                 (when (buffer-modified-p)
                   (user-error "Save the file before quoting its Git diff"))
                 (unless (verify-visited-file-modtime (current-buffer))
                   (user-error "Reload the file from disk before quoting its Git diff"))
                 (reviewgen--git-diff root file)))
         (template (completing-read "Review template: " reviewgen-templates
                                    nil t nil nil (caar reviewgen-templates)))
         (comment (assoc template reviewgen-templates)))
    (unless comment
      (user-error "Unknown review template: %S" template))
    (let ((draft (generate-new-buffer "*reviewgen*")))
      (with-current-buffer draft
        (text-mode)
        (insert "File: " fence " " location " " fence "\n\n" (cdr comment))
        (let ((comment-end (point)))
          (insert "\n\n" (reviewgen--code-block excerpt))
          (when diff
            (insert "\n" (reviewgen--code-block diff "diff")))
          (goto-char comment-end)))
      (pop-to-buffer draft))))

(provide 'reviewgen)

;; Local Variables:
;; indent-tabs-mode: nil
;; End:

;;; reviewgen.el ends here
