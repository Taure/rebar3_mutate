-module(rebar3_mutate_runner_ct_tests).

-include_lib("eunit/include/eunit.hrl").

ct_test_() ->
    [
        {timeout, 120, fun timed_out_mutant_leaves_ct_usable/0},
        {timeout, 120, fun failing_suite_kills_mutant/0},
        {timeout, 120, fun halted_node_kills_mutant/0},
        {timeout, 120, fun utf8_on_stderr_keeps_baseline/0},
        {timeout, 120, fun failed_peer_boot_fails_baseline/0}
    ].

%% A suite with no timetrap of its own hangs under the mutant until the
%% per-mutant timeout. Killing that run used to take CT's own servers with it,
%% so every later run failed to start.
timed_out_mutant_leaves_ct_usable() ->
    in_dir(mutate_ct_target, fun hanging_suite/1, fun(Dir, Target, Forms, Spec) ->
        ?assertMatch({ok, _}, rebar3_mutate_runner:run_baseline(Target, Spec, 60000)),
        ?assertEqual(timed_out, rebar3_mutate_runner:run_mutant(Target, mutant(Forms), Spec, 5000)),
        ?assertEqual({ok, Dir}, file:get_cwd()),
        ?assertMatch({ok, _}, rebar3_mutate_runner:run_baseline(Target, Spec, 60000))
    end).

%% The mutant is loaded in the peer only, so this VM keeps the original.
failing_suite_kills_mutant() ->
    in_dir(mutate_ct_killed, fun killing_suite/1, fun(_Dir, Target, Forms, Spec) ->
        ?assertEqual(killed, rebar3_mutate_runner:run_mutant(Target, mutant(Forms), Spec, 60000)),
        ?assertEqual(5, Target:add(2, 3))
    end).

halted_node_kills_mutant() ->
    in_dir(mutate_ct_halt, fun halting_suite/1, fun(_Dir, Target, Forms, Spec) ->
        ?assertEqual(killed, rebar3_mutate_runner:run_mutant(Target, mutant(Forms), Spec, 60000)),
        ?assertMatch({ok, _}, rebar3_mutate_runner:run_baseline(Target, Spec, 60000))
    end).

%% The peer's stderr shared its control channel, so a UTF-8 lead byte written
%% there by a test or a program it started broke the run.
utf8_on_stderr_keeps_baseline() ->
    in_dir(mutate_ct_stderr, fun stderr_suite/1, fun(_Dir, Target, _Forms, Spec) ->
        ?assertMatch({ok, _}, rebar3_mutate_runner:run_baseline(Target, Spec, 60000))
    end).

failed_peer_boot_fails_baseline() ->
    in_dir(mutate_ct_boot, fun killing_suite/1, fun(_Dir, Target, _Forms, Spec) ->
        true = os:putenv("ERL_FLAGS", "+P bogus"),
        try
            ?assertMatch(
                {failed, {peer_not_started, _}},
                rebar3_mutate_runner:run_baseline(Target, Spec, 60000)
            )
        after
            os:unsetenv("ERL_FLAGS")
        end
    end).

in_dir(Target, SuiteSource, Check) ->
    Dir = rebar3_mutate_tmp:dir(),
    {ok, Cwd} = file:get_cwd(),
    Suite = list_to_atom(atom_to_list(Target) ++ "_SUITE"),
    try
        ok = file:set_cwd(Dir),
        Forms = build(Dir, Target, target_source()),
        _ = build(Dir, Suite, SuiteSource(Target)),
        Check(Dir, Target, Forms, {ct, Suite})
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

mutant(Forms) ->
    [Point | _] = rebar3_mutate_ast:mutation_points(Forms, [op_arithmetic]),
    rebar3_mutate_ast:apply_mutation(Forms, Point).

target_source() ->
    "-export([add/2]).\n"
    "add(A, B) -> A + B.\n".

hanging_suite(Target) ->
    suite(
        "check(" ++ call(Target) ++
            ").\n"
            "check(5) -> ok;\n"
            "check(_) -> timer:sleep(infinity).\n"
    ).

killing_suite(Target) ->
    suite("5 = " ++ call(Target) ++ ".\n").

halting_suite(Target) ->
    suite(
        "check(" ++ call(Target) ++
            ").\n"
            "check(5) -> ok;\n"
            "check(_) -> erlang:halt(0).\n"
    ).

stderr_suite(Target) ->
    suite(
        "io:format(standard_error, \"caf~ts~n\", [[16#E9]]),\n"
        "    Port = open_port({spawn, \"printf '\\\\303\\\\244\\\\n' >&2\"}, [exit_status]),\n"
        "    receive {Port, {exit_status, 0}} -> ok end,\n"
        "    5 = " ++ call(Target) ++ ".\n"
    ).

suite(Body) ->
    "-export([all/0, add/1]).\n"
    "all() -> [add].\n"
    "add(_Config) -> " ++ Body.

call(Target) ->
    atom_to_list(Target) ++ ":add(2, 3)".

build(Dir, Module, Body) ->
    true = code:add_patha(Dir),
    File = filename:join(Dir, atom_to_list(Module) ++ ".erl"),
    ok = file:write_file(File, "-module(" ++ atom_to_list(Module) ++ ").\n" ++ Body),
    {ok, Module} = compile:file(File, [{outdir, Dir}, debug_info]),
    code:purge(Module),
    {module, Module} = code:load_file(Module),
    {ok, Module, Forms} = rebar3_mutate_ast:parse_file(File, rebar3_mutate_opts:epp([], [])),
    Forms.
