# rebar3_mutate

rebar3_mutate is a mutation testing plugin for rebar3 that shows which code your tests run without checking.

[![Hex.pm](https://img.shields.io/hexpm/v/rebar3_mutate.svg)](https://hex.pm/packages/rebar3_mutate)
[![Docs](https://img.shields.io/badge/hex-docs-blue.svg)](https://hexdocs.pm/rebar3_mutate)
[![CI](https://github.com/Taure/rebar3_mutate/actions/workflows/ci.yml/badge.svg)](https://github.com/Taure/rebar3_mutate/actions/workflows/ci.yml)
[![License](https://img.shields.io/hexpm/l/rebar3_mutate.svg)](LICENSE)

## What is rebar3_mutate?

It makes small changes to your code (mutants), such as `+` to `-` or `100`
to `101`, and runs your tests against each one. A mutant the tests still pass
on is a gap in the tests that line coverage does not show. It is the Erlang
counterpart to PIT (Java), Stryker (JavaScript, .NET) and mutmut (Python).

```erlang
discount(Total) when Total >= 100 -> Total - 10;
discount(Total) -> Total.
```

Tested with `discount(150)` and `discount(50)`, the module has full line
coverage. Mutation testing finds that nothing tests the boundary:

```
$ rebar3 mutate -s 80
shop: 8 mutation points found
SS......
============================================================
Module: shop (8 mutants: 6 killed, 2 survived, 0 timed out)
Score:  75.0% (6 killed of 8 testable)

Surviving mutants:
  shop.erl:line 4 [op_constant] 100 -> 101
  shop.erl:line 4 [op_constant] 100 -> 99
============================================================


Overall: 6/8 mutants killed (75.0%)
Mutation score 75.0% is below minimum 80.0%
```

## Quick start

1. Add the plugin to `rebar.config`:

   ```erlang
   {project_plugins, [{rebar3_mutate, "~> 0.6"}]}.
   ```

2. Keep each module's EUnit tests in `<module>_tests`, or its Common Test
   suite in `<module>_SUITE` and run with `-f ct`.

3. Run it, on everything or on what a branch changed:

   ```shell
   rebar3 mutate
   rebar3 mutate --diff origin/main --min-score 80
   ```

## Why rebar3_mutate

- **Diff mode** - `--diff origin/main` mutates only the lines a change
  touched, fast enough for every pull request.
- **Scores you can trust** - a red or non-repeatable baseline fails the run,
  a module without tests is reported as skipped instead of 0%, and compile
  errors are left out of the score.
- **EUnit and Common Test** - each Common Test run gets a fresh peer node, and
  EUnit runs are swept for leftover processes before the next mutant.
- **Mutants worth reading** - only function bodies are mutated; specs,
  exports, test functions, includes and logger macro scaffolding are skipped.
- **A CI gate** - `--min-score` fails the build, `--format json` feeds other
  tools, and [erlang-ci](https://github.com/Taure/erlang-ci) ships a ready-made
  `mutate` action.
- **Integration tests count** - map a module to the test modules that
  exercise it, so it is scored against them as well as its own tests.

## Documentation

On [HexDocs](https://hexdocs.pm/rebar3_mutate):

- [Usage](guides/usage.md): every flag, `rebar.config` options and the CI action
- [How it works](guides/how-it-works.md): operators, baseline, timeouts, scoring and known limitations

Requires OTP 27 or later. Release notes are on
[GitHub Releases](https://github.com/Taure/rebar3_mutate/releases).
Questions go to the [Erlang Slack](https://erlef.org/slack-invite/erlanger).

## Licence

MIT. See [LICENSE](LICENSE).
