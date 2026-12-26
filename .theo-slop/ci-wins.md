# CI execution time

One measured opportunity in .github/workflows/test.yml. Use
`make -j2 check` to overlap checkdoc and byte compilation. ERT still depends
on build. Both parallel prerequisites read the source and only build writes
reviewgen.elc.

Ten alternating clean pairs on Cloud Emacs 30.1 give median wall times of
1.421 s serial and 1.108 s parallel. The difference is 0.313 s per check,
or 1.565 aggregate runner seconds across five jobs if each sees the same
saving. Nine pairs favor parallel checks. All 180 test executions pass.
See baseline.json for raw timings. This estimate excludes setup and queue
time. Hosted runner and other Emacs version timings are unmeasured.

The five versions provide distinct coverage. Each job builds once. No
explicit Nix or Cargo build, external package install, source tool build,
or single-job flag appears in the workflow. Checkout and setup-emacs use
release tags matching actions.lock. No additional cache saving is measured.

Push and pull_request can both run for a same-repository PR. There is no
PR concurrency cancellation or job timeout. Canceling superseded PR runs
and bounding hung jobs could limit waste. Neither has a measured saving
for completed checks. The workflow and lock remain unchanged.
