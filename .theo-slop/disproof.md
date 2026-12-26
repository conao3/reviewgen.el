# Stage 2 independent disproof

Reviewed 699646692ccbe6dbe78ea7c7b4f88a7da43e1e40 on Emacs 30.1.

3 survived / 1 disproved / 0 vetoed

## T1 (survived) Isolate the literal-path Git fixture

tests/reviewgen-tests.el:94-135,146-162

All nine ERT tests passed on Emacs 30.1. With GIT_INDEX_FILE set to /tmp/rg29513/missing/index under a nonexistent parent, only reviewgen-quotes-saved-git-diff-for-literal-path failed. Git could not create index.lock at the add on line 107. Changing default-directory leaves the index override active. The Git helper sets hooks, signing and identity only. The other repository fixtures clear the override in a copied environment.

Define the existing repository macro before its first use and reuse it here. Retain buffer cleanup, both filenames, the unrelated change exclusion and all error checks.

## T2 (survived) Distinguish unsaved edits from an empty diff

tests/reviewgen-tests.el:114-117 and reviewgen.el:121-127,162-169

After commit the disk still matches HEAD. The next edit changes only the buffer. In a fresh run I made buffer-modified-p return nil only during reviewgen for the modified fixture with a prefix argument. All nine tests passed. The intercepted error was "No saved Git diff against HEAD for this file". The later save and external modification checks still ran. A broader override also interfered with save-buffer, so it was unsuitable as a control.

Assert "Save the file before quoting its Git diff" on the second error. Keep the separate empty-diff and reload checks.

## F1 (survived) Skip short backtick runs in block scans

10wh.md and reviewgen.el:73-89,160-181

The only minima are 1 for locations and 3 for excerpts and diffs. A run shorter than the minimum contributes at most that minimum after adding one. The candidate matches longer runs greedily and preserves match data. Keep the location case equivalent and preserve the helper signature.

I byte-compiled both functions in memory on Emacs 30.1. The 10wh harness passed all 512 comparisons and the 750,007-byte case. Across 12 pairs of three scans the geometric mean speedup was 3.180x with a paired log-ratio 95% lower endpoint of 3.032x. Raw times are in disproof.json.

As a countercheck I ran the candidate first for ten scans of 10,000 identical 75-character rows padded with letters. Two isolated single backticks per row gave 27.83 ms original vs 12.86 ms candidate. With no backticks the times were 7.79 vs 8.74 ms and with one triple run 19.39 vs 18.61 ms. Approve only the short-run scanner optimization. No general command latency gain is established.

## CI1 (disproved) Parallel make falls below threshold

ci-wins.md, baseline.json, Makefile and .github/workflows/test.yml

Lint can overlap compilation and test still depends on build. Recomputing the ten clean medians gives 1420.90 / 1107.87 = 1.283x. One pair regresses. These local timings establish neither a deterministic test speedup nor a 1.5x win. Multiplying by five jobs estimates aggregate runner time only. Keep make check.

## Scope and safeguards

T1 and T2 are the audit.json findings. F1 and CI1 identify the measured leads. The other CI notes on overlapping triggers, cancellation and timeouts have no measured benefit and are excluded as speculative. The workflow tags match actions.lock. No workflow or lock change is needed.

The README, declarations and API snapshot agree on the reviewgen feature, group and interactive command (start end &optional include-diff), reviewgen-templates and reviewgen-diff-scope. Preserve their defaults, scope choices, prefix behavior and draft output. Keep all nine tests, including buffer-local scope coverage. No sleep or cancellation victim exists. The five-second file timestamp offset simulates an external edit and must stay.
