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

(defmacro reviewgen-tests--with-repo (root &rest body)
  "Run BODY with ROOT bound to an isolated temporary Git worktree."
  (declare (indent 1))
  `(let* ((,root (file-name-as-directory (make-temp-file "reviewgen-test-" t)))
          (default-directory ,root)
          (process-environment (copy-sequence process-environment)))
     (unwind-protect
         (progn
           (dolist (variable '("GIT_DIR" "GIT_COMMON_DIR" "GIT_WORK_TREE"
                               "GIT_INDEX_FILE" "GIT_CONFIG_PARAMETERS"
                               "GIT_CONFIG_COUNT"))
             (setenv variable nil))
           (setenv "GIT_CONFIG_GLOBAL" null-device)
           (setenv "GIT_CONFIG_NOSYSTEM" "1")
           (reviewgen-tests--git "init" "--quiet" "--template=")
           ,@body)
       (delete-directory ,root t))))

(ert-deftest reviewgen-quotes-saved-git-diff-for-literal-path ()
  (reviewgen-tests--with-repo root
    (let ((file "sample [1].txt")
          (other "sample 1.txt")
          (current-prefix-arg '(4))
          source draft)
      (unwind-protect
          (save-window-excursion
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
            (should (equal (cadr (should-error (reviewgen-tests--draft)
                                               :type 'user-error))
                           "Save the file before quoting its Git diff"))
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
        (mapc #'kill-buffer (delq nil (list draft source)))))))

(ert-deftest reviewgen-rejects-invalid-source-and-missing-templates ()
  (with-temp-buffer
    (should-error (reviewgen-tests--draft) :type 'user-error)
    (setq buffer-file-name "/reviewgen-example/plain.txt")
    (let ((reviewgen-templates nil))
      (should-error (call-interactively #'reviewgen) :type 'user-error))
    (let ((current-prefix-arg '(4)))
      (should-error (reviewgen-tests--draft) :type 'user-error))))

(ert-deftest reviewgen-chooses-staged-and-unstaged-diff-scopes ()
  (reviewgen-tests--with-repo root
    (let ((file (expand-file-name "scope.txt" root))
          (current-prefix-arg '(4))
          source drafts)
      (unwind-protect
          (save-window-excursion
            (write-region "committed\n" nil file)
            (reviewgen-tests--git "add" "--" file)
            (reviewgen-tests--git "commit" "--quiet" "-m" "Add fixture")
            (write-region "staged\n" nil file)
            (reviewgen-tests--git "add" "--" file)
            (write-region "working\n" nil file)
            (setq source (find-file-noselect file))
            (dolist (case '((head "committed" "working" "staged")
                            (staged "committed" "staged" "working")
                            (unstaged "staged" "working" "committed")))
              (let ((reviewgen-diff-scope (nth 0 case)))
                (switch-to-buffer source)
                (push (reviewgen-tests--draft) drafts)
                (should (string-match-p "^File: .*scope.txt:1" (buffer-string)))
                (should (string-match-p "^working$" (buffer-string)))
                (should (string-match-p
                         (format "^-%s\n[+]%s$" (nth 1 case) (nth 2 case))
                         (buffer-string)))
                (should-not (string-match-p (format "^[-+]%s$" (nth 3 case))
                                            (buffer-string))))))
        (mapc #'kill-buffer (if source (cons source drafts) drafts))))))

(ert-deftest reviewgen-quotes-staged-addition-before-first-commit ()
  (reviewgen-tests--with-repo root
    (let ((file (expand-file-name "new.txt" root))
          (current-prefix-arg '(4))
          source draft)
      (unwind-protect
          (save-window-excursion
            (write-region "initial content\n" nil file)
            (reviewgen-tests--git "add" "--" file)
            (setq source (find-file-noselect file))
            (switch-to-buffer source)
            (let ((reviewgen-diff-scope 'unstaged))
              (should (equal (cadr (should-error (reviewgen-tests--draft)
                                                 :type 'user-error))
                             "No unstaged Git diff for this file")))
            (let ((reviewgen-diff-scope 'invalid))
              (should (equal (cadr (should-error (reviewgen-tests--draft)
                                                 :type 'user-error))
                             "Unknown Git diff scope: invalid")))
            (let ((reviewgen-diff-scope 'staged))
              (setq draft (reviewgen-tests--draft))
              (should (string-match-p "^[+]initial content$" (buffer-string)))))
        (mapc #'kill-buffer (delq nil (list draft source)))))))

(ert-deftest reviewgen-empty-diff-uses-buffer-local-scope ()
  (reviewgen-tests--with-repo root
    (write-region "initial content\n" nil "new.txt")
    (reviewgen-tests--git "add" "--" "new.txt")
    (with-temp-buffer
      (setq-local reviewgen-diff-scope 'unstaged)
      (should (equal (cadr (should-error (reviewgen--git-diff root "new.txt")
                                         :type 'user-error))
                     "No unstaged Git diff for this file")))))

(ert-deftest reviewgen-keeps-git-diagnostics-out-of-patches ()
  (let ((reviewgen-diff-scope 'head))
    (dolist (case '(("patch\n" "warning\n" 0 nil)
                    ("" "warning\n" 0 "No saved Git diff against HEAD for this file")
                    ("" "failure\n" 128 "Git diff failed: failure")
                    ("" "" 128 "Git diff failed: process status 128")))
      (let (stderr)
        (cl-letf (((symbol-function 'process-file)
                   (lambda (_program _in destination _display &rest _args)
                     (setq stderr (cadr destination))
                     (insert (nth 0 case))
                     (write-region (nth 1 case) nil stderr nil 'silent)
                     (nth 2 case))))
          (if (nth 3 case)
              (should (equal (cadr (should-error
                                    (reviewgen--git-diff default-directory "fixture")
                                    :type 'user-error))
                             (nth 3 case)))
            (should (equal (reviewgen--git-diff default-directory "fixture")
                           "patch\n"))))
        (should-not (file-exists-p stderr))))))

(ert-deftest reviewgen-rejects-malformed-template-configuration ()
  (with-temp-buffer
    (setq buffer-file-name "/reviewgen-example/plain.txt")
    (dolist (case '(("malformed" . "Review comment templates must be a list of pairs")
                    ((("Test" . "Valid") . invalid)
                     . "Review comment templates must be a list of pairs")
                    ((("Test" . 42))
                     . "Each review template needs a non-empty name and string comment text")
                    ((("" . "Unused"))
                     . "Each review template needs a non-empty name and string comment text")))
      (let ((reviewgen-templates (car case)))
        (cl-letf (((symbol-function 'completing-read)
                   (lambda (&rest _) (ert-fail "Template prompt opened"))))
          (should (equal (cadr (should-error (call-interactively #'reviewgen)
                                             :type 'user-error))
                         (cdr case))))))))

;; Local Variables:
;; indent-tabs-mode: nil
;; End:

;;; reviewgen-tests.el ends here
