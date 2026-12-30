classdef test_run_aggregate_part34_rev1 < matlab.unittest.TestCase
    %TEST_RUN_AGGREGATE_PART34_REV1 The runner's steps part3 and part4, from a made-up workbook to the people inside the zones.
    %   Part 1 needs terrain, so the whole run uses a stand-in for it: a
    %   function of the same name in the current folder, which writes the
    %   made-up path loss of mc_test_part1_rev1. Everything else is the real
    %   code. Part 4 reads the real census files, which are public: the test
    %   is filtered when census_2020_dataset isn't beside matlab_single_entry.
    %   Run with: runtests('test_run_aggregate_part34_rev1')

    properties
        Tmp
        Mse
    end

    methods (TestClassSetup)
        function paths(tc)
            p = agg_test_case_rev1("paths");
            tc.assumeNotEmpty(p, "matlab_single_entry not found");
            for f = p
                tc.applyFixture(matlab.unittest.fixtures.PathFixture(f));
            end
            tc.Mse = fileparts(p(3));
        end
    end
    methods (TestMethodSetup)
        function temp(tc)
            tc.Tmp = string(tc.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
        end
    end

    methods
        function [result, text] = go(tc, book, varargin)
            args = [{"workbook", book, "rev_folder", fullfile(tc.Tmp, "run", "Rev3"), "matlab_single_entry", tc.Mse, "workers", 0}, varargin]; %#ok<NASGU> used in evalc
            [text, result] = evalc("run_aggregate_rev1(args{:})");
            text = string(text);
        end
        function book = small_book(tc)
            book = agg_test_case_rev1("write", tc.Tmp, agg_test_case_rev1("values", tc.Tmp));
        end
        function set_reductions(~, book, text)
            names = string(readcell(book, Sheet="Run", Range="A:A"));
            writecell({char(text)}, book, Sheet="Run", Range="B" + find(names == "mitigation_dB"));
        end
        function stand_in_for_part1(tc)
            folder = fullfile(tc.Tmp, "stand_in");
            mkdir(folder);
            writelines([
                "function part1_calc_pathloss_clutter2108_dist_max64_rev18(~, rev_folder, ~, ~, cell_sim_data, ~, ~, ~)"
                "% Made-up path loss in place of Part 1. Like Part 1, it skips a site that is finished"
                "rev_folder = strip(string(rev_folder), ""right"", filesep);"
                "label = string(cell_sim_data(2:end, 1));"
                "[~, leaf] = fileparts(rev_folder);"
                "todo = ~isfile(fullfile(rev_folder, label, label + ""_ITM_"" + extractAfter(leaf, ""Rev"") + ""_dll_status.mat""));"
                "mc_test_part1_rev1(rev_folder, cell_sim_data([true; todo], :));"
                "end"], fullfile(folder, "part1_calc_pathloss_clutter2108_dist_max64_rev18.m"));
            tc.applyFixture(matlab.unittest.fixtures.CurrentFolderFixture(folder));    % the current folder comes before the path
        end
    end

    methods (Test)
        function settings_take_the_new_steps(tc)
            book = tc.small_book();
            result = tc.go(book);
            tc.verifyEqual(result.settings.stop_after, "part2");           % the default stays: Parts 3 and 4 are asked for
            for step = ["part3", "part4"]
                result = tc.go(book, "stop_after", step, "tf_recalculate", step);
                tc.verifyEqual(result.stopped_after, "read");              % check_only
                tc.verifyEqual(result.settings.tf_recalculate, step);
            end
            result = tc.go(book, "tf_recalculate", true);
            tc.verifyEqual(result.settings.tf_recalculate, ["part0", "part1", "part2", "part3", "part4"]);
            try
                tc.go(book, "stop_after", "part5");
                tc.verifyFail("part5 was taken");
            catch e
                tc.verifyEqual(string(e.identifier), "aggRun:Settings");
                tc.verifySubstring(string(e.message), """part3"", or ""part4""");
            end
            % Parts 3 and 4 come after Part 1, so they need terrain too
            tc.applyFixture(matlab.unittest.fixtures.EnvironmentVariableFixture("MATLAB_ITM_TERRAIN_DIR", ""));
            tc.verifyError(@() tc.go(book, "check_only", false, "stop_after", "part4"), "aggRun:Settings");
            tc.verifyFalse(isfolder(fullfile(tc.Tmp, "run")));
        end

        function help_names_the_steps(tc)
            text = string(help("run_aggregate_rev1"));
            for part = ["6. part3", "7. part4", "part3_mitigation_rev1", "part4_population_rev1", "stop_after is ""part2"" by default"]
                tc.verifySubstring(text, part);
            end
            tc.verifyFalse(contains(text, "aren't built yet"));
        end

        function reductions_are_named_when_the_run_stops_before_part3(tc)
            book = tc.small_book();
            [~, text] = tc.go(book);
            tc.verifyFalse(contains(text, "the mitigation is"));               % only 0 dB: nothing to say
            tc.set_reductions(book, "0:10:30");
            [~, text] = tc.go(book);
            tc.verifySubstring(text, "the mitigation is 0 10 20 30 dB at ");
            tc.verifySubstring(text, "stop_after to ""part3"" or ""part4""");
            [~, text] = tc.go(book, "stop_after", "part3");
            tc.verifyFalse(contains(text, "stop_after to"));
        end

        function whole_run_with_made_up_path_loss(tc)
            census = fullfile(fileparts(tc.Mse), "census_2020_dataset", "data", "tiger2023", "Cascade_new_full_census_2023_UA.mat");
            tc.assumeTrue(isfile(census), "census_2020_dataset isn't beside matlab_single_entry");
            mc_test_folder_rev1(tc.Tmp, "Rev0", sites="K1", run=struct(mitigation_dB=[0 10 20 30], mc_draw_sets=2));    % for its workbook and towers
            book = fullfile(tc.Tmp, "book_Rev0", "w.xlsx");
            tc.stand_in_for_part1();
            % Any folder stands for the terrain: the stand-in reads none. The
            % fixture puts the variable back, which the runner sets
            tc.applyFixture(matlab.unittest.fixtures.EnvironmentVariableFixture("MATLAB_ITM_TERRAIN_DIR", tc.Tmp));
            run = {"check_only", false};
            rev = fullfile(tc.Tmp, "run", "Rev3");

            % The default stops after Part 2
            [result, text] = tc.go(book, run{:});
            tc.verifyEqual(result.stopped_after, "part2");
            tc.verifyFalse(isfield(result, "part3"));
            tc.verifySubstring(text, "stop_after to ""part3"" or ""part4""");
            part2_file = fullfile(rev, "K1", "K1_part2_result.mat");
            part2_stamp = dir(part2_file).datenum;

            % To the end
            [result, text] = tc.go(book, run{:}, "stop_after", "part4");
            tc.verifyEqual(result.stopped_after, "part4");
            r = load(fullfile(rev, "K1", "K1_part3_result.mat")).part3_result;
            tc.verifyEqual(result.part3.status, "mitigated");
            tc.verifyEqual(result.part3.n_off, r.n_off);
            tc.verifyEqual(result.summary.part3, "mitigated");
            tc.verifyEqual([result.summary.part3_off, result.summary.part3_changed, result.summary.margin_used_db], [r.n_off, r.n_changed, r.margin_used_db]);
            tc.verifyTrue(isfile(fullfile(rev, "K1", "K1_part3_zones.kml")));
            tc.verifyTrue(isfile(fullfile(rev, "K1", "K1_part3_map.png")));
            lead = result.part4.summary(1, :);
            tc.verifyEqual([lead.mitigation, lead.shape], ["part2_distance", "circle"]);
            tc.verifyEqual(lead.total_population, 335073176);
            tc.verifyGreaterThan(lead.encumbered_population, 0);
            tc.verifyTrue(all(ismember(["off", "30dB", "20dB", "10dB"], result.part4.summary.mitigation)));
            tc.verifyEqual(result.summary.population, lead.encumbered_population);
            for f = ["zones.csv", "summary.csv", "zone_map.png", "pea_map.png", "10dB_hull.kml"]
                tc.verifyTrue(isfile(fullfile(rev, "part4_population", f)), f);
            end
            % What is printed: towers in each tier, the margin used, the
            % zone sizes, and the people
            for part = ["Part 3 is done", "towers inside", "margin used", ...
                    sprintf("off %d", r.tier_towers(1)), sprintf("30dB %d", r.tier_towers(2)), sprintf("10dB %d", r.tier_towers(4)), ...
                    sprintf("none %d", r.tier_towers(5)), sprintf("%.1f km", r.zones.max_km(end)), "Part 4 is done", "part2_distance", ...
                    sprintf("%d", lead.encumbered_population), "DRAFT//PRE-DECISIONAL"]
                tc.verifySubstring(text, part);
            end
            tc.verifyEqual(dir(part2_file).datenum, part2_stamp);

            % A second run skips what is finished
            part3_file = fullfile(rev, "K1", "K1_part3_result.mat");
            stamps = [dir(part3_file).datenum, dir(fullfile(rev, "part4_population", "summary.csv")).datenum];
            pause(1.1);
            again = tc.go(book, run{:}, "stop_after", "part4");
            tc.verifyEqual([dir(part3_file).datenum, dir(fullfile(rev, "part4_population", "summary.csv")).datenum], stamps);
            tc.verifyTrue(again.part4.reused);
            tc.verifyEqual(again.part4.summary, result.part4.summary);

            % tf_recalculate redoes the part that is named, and no other
            pause(1.1);
            tc.go(book, run{:}, "stop_after", "part4", "tf_recalculate", "part4");
            tc.verifyEqual(dir(part3_file).datenum, stamps(1));
            tc.verifyGreaterThan(dir(fullfile(rev, "part4_population", "summary.csv")).datenum, stamps(2));
            redone = tc.go(book, run{:}, "stop_after", "part3", "tf_recalculate", "part3");
            tc.verifyGreaterThan(dir(part3_file).datenum, stamps(1));
            tc.verifyEqual(redone.part3(:, ["status", "n_off", "n_changed", "margin_used_db"]), result.part3(:, ["status", "n_off", "n_changed", "margin_used_db"]));
            tc.verifyEqual(dir(part2_file).datenum, part2_stamp);

            % M12. Other reductions in the workbook: the folder is updated,
            % Parts 0 to 2 keep their results, and Parts 3 and 4 run again
            tc.set_reductions(book, "0 20");
            tc.verifyError(@() tc.go(book, run{:}, "stop_after", "part4"), "agg:RevFolder");
            [changed, text] = tc.go(book, run{:}, "stop_after", "part4", "tf_recalculate", "part3");
            tc.verifySubstring(text, "the workbook, the site rows changed");
            tc.verifyEqual(dir(part2_file).datenum, part2_stamp);
            tc.verifyEqual(changed.summary.part0, "skipped");
            tc.verifyEqual(changed.part3.tier_names{1}, ["off", "20dB", "none"]);
            tc.verifyFalse(changed.part4.reused);
            tc.verifyTrue(ismember("20dB", changed.part4.summary.mitigation));
            tc.verifyFalse(ismember("30dB", changed.part4.summary.mitigation));
            tc.verifyFalse(isfolder(fullfile(rev, "part4_population", "30dB_hull")));
            tc.verifyEqual(changed.part4.summary(1, :), result.part4.summary(1, :));       % Part 2's circle is the same
        end
    end
end
