# Stage 1 audit

Full scope covers reviewgen.el, all nine ERT tests in tests/reviewgen-tests.el,
the Makefile and the pre-commit hook. See baseline.json for clean build times.
All 90 serial test executions passed. No intermittent failures appeared.

## T1. The literal-path fixture inherits the caller's Git index

At tests/reviewgen-tests.el:94-135 the test sets up and removes a temporary
repository independently of reviewgen-tests--with-repo (146-162). Changing
the working directory leaves Git environment overrides in effect.

With a nonexistent parent for the index, this command exits 1. Only
reviewgen-quotes-saved-git-diff-for-literal-path fails. Git cannot create
index.lock at the add on line 107. A writable external index could receive
fixture entries. Use the existing isolated fixture and retain both filenames.

    GIT_INDEX_FILE=/tmp/rg27000/nonexistent/index emacs -Q --batch -L . -l tests/reviewgen-tests.el -f ert-run-tests-batch-and-exit

## T2. The unsaved edit assertion accepts the empty diff error

At tests/reviewgen-tests.el:114-117 the on-disk file matches HEAD for both
calls. The second call accepts any user-error. Without the modified-buffer
guard, Git returns an empty diff and the assertion still passes. This
temporary mutation passes all nine tests (exit 0).

    sed '/(when (buffer-modified-p)/,+1d' reviewgen.el > /tmp/rg27000/reviewgen.el
    emacs -Q --batch -L /tmp/rg27000 -l tests/reviewgen-tests.el -f ert-run-tests-batch-and-exit

Assert the message "Save the file before quoting its Git diff" or create a
saved change before making the unsaved edit.

## Retain coverage

No whole test is vacuous. The buffer-local scope test exercises a binding
that the dynamically bound matrix does not cover. The draft and Git helpers
control completion and Git configuration. No redundant wrappers, comments
repeating code, dead legacy paths, fixed sleeps or confirmed production bugs
were identified. No deletion is proposed.
