;;; reviewgen-tests.el --- Test definitions for reviewgen  -*- lexical-binding: t; -*-

;; Copyright (C) 2019  Naoya Yamashita

;; Author: Naoya Yamashita <conao3@gmail.com>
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

;; Test definitions for `reviewgen'.


;;; Code:

(require 'cl-lib)
(require 'ert)
(require 'reviewgen)

(defun reviewgen-tests--draft ()
  "Run the interactive command with a deterministic template."
  (let ((reviewgen-templates '(("Test" . "Please add coverage."))))
    (cl-letf (((symbol-function 'completing-read)
               (lambda (&rest _) "Test")))
      (call-interactively #'reviewgen)
      (current-buffer))))

(ert-deftest reviewgen-current-line-and-independent-drafts ()
  (let ((source (generate-new-buffer " *reviewgen-source*"))
        first second)
    (unwind-protect
        (save-window-excursion
          (switch-to-buffer source)
          (setq buffer-file-name "/reviewgen-example/invoice.py")
          (insert "header\nsubtotal = sum(items)\nfooter\n")
          (goto-char (point-min))
          (forward-line 1)
          (setq first (reviewgen-tests--draft))
          (should (equal (buffer-string)
                         (concat "File: ` /reviewgen-example/invoice.py:2 `\n\n"
                                 "Please add coverage.\n\n"
                                 "```\nsubtotal = sum(items)\n```\n")))
          (insert " Include rounding.")
          (switch-to-buffer source)
          (setq second (reviewgen-tests--draft))
          (should-not (eq first second))
          (with-current-buffer first
            (should (string-match-p "Include rounding" (buffer-string)))))
      (mapc #'kill-buffer (delq nil (list first second source))))))

(ert-deftest reviewgen-narrowed-region-and-markdown-fences ()
  (let ((source (generate-new-buffer " *reviewgen-source*"))
        (transient-mark-mode t)
        draft)
    (unwind-protect
        (save-window-excursion
          (switch-to-buffer source)
          (setq buffer-file-name "/reviewgen-example/a`b.md")
          (insert "header\nquoted\n```\nfooter\n")
          (goto-char (point-min))
          (forward-line 1)
          (narrow-to-region (point) (point-max))
          (push-mark (point) t t)
          (forward-line 2)
          (setq draft (reviewgen-tests--draft))
          (should (equal (buffer-string)
                         (concat "File: `` /reviewgen-example/a`b.md:2-3 ``\n\n"
                                 "Please add coverage.\n\n"
                                 "````\nquoted\n```\n````\n"))))
      (mapc #'kill-buffer (delq nil (list draft source))))))

(defun reviewgen-tests--git (&rest args)
  "Run Git with ARGS in the test worktree."
  (with-temp-buffer
    (unless (equal 0 (apply #'call-process "git" nil '(t t) nil
                            "-c" "core.hooksPath=/dev/null"
                            "-c" "commit.gpgsign=false"
                            "-c" "user.name=Review Test"
                            "-c" "user.email=review@example.com" args))
      (error "Git failed: %s" (buffer-string)))))

(ert-deftest reviewgen-quotes-saved-git-diff-for-literal-path ()
  (let* ((default-directory
          (file-name-as-directory (make-temp-file "reviewgen-test-" t)))
         (root default-directory)
         (file "sample [1].txt")
         (other "sample 1.txt")
         (current-prefix-arg '(4))
         source draft)
    (unwind-protect
        (save-window-excursion
          (reviewgen-tests--git "init" "--quiet")
          (write-region "original\n" nil file)
          (write-region "other\n" nil other)
          (reviewgen-tests--git "add" "--" file other)
          (setq source (find-file-noselect file))
          (switch-to-buffer source)
          (let ((failure (should-error (reviewgen-tests--draft)
                                       :type 'user-error)))
            (should (string-prefix-p "Git diff failed: " (cadr failure))))
          (reviewgen-tests--git "commit" "--quiet" "-m" "Add fixtures")
          (should-error (reviewgen-tests--draft) :type 'user-error)
          (erase-buffer)
          (insert "changed\n")
          (should-error (reviewgen-tests--draft) :type 'user-error)
          (let ((require-final-newline nil))
            (save-buffer))
          (write-region "unrelated\n" nil (expand-file-name other root))
          (goto-char (point-min))
          (setq draft (reviewgen-tests--draft))
          (should (string-prefix-p "File: ` sample [1].txt:1 `" (buffer-string)))
          (should (string-match-p "```diff\n" (buffer-string)))
          (should (string-match-p "^-original\n[+]changed$" (buffer-string)))
          (should-not (string-match-p "unrelated" (buffer-string)))
          (switch-to-buffer source)
          (write-region "changed externally\n" nil file)
          (set-file-times file (time-add (visited-file-modtime) 5))
          (let ((failure (should-error (reviewgen-tests--draft)
                                       :type 'user-error)))
            (should (equal (cadr failure)
                           "Reload the file from disk before quoting its Git diff"))))
      (mapc #'kill-buffer (delq nil (list draft source)))
      (delete-directory root t))))

(ert-deftest reviewgen-rejects-invalid-source-and-missing-templates ()
  (with-temp-buffer
    (should-error (reviewgen-tests--draft) :type 'user-error)
    (setq buffer-file-name "/reviewgen-example/plain.txt")
    (let ((reviewgen-templates nil))
      (should-error (call-interactively #'reviewgen) :type 'user-error))
    (let ((current-prefix-arg '(4)))
      (should-error (reviewgen-tests--draft) :type 'user-error))))

;; Local Variables:
;; indent-tabs-mode: nil
;; End:

;;; reviewgen-tests.el ends here
