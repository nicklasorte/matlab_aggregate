classdef test_part2_draw_sets_rev1 < matlab.unittest.TestCase
    %TEST_PART2_DRAW_SETS_REV1 The zone from several sets of draws, and the checks added with it (RT-42 to RT-48).
    %   Made-up data only. Needs matlab_single_entry.
    %   Run with: runtests('test_part2_draw_sets_rev1')

    properties
        Tmp
    end
    methods (TestClassSetup)
        function paths(tc)
            p = agg_test_case_rev1("paths");
            tc.assumeNotEmpty(p, "matlab_single_entry not found");
            for f = p
                tc.applyFixture(matlab.unittest.fixtures.PathFixture(f));
            end
        end
    end
    methods (TestMethodSetup)
        function temp(tc)
            tc.Tmp = string(tc.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
        end
    end
    methods
        function [rev, csd] = made(tc, place, num_sets)
            % Rev116 with 14 dBm/MHz: with 5 sets the zones differ (41 to
            % 48 km), and the longest list isn't the one of the set with
            % the largest zone
            [rev, csd] = mc_test_folder_rev1(fullfile(tc.Tmp, place), "Rev116", sites="K1", run=struct(mc_draw_sets=num_sets, bs_eirp_dbm_mhz=14));
        end
        function r = saved(~, rev)
            r = load(fullfile(rev, "K1", "K1_part2_result.mat")).part2_result;
        end
    end

    methods (Test)
        % ---- The joining rule, by hand
        function zone_moves_out_until_every_set_passes(tc)
            % The table in PLAN_PART2_MONTE_CARLO.md. Zones 10, 12, 11. At
            % 12 km the lists are 3, 2, and 3 long: 3 off, and set 3 needs
            % 4, so it fails. At 13 km they are 3, 2, 4: 4 off, all pass
            count = @(d) [3 2 3 + (d >= 13)];
            z = aggregate_zone_sets_rev2(1, [10 12 11], 1, 16, @(d) (1:6).' <= count(d), @(off, d) deal(sum(off) >= [2 2 4], zeros(1, 1, 3)));
            tc.verifyEqual(z.status, "protected");
            tc.verifyEqual([z.zone_km, z.moved_km], [13 1]);
            tc.verifyEqual(z.off, [true(4, 1); false(2, 1)]);
            tc.verifyEqual(z.tried_km, [12; 13]);
            tc.verifyEqual(z.tried_pass, [true true false; true true true]);
        end
        function zone_is_the_largest_when_every_set_passes_there(tc)
            % 12 km, and the longest list there: 3
            z = aggregate_zone_sets_rev2(1, [10 12 11], 1, 16, @(d) (1:6).' <= [3 2 3], @(off, d) deal(sum(off) >= [2 2 3], zeros(1, 1, 3)));
            tc.verifyEqual([z.zone_km, z.moved_km, sum(z.off)], [12 0 3]);
        end
        function one_set_not_protected_means_the_site_is_not(tc)
            z = aggregate_zone_sets_rev2(1, [10 NaN 11], 1, 16, @(d) error("not called"), @(off, d) error("not called"));
            tc.verifyEqual({z.status, z.zone_km}, {"not_protected", NaN});
            tc.verifyEmpty(z.tried_km);
        end
        function no_set_needs_a_zone(tc)
            z = aggregate_zone_sets_rev2(1, [0 0], 1, 16, @(d) false(3, 2), @(off, d) deal([true true], zeros(1, 1, 2)));
            tc.verifyEqual({z.status, z.zone_km, any(z.off)}, {"no_zone_needed", 0, false});
        end
        function moving_out_stops_at_the_longest_distance(tc)
            % Steps of 4 from 7 km, longest 12: 7, 11, then 12 and not 15
            z = aggregate_zone_sets_rev2(1, [7 3], 4, 12, @(d) true(2, 2), @(off, d) deal([true, d == 12], zeros(1, 1, 2)));
            tc.verifyEqual(z.tried_km, [7; 11; 12]);
            tc.verifyEqual([z.zone_km, z.moved_km], [12 5]);
            z = aggregate_zone_sets_rev2(1, [7 3], 4, 12, @(d) true(2, 2), @(off, d) deal([true, false], zeros(1, 1, 2)));
            tc.verifyEqual({z.status, z.zone_km}, {"not_protected", NaN});     % it ends, whatever the check says
        end
        function lists_of_several_antennas_are_joined(tc)
            % Set 1's antennas ask for towers 1 and 2, set 2's for 1 and 4:
            % the site's list is 1, 2, and 4
            z = aggregate_zone_sets_rev2(1, [5 5], 1, 16, @(d) [1 1; 1 0; 0 0; 0 1] == 1, @(off, d) deal([true true], zeros(2, 1, 2)));
            tc.verifyEqual(z.off, [true; true; false; true]);
        end

        % ---- Draws of each set
        function set_1_keeps_the_earlier_draws(tc)
            % SHA-256 of the text for 7, 3, K1, worked out in Python from
            % the layout in stable_hash_rev1: seed 2049122854, stream
            % 65779125296. Set 2 adds the number 2: 1484756218, 6339839248
            k = mc_draw_key_rev2(1, 7, 3, "K1");
            tc.verifyEqual([k.seed, k.stream_base], [2049122854, 65779125296]);
            tc.verifyEqual(k.text, "agg-draws-1|7|3|K1");
            k = mc_draw_key_rev2(1, 7, 3, ["K1", "K2"], 1:5);
            tc.verifySize(k, [5 2]);
            tc.verifyEqual([k(:, 1).draw_set], 1:5);
            tc.verifyEqual([k(1, 1).seed, k(2, 1).seed, k(2, 1).stream_base], [2049122854, 1484756218, 6339839248]);
            tc.verifyEqual(height(unique([[k.seed].', [k.stream_base].'], "rows")), 10);
            tc.verifyEqual(numel(unique([k.text])), 10);
            tc.verifyError(@() mc_draw_key_rev2(1, 7, 3, "K1", [1 2 2]), "agg:DrawKey");
            tc.verifyError(@() mc_draw_key_rev2(1, 7, 3, "K1", 0), "agg:DrawKey");
        end

        % ---- The search with distances asked for early
        function early_distances_change_nothing_but_the_calls(tc)
            for edge = [3 17 40]
                a = aggregate_zone_search_rev2(1, @(d) d(:) >= edge, 64, 1, 4);
                b = aggregate_zone_search_rev2(1, @(d) d(:) >= edge, 64, 1, 4, [16; 17; 18; 24; 20; 0; 64]);
                tc.verifyEqual(rmfield(b, "rounds"), rmfield(a, "rounds"));
                tc.verifyLessThanOrEqual(b.rounds, a.rounds);
            end
            b = aggregate_zone_search_rev2(1, @(d) d(:) >= 17, 64, 1, 4, a_path(17));
            tc.verifyEqual(b.rounds, 1);

            function d = a_path(e)
                d = aggregate_zone_search_rev2(1, @(x) x(:) >= e, 64, 1).visited_km;
            end
        end

        % ---- A site with five sets
        function five_sets_end_to_end(tc)
            [rev, csd] = tc.made("a", 5);
            t = part2_aggregate_rev1(1, rev, 0, 0, csd);
            r = tc.saved(rev);
            q = r.draw_sets;
            tc.verifyEqual(q.draw_set, (1:5).');
            tc.verifyGreaterThan(numel(unique(q.zone_km)), 1);              % at 100 iterations the sets differ
            tc.verifyEqual(r.status, "protected");
            tc.verifyEqual(r.zone_km, max(q.zone_km) + r.moved_out_km);
            tc.verifyEqual(r.zone_range_km, [min(q.zone_km), max(q.zone_km)]);
            % F4: every set passes at the zone with the saved list, from the
            % site's tables and each set's draws, without the joining code
            [S, R] = mc_site_tables_rev1(1, rev, csd, "K1");
            on = ~ismember(S.id, r.off_id);
            n_off = zeros(5, 1);
            over = zeros(5, 1);
            for m = 1:5
                key = mc_draw_key_rev2(1, 7, 116, "K1", m);
                agg = 10*log10(sum(mc_received_power_rev2(1, S, key, 2, 1:100).*on, 1));
                over(m) = prctile(agg, 95) - R.limit_dbm;
                n_off(m) = aggregate_turnoff_list_rev2(1, S, key, R, r.zone_km).n_off;
            end
            tc.assertGreaterThan(max(n_off), n_off(q.zone_km == max(q.zone_km)));      % the case tells the two rules apart
            tc.verifyLessThanOrEqual(over, 0);
            tc.verifyEqual(q.site_zone_over_db, over, AbsTol=1e-9);
            tc.verifyEqual(numel(r.off_id), max(n_off));                  % one antenna: the longest list
            tc.verifyEqual(height(r.turnoff_list_bs), numel(r.off_id));
            tc.verifyEqual(r.over_limit_db, max(over), AbsTol=1e-9);
            % F5: the next shorter distance fails for the set with the largest zone
            for m = 1:5
                s = r.sets(m);
                tc.verifyEqual(s.level_dbm(s.distance_km == q.next_shorter_km(m)) - r.limit_dbm, q.next_shorter_over_db(m), AbsTol=1e-12);
                tc.verifyFalse(s.pass(s.distance_km == q.next_shorter_km(m)));
                tc.verifyEqual(q.next_shorter_km(m), q.zone_km(m) - 1);
                tc.verifyEqual(s.n_off(s.distance_km == q.zone_km(m)), q.n_off(m));
                tc.verifyEqual(s.level_dbm(s.distance_km == q.zone_km(m)) - r.limit_dbm, q.over_limit_db(m), AbsTol=1e-12);
            end
            tc.verifyGreaterThan(q.next_shorter_over_db, 0);
            if r.moved_out_km == 0
                tc.verifyEqual(r.next_shorter_over_db, max(q.next_shorter_over_db(q.zone_km == r.zone_km)));
                tc.verifyEqual(r.next_shorter_km, r.zone_km - 1);
            end
            % The table of all sites
            tc.verifyEqual([t.zone_km, t.zone_min_km, t.zone_max_km, t.n_off, t.draw_sets], [r.zone_km, r.zone_range_km, numel(r.off_id), 5]);
            tc.verifyEqual([t.over_limit_db, t.next_shorter_over_db], [r.over_limit_db, r.next_shorter_over_db]);
        end
        function site_moves_out_when_a_set_fails_at_the_largest_zone(tc)
            % In mW, the limit is 3.162 (5 dBm) and the list limit 2.512.
            %   A 1000 at 1 km;  G 1.900 at 7 km; both fixed
            %   F 1.122 at 5.2 km and B 1.000 at 1 km, each about 1.26 at
            %   its 95th percentile, so 1.9 + 1.26 is a coin toss
            % 1 to 5 km: off A and, as the extra one, B. On: F + G
            % 6 km: off A and, as the extra one, F. On: B + G
            % 7 km on: B + F + G is over 2.512, so off A, G, and F. On: B
            % A set's zone is 1 when its F + G passes, 6 when only its
            % B + G passes, and 7 when neither does. With Rev3's draws set 1
            % finds 6 and set 2 finds 1. Both ask for A and F at 6 km, and
            % set 2 fails there, so the site moves out to 7 km, with 3 off
            [rev, csd] = four_towers(tc.Tmp, "Rev3");
            t = part2_aggregate_rev1(1, rev, 0, 0, csd);
            r = tc.saved(rev);
            tc.assertEqual(r.draw_sets.zone_km, [6; 1]);
            s = r.sets(2);
            tc.verifyFalse(s.pass(s.distance_km == 6));
            tc.verifyEqual([r.zone_km, r.moved_out_km, numel(r.off_id), r.zone_range_km], [7 1 3 1 6]);
            tc.verifyLessThanOrEqual(r.draw_sets.site_zone_over_db, 0);
            tc.verifyEqual(r.next_shorter_km, 6);
            tc.verifyEqual(r.next_shorter_over_db, s.level_dbm(s.distance_km == 6) - r.limit_dbm, AbsTol=1e-12);
            tc.verifyGreaterThan(r.next_shorter_over_db, 0);
            tc.verifySubstring(t.note, "1 km farther out");
            % With Rev30's draws the sets find 1 and 6, and both pass at 6
            [rev, csd] = four_towers(tc.Tmp, "Rev30");
            r = part2_aggregate_site_rev1(1, rev, csd, "K1");
            tc.verifyEqual([r.draw_sets.zone_km.', r.zone_km, r.moved_out_km, numel(r.off_id)], [1 6 6 0 2]);
            tc.verifyEmpty(r.notes);
        end
        function first_set_equals_a_run_of_one_set(tc)
            [a, csd_a] = tc.made("a", 5);
            [b, csd_b] = tc.made("b", 1);
            part2_aggregate_rev1(1, a, 0, 0, csd_a);
            part2_aggregate_rev1(1, b, 0, 0, csd_b);
            ra = tc.saved(a);
            rb = tc.saved(b);
            tc.verifyEqual(ra.sets(1), rb.sets);
            tc.verifyEqual(ra.draw_sets{1, ["zone_km", "n_off", "over_limit_db", "next_shorter_over_db"]}, ...
                rb.draw_sets{1, ["zone_km", "n_off", "over_limit_db", "next_shorter_over_db"]});
            tc.verifyEqual(rb.zone_range_km, [rb.zone_km, rb.zone_km]);
            % The one-set folder's chunks are the first set's
            name = @(rev) string({dir(fullfile(rev, "K1", "part2_*")).name});
            tc.verifyEqual(numel(name(a)), 5);
            tc.verifyTrue(ismember(name(b), name(a)));
        end
        function same_rev_number_gives_the_same_sets(tc)
            [a, csd_a] = tc.made("a", 5);
            [b, csd_b] = tc.made("b", 5);
            part2_aggregate_rev1(1, a, 0, 0, csd_a);
            agg_test_pool_rev1(tc);
            part2_aggregate_rev1(1, b, 1, 2, csd_b);
            tc.verifyEqual(tc.saved(b), tc.saved(a));
        end
        function two_antennas_and_two_criteria(tc)
            [rev, csd] = mc_test_folder_rev1(tc.Tmp, "Rev3", sites="K1", points=[38.5 -98.5 12; 38.55 -98.4 12], ...
                run=struct(mc_draw_sets=3, second_in_ratio=-12, second_mc_percentile=50));
            part2_aggregate_rev1(1, rev, 0, 0, csd);
            r = tc.saved(rev);
            tc.assertEqual(r.status, "protected");
            tc.verifySize(r.zone_level_dbm, [2 2 3]);                       % antennas, criteria, sets
            tc.verifyLessThanOrEqual(r.zone_level_dbm, repmat(r.limit_dbm, 2, 1, 3));
            [S, R] = mc_site_tables_rev1(1, rev, csd, "K1");
            off = false(numel(S.id), 1);
            for m = 1:3
                off = off | aggregate_turnoff_list_rev2(1, S, mc_draw_key_rev2(1, 7, 3, "K1", m), R, r.zone_km).off;
            end
            tc.verifyEqual(r.off_id, S.id(off));                            % the union of every set's and antenna's list
        end
        function every_set_gets_its_full_curve(tc)
            [rev, csd] = mc_test_folder_rev1(tc.Tmp, "Rev3", sites="K1", run=struct(mc_draw_sets=2));
            r = part2_aggregate_site_rev1(1, rev, csd, "K1", tf_full_curve=true);
            fails = zeros(0, 1);
            for m = 1:2
                tc.verifyEqual(r.sets(m).curve.distance_km, (0:64).');
                fails = [fails; r.sets(m).curve.distance_km(~r.sets(m).curve.pass)]; %#ok<AGROW>
            end
            tc.verifyEqual(r.fails_above_km, unique(fails(fails > r.zone_km)));
        end
        function one_set_not_protected(tc)
            [rev, csd] = mc_test_folder_rev1(tc.Tmp, "Rev3", sites="K1", run=struct(mc_draw_sets=2, min_binaray_spacing=40, bs_eirp_dbm_mhz=60));
            t = part2_aggregate_rev1(1, rev, 0, 0, csd);
            r = tc.saved(rev);
            tc.verifyEqual({t.status, t.zone_km, t.n_off, t.over_limit_db}, {"not_protected", NaN, NaN, NaN});
            tc.verifyEqual(r.draw_sets.status, ["not_protected"; "not_protected"]);
            tc.verifyEqual(r.zone_range_km, [NaN NaN]);
            tc.verifySubstring(strjoin(r.notes), "2 of 2 sets");
        end

        % ---- The workbook input
        function draw_sets_must_be_whole_and_1_or_more(tc)
            for bad = [2.5 0]
                tc.verifyError(@() mc_test_folder_rev1(tc.Tmp, "Rev3", run=struct(mc_draw_sets=bad)), "agg:Workbook");
            end
        end
        function folder_without_the_column_stops(tc)
            [rev, csd] = tc.made("a", 5);
            csd(:, string(csd(1, :)) == "mc_draw_sets") = [];
            f = fullfile(rev, "K1", "K1_sim_inputs.mat");
            s = load(f);
            s.part0_row = csd(2, string(csd(1, :)) ~= "array_mitigation");
            save(f, "-struct", "s");
            tc.verifyError(@() part2_aggregate_site_rev1(1, rev, csd, "K1"), "agg:Part2Inputs");
        end

        % ---- Part 1's settings (RT-45)
        function part1_settings_have_to_match(tc)
            [rev, csd] = mc_test_folder_rev1(tc.Tmp, "Rev3", sites="K1");
            f = fullfile(rev, "K1", "K1_ITM_3_part1_inputs.mat");
            good = load(f);
            tc.verifyWarningFree(@() mc_site_tables_rev1(1, rev, csd, "K1"));
            for name = ["FreqMHz", "reliability", "confidence", "Tpol", "tf_clutter"]
                x = good;
                x.part1_inputs.settings.(name)(1) = x.part1_inputs.settings.(name)(1) + 1;
                save(f, "-struct", "x");
                e = stopped(@() mc_site_tables_rev1(1, rev, csd, "K1"));
                tc.verifyEqual(string(e.identifier), "agg:Part2Inputs", name);
                tc.verifySubstring(string(e.message), name);
                tc.verifySubstring(string(e.message), "un Part 1 again");
            end
            x = good;
            x.part1_inputs = rmfield(x.part1_inputs, "settings");             % made before Part 1 saved them
            save(f, "-struct", "x");
            e = stopped(@() mc_site_tables_rev1(1, rev, csd, "K1"));
            tc.verifySubstring(string(e.message), "un Part 1 again");
        end

        % ---- A thread pool (RT-47)
        function thread_pool_stops_at_the_start(tc)
            tc.assumeTrue(logical(license("test", "Distrib_Computing_Toolbox")), "no Parallel Computing Toolbox");
            delete(gcp("nocreate"));
            pool = parpool("Threads", 2);
            tc.addTeardown(@() delete(pool));
            [rev, csd] = mc_test_folder_rev1(tc.Tmp, "Rev3", sites="K1");
            e = stopped(@() part2_aggregate_rev1(1, rev, 1, 2, csd));
            tc.verifyEqual(string(e.identifier), "agg:ThreadPool");
            tc.verifySubstring(string(e.message), "delete(gcp(""nocreate""))");
            tc.verifyEmpty(dir(fullfile(rev, "K1", "part2_*")));
            t = part2_aggregate_rev1(1, rev, 0, 0, csd);                  % no workers: the pool isn't used
            tc.verifyEqual(t.status, "protected");
            % The runner: before it writes anything
            book = fullfile(tc.Tmp, "book_Rev3", "w.xlsx");
            mse = fileparts(fileparts(which("stable_hash_rev1")));
            e = stopped(@() run_aggregate_rev1("workbook", book, "rev_folder", fullfile(tc.Tmp, "Rev9"), "check_only", false, ...
                "workers", 2, "terrain_folder", tc.Tmp, "matlab_single_entry", mse));
            tc.verifyEqual(string(e.identifier), "aggRun:Settings");
            tc.verifySubstring(string(e.message), "thread");
            tc.verifyFalse(isfolder(fullfile(tc.Tmp, "Rev9")));
        end

        % ---- What the runner says (RT-44, RT-48)
        function runner_names_settings_with_no_effect(tc)
            mse = fileparts(fileparts(which("stable_hash_rev1"))); %#ok<NASGU> used in evalc
            v = agg_test_case_rev1("values", tc.Tmp);
            book = agg_test_case_rev1("write", tc.Tmp, v); %#ok<NASGU> used in evalc
            text = evalc("run_aggregate_rev1(""workbook"", book, ""matlab_single_entry"", mse);");
            tc.verifyFalse(contains(text, "no effect"));                   % tf_opt 1, tf_full_binary_search 1, mitigation_dB blank
            v.Run.tf_opt = 0;
            v.Run.tf_full_binary_search = 0;
            v.Run.mitigation_dB = [0 10];
            book = agg_test_case_rev1("write", tc.Tmp, v); %#ok<NASGU> used in evalc
            text = string(evalc("run_aggregate_rev1(""workbook"", book, ""matlab_single_entry"", mse);"));
            for name = ["tf_opt", "tf_full_binary_search"]
                tc.verifySubstring(text, name + " is 0 in the workbook. It has no effect");
            end
            tc.verifyFalse(contains(text, "mitigation_dB is 0 10 in the workbook"));       % Part 3 reads it, so it has an effect
            tc.verifySubstring(text, "the mitigation is 0 10 dB at ");
            c = aggregate_input_columns_rev1();
            tc.verifyTrue(all(contains(c.help(ismember(c.name, ["tf_opt", "tf_full_binary_search"])), "No effect")));
            tc.verifyFalse(contains(c.help(c.name == "mitigation_dB"), "No effect"));
        end
        function runner_checks_tf_full_curve(tc)
            mse = fileparts(fileparts(which("stable_hash_rev1")));
            book = agg_test_case_rev1("write", tc.Tmp, agg_test_case_rev1("values", tc.Tmp));
            e = stopped(@() run_aggregate_rev1("workbook", book, "matlab_single_entry", mse, "tf_full_curve", 2));
            tc.verifyEqual(string(e.identifier), "aggRun:Settings");
            tc.verifySubstring(string(e.message), "tf_full_curve");
        end
        function runner_prints_the_range_and_the_warnings(tc)
            % Runs the whole pipeline twice. Needs the ITM terrain tiles
            tc.assumeTrue(isfolder(getenv("MATLAB_ITM_TERRAIN_DIR")), "no terrain folder");
            v = agg_test_case_rev1("values", tc.Tmp);
            v.Run.bs_eirp_dbm_mhz = 20;
            v.Run.mc_draw_sets = 3;
            book = agg_test_case_rev1("write", tc.Tmp, v);
            mse = fileparts(fileparts(which("stable_hash_rev1")));
            args = {"workbook", book, "rev_folder", fullfile(tc.Tmp, "Rev3"), "check_only", false, "workers", 0, "matlab_single_entry", mse}; %#ok<NASGU> used in evalc
            [text, r] = evalc("run_aggregate_rev1(args{:})");
            tc.verifySubstring(string(text), "range (km)");
            tc.verifySubstring(string(text), "Development result");
            tc.verifyEqual(r.summary.draw_sets, [3; 3]);
            k = r.summary.data_label1 == "K1";
            tc.verifyTrue(contains(text, sprintf("%g to %g", r.summary.zone_min_km(k), r.summary.zone_max_km(k))));
            [~, q] = evalc("run_aggregate_rev1(args{:}, ""tf_full_curve"", true)");
            tc.verifyEqual(q.summary(:, ["zone_km", "n_off"]), r.summary(:, ["zone_km", "n_off"]));
            p = load(fullfile(tc.Tmp, "Rev3", "K1", "K1_part2_result.mat")).part2_result;
            tc.verifyNumElements(p.sets(3).curve.distance_km, 65);
        end
    end
end

function e = stopped(fn)
% The error that fn stops with
e = MException("test:NoError", "It didn't stop.");
try
    fn();
catch e
end
end

function [rev, csd] = four_towers(folder, name)
% Four towers with the powers and distances in the test above, two sets
[rev, csd] = mc_test_folder_rev1(folder, name, sites="K1", run=struct(mc_draw_sets=2));
at = @(x) fullfile(rev, "K1", x + ".mat");
point = "_1_" + extractAfter(name, "Rev") + "_K1";
limit = csd{2, string(csd(1, :)) == "dpa_threshold"};
bs = load(at("K1_sim_array_list_bs")).sim_array_list_bs(1:4, :);
bs(:, 4) = limit - 5 + 200 + [30; 0; 0.5; 10*log10(1.9)];              % A, B, F, G, through 200 dB of loss
loss = repmat(200, 4, 5);                                              % at 1, 10, 50, 90, 99 percent
loss(2, 1:2) = 200 - 1.122*[1, 40/49];                                 % a straight line from 50 to 1 percent
loss(3, 1:2) = 200 - 0.567*[1, 40/49];
zero = zeros(4, 1);
put(at("K1_sim_array_list_bs"), "sim_array_list_bs", bs);
put(at("K1_tx_geometry"), "tx_geometry", struct(dist_km=[1; 1; 5.2; 7], az_site_to_tx_deg=zero, rx_gain_dbi=zero, tx_gain_db=zero));
put(at("ITM_pathloss" + point), "pathloss", loss);
put(at("P2108_clutter_loss" + point), "clutter_loss", zeros(4, 5));
c = dir(fullfile(rev, "K1", "pathloss_*", "chunk_*.mat"));
c = fullfile(c.folder, c.name);
put(c, "key", bs(:, 1:3));
put(c, "loss_db", loss);
end

function put(file, name, value)
% Change one variable of a .mat file, and keep the others
s = load(file);
s.(name) = value;
save(file, "-struct", "s");
end
