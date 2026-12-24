# Usage

Every flag, the `rebar.config` options and the CI action.

## Running it

Run against all modules:

```shell
rebar3 mutate
```

Target specific modules:

```shell
rebar3 mutate -m my_module,my_other_module
```

Exclude modules:

```shell
rebar3 mutate -x generated_module,test_helper
```

Select specific operators:

```shell
rebar3 mutate -o op_arithmetic,op_boolean
```

Set a per-mutant timeout:

```shell
rebar3 mutate -t 10000
```

Use Common Test instead of EUnit:

```shell
rebar3 mutate -f ct
```

Each module runs `<module>_SUITE` by default. Override it with `--suite`:

```shell
rebar3 mutate -f ct --suite my_integration_SUITE
```

Enforce a minimum score in CI:

```shell
rebar3 mutate -s 80
```

Output JSON for CI integration:

```shell
rebar3 mutate --format json
```

Control parallelism:

```shell
rebar3 mutate -w 4
```

Only mutate lines changed since a base ref (fast enough to run on every PR):

```shell
rebar3 mutate --diff origin/main
```

## In CI

[`Taure/erlang-ci`](https://github.com/Taure/erlang-ci) ships a ready-made action:

```yaml
- uses: Taure/erlang-ci/mutate@v2.14.5
  with:
    min-score: '80'
    diff: 'true'
    diff-base: 'origin/main'
```

## Options

| Flag | Short | Description | Default |
|------|-------|-------------|---------|
| `--module` | `-m` | Target module(s), comma-separated | all |
| `--exclude` | `-x` | Modules to exclude, comma-separated | none |
| `--operators` | `-o` | Mutation operators to use, comma-separated | all |
| `--timeout` | `-t` | Per-mutant timeout in milliseconds | 5000 |
| `--test-framework` | `-f` | Test framework: `eunit` or `ct` | eunit |
| `--suite` | | Common Test suite to run | `<module>_SUITE` |
| `--min-score` | `-s` | Minimum mutation score (0-100), fail if below | none |
| `--format` | | Output format: `console` or `json` | console |
| `--workers` | `-w` | Workers used to compile mutants in parallel | scheduler count |
| `--diff` | `-d` | Only mutate lines changed since a base ref (e.g. `origin/main`) | none |

`--workers` parallelises mutant *compilation* only. Mutants are loaded and tested one at a time, because the code server holds at most two versions of a module.

## Configuration

Options that belong to the project rather than to one run go in a `mutate` section of `rebar.config`.

### Extra EUnit test modules

By default a module is scored against its own tests only: `<module>_tests` and any test functions it exports. A module whose behaviour is exercised by integration test modules then scores close to 0% although those suites kill its mutants. Map it to the test modules that count for it:

```erlang
{mutate, [
    {eunit_tests, #{
        kura_repo_worker => [kura_integration_assoc_tests],
        kura_preloader => [kura_integration_assoc_tests, kura_sandbox_tests]
    }}
]}.
```

For a mapped module the baseline and every mutant run `eunit:test([Module | ExtraTestModules], [no_tty])`, so the module's own tests still count. Unmapped modules behave as before, apart from the repeatability check in [Baseline](how-it-works.md#baseline). The mapping only applies with `-f eunit`; with `-f ct` it is ignored with a warning.

The config is validated before anything runs. Each of these stops the run with an error rather than being skipped, so a green score always means the listed tests ran:

- an unknown or repeated key
- a non-atom module name, or a value that is not a non-empty list
- a source or test module that is not on the code path
- a test module listed twice for the same module
- a module's own name or its own `<module>_tests`, which eunit already runs, or both `x` and `x_tests`
- a test module that contributes no eunit tests (no exported `*_test/0` or `*_test_/0` in it or in its `_tests` module)

Mutants are tested one at a time. The mapped suites must also be repeatable, each run cleaning up after itself; the plugin checks that (see [Baseline](how-it-works.md#baseline)) and fails the module if not.
