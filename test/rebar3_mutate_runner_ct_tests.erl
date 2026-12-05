-module(rebar3_mutate_runner_ct_tests).

-include_lib("eunit/include/eunit.hrl").

ct_test_() ->
    [
        {timeout, 120, fun timed_out_mutant_leaves_ct_usable/0},
        {timeout, 120, fun failing_suite_kills_mutant/0}
    ].

%% A suite with no timetrap of its own hangs under the mutant until the
%% per-mutant timeout. Killing that run used to take CT's own servers with it,
%% so every later run failed to start.
timed_out_mutant_leaves_ct_usable() ->
    Dir = rebar3_mutate_tmp:dir(),
    {ok, Cwd} = file:get_cwd(),
    Target = mutate_ct_target,
    Suite = mutate_ct_target_SUITE,
    try
        ok = file:set_cwd(Dir),
        Forms = build(Dir, Target, target_source()),
        _ = build(Dir, Suite, suite_source(Target)),
        Spec = {ct, Suite},
        ?assertMatch({ok, _}, rebar3_mutate_runner:run_baseline(Target, Spec, 60000)),
        [Point | _] = rebar3_mutate_ast:mutation_points(Forms, [op_arithmetic]),
        Mutant = rebar3_mutate_ast:apply_mutation(Forms, Point),
        ?assertEqual(timed_out, rebar3_mutate_runner:run_mutant(Target, Mutant, Spec, 5000)),
        ?assertEqual({ok, Dir}, file:get_cwd()),
        ?assertMatch({ok, _}, rebar3_mutate_runner:run_baseline(Target, Spec, 60000))
    after
        ok = file:set_cwd(Cwd),
        [
            begin
                code:purge(M),
                code:delete(M)
            end
         || M <- [Target, Suite]
        ],
        rebar3_mutate_tmp:remove(Dir)
    end.

%% The mutant is loaded in the peer only, so this VM keeps the original.
failing_suite_kills_mutant() ->
    Dir = rebar3_mutate_tmp:dir(),
    {ok, Cwd} = file:get_cwd(),
    Target = mutate_ct_killed,
    Suite = mutate_ct_killed_SUITE,
    try
        ok = file:set_cwd(Dir),
        Forms = build(Dir, Target, target_source()),
        _ = build(Dir, Suite, killing_suite_source(Target)),
        [Point | _] = rebar3_mutate_ast:mutation_points(Forms, [op_arithmetic]),
        Mutant = rebar3_mutate_ast:apply_mutation(Forms, Point),
        ?assertEqual(killed, rebar3_mutate_runner:run_mutant(Target, Mutant, {ct, Suite}, 60000)),
        ?assertEqual(5, Target:add(2, 3))
    after
        ok = file:set_cwd(Cwd),
        [
            begin
                code:purge(M),
                code:delete(M)
            end
         || M <- [Target, Suite]
        ],
        rebar3_mutate_tmp:remove(Dir)
    end.

target_source() ->
    "-export([add/2]).\n"
    "add(A, B) -> A + B.\n".

suite_source(Target) ->
    "-export([all/0, add/1]).\n"
    "all() -> [add].\n"
    "add(_Config) -> wait(" ++ atom_to_list(Target) ++
        ":add(2, 3)).\n"
        "wait(5) -> ok;\n"
        "wait(_) -> timer:sleep(infinity).\n".

killing_suite_source(Target) ->
    "-export([all/0, add/1]).\n"
    "all() -> [add].\n"
    "add(_Config) -> 5 = " ++ atom_to_list(Target) ++ ":add(2, 3).\n".

build(Dir, Module, Body) ->
    true = code:add_patha(Dir),
    File = filename:join(Dir, atom_to_list(Module) ++ ".erl"),
    ok = file:write_file(File, "-module(" ++ atom_to_list(Module) ++ ").\n" ++ Body),
    {ok, Module} = compile:file(File, [{outdir, Dir}, debug_info]),
    code:purge(Module),
    {module, Module} = code:load_file(Module),
    {ok, Module, Forms} = rebar3_mutate_ast:parse_file(File, rebar3_mutate_opts:epp([], [])),
    Forms.
