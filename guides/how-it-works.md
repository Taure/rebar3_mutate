# How it works

What gets mutated, how each module is run and scored, and the limits.

## Mutation Operators

| Operator | Mutations |
|----------|-----------|
| `op_arithmetic` | `+` <-> `-`, `*` <-> `div`, `rem` -> `div` |
| `op_relational` | `>` <-> `<`, `>=` <-> `=<`, `=:=` <-> `=/=`, `==` <-> `/=` |
| `op_boolean` | `andalso` <-> `orelse`, `true` <-> `false` |
| `op_return_value` | `ok` <-> `error` atoms and tuples |
| `op_statement_delete` | Replace function calls with `ok` |
| `op_constant` | Integer N -> N+1, N-1, 0 |
| `op_negate_condition` | Wrap `andalso`/`orelse` with `not`, remove existing `not` |
| `op_list` | `++` <-> `--`, `hd` <-> `tl` (including `erlang:hd/1` and `erlang:tl/1`) |

Only function bodies defined in the module's own source are mutated. Attributes carry no runtime behaviour, so mutating a `-spec` type atom or an `-export` arity produces a mutant that is either inert or a guaranteed compile error. Test functions (`*_test/0`, `*_test_/0`) and anything pulled in from an include are skipped for the same reason. The scaffolding of logger macro calls (`?LOG_*` and `?LOG` from `kernel/include/logger.hrl`) is skipped: the expansion's level, line and location constants and its `logger:allow/2` case are not something a test can observe. The arguments you pass are mutated as usual, so a call or expression inside a log report, or a level given as an expression, still produces mutants.

## Baseline

Before mutating a module, the plugin runs its tests unmutated:

- **green** -- proceed, and use the measured suite time to sanity-check `--timeout`
- **red** -- fail the run; a mutation score computed against a failing suite is meaningless, because every mutant reads as killed
- **not repeatable** -- the suite must pass twice before mutating and once more after the last mutant; if either run fails, the module fails the run like a red baseline. A suite that leaves state behind (a database row, a registered name, a started application) would otherwise fail every run after the first and make every mutant, even an unchanged one, read as killed. Every module's suite therefore runs N + 3 times for N mutants, mapped or not. A module with no mutation points (for example none in the `--diff` range) is not run at all
- **no tests** -- skip the module and report it as skipped rather than scoring it 0%

## Timeouts

A mutant whose tests run past `--timeout` is recorded as timed out, and its test run is stopped before the next mutant loads.

Each Common Test run, the baselines included, runs in a fresh peer node with this VM's code path and `erl`, and the mutant is loaded only there. The node is stopped after every run, so CT's own servers and working directory never reach the next run. State outside the node, such as database rows, files or a fixed port, can. The node starts with `-boot no_dot_erlang`, so `~/.erlang` is not read, and its stderr is discarded. A mutant that halts the node counts as killed. Starting the node adds about 150 ms per run.

Each EUnit run is given a group leader of its own, and every EUnit run its own EUnit server, so test processes and anything they spawn inherit that group leader, directly or through EUnit's per-test group leaders. When the run ends, the plugin kills every process started during the run whose group leader chain leads back to the run, or ends at a group leader that was started during the run and has since exited (EUnit stops a test's group leader when the test ends, leaving unlinked helpers pointing at it), and waits for them to exit. A test blocked in its own code (for example waiting on the database) is stopped before the next mutant's run. The sweep is best effort: a process in test or dependency code that keeps replacing itself with a new process can stay ahead of it. A process outside the run that is linked to a process the sweep kills, and does not trap exits, is taken down with it. Processes a test started under an application are not part of the run and are left alone, except that restoring the original module kills any process still running mutant code.

## Progress Indicator

During execution, a per-mutant progress indicator is printed to stderr:

- `.` -- killed
- `S` -- survived
- `T` -- timed out
- `E` -- compile error
- `-` -- skipped

## Interpreting Results

The plugin reports:

- **Killed** -- tests caught the mutation (good)
- **Survived** -- tests did not catch the mutation (indicates a gap)
- **Timed out** -- tests hung on the mutation
- **Compile error** -- mutation produced invalid code
- **Skipped** -- the mutant could not be evaluated, for example because it could not be loaded or the worker compiling it crashed (reason `{worker_crash, Reason}`)

The **mutation score** is `killed / (killed + survived + timed out)`. Compile errors and skipped mutants never ran a test, so they are excluded from the denominator. This is the same number `--min-score` gates on.

## Known Limitations

The plugin cannot mutate itself. It swaps modules in the one code server it
shares with the code under test, so a mutant of one of its own modules would
replace code the run is executing; restoring the original then has to purge a
version a live process is using, which kills that process. Its own modules are
reported as skipped with the reason `self_mutation`.

If your EUnit tests live outside the `<module>_tests.erl` convention (for example one central `myapp_tests.erl` for the whole app), the plugin cannot associate them with the module under test. Such modules are reported as skipped rather than scored, so the number stays honest, but they are not covered. Tracked in [#13](https://github.com/Taure/rebar3_mutate/issues/13); coverage-guided test selection is the fix. Colocated `<module>_tests.erl` files and Common Test suites are unaffected.
