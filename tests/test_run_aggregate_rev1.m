classdef test_run_aggregate_rev1 < matlab.unittest.TestCase
    %TEST_RUN_AGGREGATE_REV1 The one-file runner, from a made-up workbook to a Rev folder ready for Part 1.
    %   Made-up sites in Kansas (agg_test_case_rev1). Needs
    %   matlab_single_entry: set MATLAB_SINGLE_ENTRY, or put it next to this
    %   repository. Part 1 itself needs terrain, so it isn't run here: the
    %   last test checks the conditions that Part 1 rev18 puts on Part 0's
    %   files.
    %   Run with: runtests('test_run_aggregate_rev1')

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
            tc.Mse = fileparts(p(3));                           % .../matlab_single_entry/src
        end
    end
    methods (TestMethodSetup)
        function temp(tc)
            tc.Tmp = string(tc.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
        end
    end

    methods
        function [result, text] = go(tc, varargin)
            % The runner with the made-up workbook; the printed text comes back too
            book = fullfile(tc.Tmp, "w.xlsx");
            if ~isfile(book)
                agg_test_case_rev1("write", tc.Tmp, agg_test_case_rev1("values", tc.Tmp));
            end
            args = [{"workbook", book, "rev_folder", fullfile(tc.Tmp, "Rev7"), "matlab_single_entry", tc.Mse, "stop_after", "part0"}, varargin]; %#ok<NASGU> used in evalc
            [text, result] = evalc("run_aggregate_rev1(args{:})");
            text = string(text);
        end

        function msg = error_text(tc, fn, id)
            msg = "";
            try
                fn();
                tc.verifyFail("no error; expected " + id);
            catch e
                tc.verifyEqual(string(e.identifier), id);
                msg = string(e.message);
            end
        end
    end

    methods (Test)
        function check_only_prints_the_job_and_writes_nothing(tc)
            % The default. K1 has 4 towers in range and K2 has 1, of 6
            [result, text] = tc.go();
            tc.verifyEqual(result.stopped_after, "read");
            tc.verifyFalse(isfolder(fullfile(tc.Tmp, "Rev7")));
            tc.verifyEqual(result.summary.data_label1.', ["K1", "K2"]);
            tc.verifyEqual(result.summary.towers_in_range.', [4 1]);
            tc.verifyEqual(result.summary.limit_dbm.', [-121.59 -121.59], AbsTol=0.01);
            tc.verifySubstring(text, "2 site(s) with run = yes, 2 case(s), 6 towers");
            tc.verifySubstring(text, "nothing was written");
            tc.verifySubstring(text, "DRAFT//PRE-DECISIONAL");
        end

        function full_run_stops_ready_for_part1(tc)
            rev = fullfile(tc.Tmp, "Rev7");
            [result, text] = tc.go("check_only", false);
            tc.verifyEqual(result.stopped_after, "part0");
            tc.verifyEqual(result.summary.part0.', ["computed", "computed"]);
            tc.verifyEqual(result.summary.towers_in_range.', [4 1]);
            tc.verifySubstring(text, "ready for Part 1");
            tc.verifyEqual(height(check_rev_folder_ready_rev1(1, rev)), 0);
            tc.verifyEqual(result.cases.data_label1.', ["K1", "K2"]);
            % A second run reuses the folder and skips both sites
            [result, text] = tc.go("check_only", false);
            tc.verifyEqual(result.summary.part0.', ["skipped", "skipped"]);
            tc.verifySubstring(text, "Reusing");
        end

        function stop_after_init_runs_no_site(tc)
            rev = fullfile(tc.Tmp, "Rev7");
            result = tc.go("check_only", false, "stop_after", "init");
            tc.verifyEqual(result.stopped_after, "init");
            tc.verifyTrue(isfile(fullfile(rev, "aggregate_rev_record.mat")));
            tc.verifyFalse(isfolder(fullfile(rev, "K1")));
            result = tc.go("check_only", false, "stop_after", "read");
            tc.verifyEqual(result.stopped_after, "read");
        end

        function changed_workbook_needs_tf_recalculate(tc)
            % K1's height goes from 12 to 15 m. Without tf_recalculate the
            % Rev folder is refused, and the message says what to do. With
            % it, the same folder is updated: K1 is computed again, and K2,
            % whose row is the same, is skipped
            rev = fullfile(tc.Tmp, "Rev7");
            tc.go("check_only", false);
            towers = fullfile(tc.Tmp, "towers.xlsx");
            copyfile(towers, towers + ".same");
            v = agg_test_case_rev1("values", tc.Tmp);                   % this writes towers.xlsx again, with a new date inside
            copyfile(towers + ".same", towers);
            v.Locations.rx_height_m(1) = 15;
            agg_test_case_rev1("write", tc.Tmp, v);
            msg = tc.error_text(@() tc.go("check_only", false), "agg:RevFolder");
            tc.verifySubstring(msg, "tf_recalculate");
            pts = @() load(fullfile(rev, "K1", "K1_base_protection_pts.mat")).base_protection_pts;
            tc.verifyEqual(pts(), [38.5 -98.5 12]);                     % nothing changed yet
            [result, text] = tc.go("check_only", false, "tf_recalculate", true, "stop_after", "init");
            tc.verifyEqual(result.stopped_after, "init");
            tc.verifySubstring(text, "Updated");
            result = tc.go("check_only", false);                        % the record matches now
            tc.verifyEqual(result.summary.part0.', ["computed", "skipped"]);
            tc.verifyEqual(pts(), [38.5 -98.5 15]);
            tc.verifyEqual(height(check_rev_folder_ready_rev1(1, rev)), 0);
        end

        function tf_recalculate_redoes_the_named_part(tc)
            tc.go("check_only", false);
            result = tc.go("check_only", false);
            tc.verifyEqual(result.summary.part0.', ["skipped", "skipped"]);
            result = tc.go("check_only", false, "tf_recalculate", "part0");
            tc.verifyEqual(result.summary.part0.', ["computed", "computed"]);
            result = tc.go("check_only", false, "tf_recalculate", true);
            tc.verifyEqual(result.summary.part0.', ["computed", "computed"]);
            result = tc.go("check_only", false, "tf_recalculate", ["part1", "part2"]);     % Part 0 isn't named
            tc.verifyEqual(result.summary.part0.', ["skipped", "skipped"]);
            for bad = {"part9", 1, ["part0", "x"]}
                msg = tc.error_text(@() tc.go("tf_recalculate", bad{1}), "aggRun:Settings");
                tc.verifySubstring(msg, "tf_recalculate");
            end
        end

        function default_run_needs_terrain(tc)
            % The whole pipeline is the default, and Part 1 needs terrain. No
            % folder in the setting or the environment: refused before
            % anything is written. A check without terrain is fine
            tc.applyFixture(matlab.unittest.fixtures.EnvironmentVariableFixture("MATLAB_ITM_TERRAIN_DIR", ""));
            msg = tc.error_text(@() tc.go("check_only", false, "stop_after", "part2"), "aggRun:Settings");
            tc.verifySubstring(msg, "terrain_folder");
            tc.verifyFalse(isfolder(fullfile(tc.Tmp, "Rev7")));
            result = tc.go("stop_after", "part2");
            tc.verifyEqual(result.stopped_after, "read");
        end

        function settings_are_all_checked_first(tc)
            % 4 bad settings in one call: all 4 are listed, and nothing is written
            fn = @() run_aggregate_rev1("workbook", fullfile(tc.Tmp, "none.xlsx"), "rev_folder", fullfile(tc.Tmp, "Run7"), ...
                "check_only", false, "stop_after", "part9", "workers", -1, "matlab_single_entry", tc.Mse);
            msg = tc.error_text(fn, "aggRun:Settings");
            tc.verifySubstring(msg, "4 setting(s) to fix");
            for part = ["workbook:", "stop_after must be", "workers must be", "rev_folder:"]
                tc.verifySubstring(msg, part);
            end
            tc.verifyFalse(isfolder(fullfile(tc.Tmp, "Run7")));
            tc.error_text(@() run_aggregate_rev1("no_such_setting", 1), "aggRun:Settings");
            tc.error_text(@() run_aggregate_rev1("workbook"), "aggRun:Settings");
            agg_test_case_rev1("write", tc.Tmp, agg_test_case_rev1("values", tc.Tmp));
            msg = tc.error_text(@() tc.go("terrain_folder", fullfile(tc.Tmp, "no_drive")), "aggRun:Settings");
            tc.verifySubstring(msg, "terrain_folder isn't there");
            msg = tc.error_text(@() run_aggregate_rev1("workbook", fullfile(tc.Tmp, "w.xlsx"), "matlab_single_entry", tc.Tmp), "aggRun:Settings");
            tc.verifySubstring(msg, "matlab_single_entry:");
        end

        function site_with_no_tower_shows_in_the_check(tc)
            % K3 is more than 300 km from every tower: the check says so before anything runs
            v = agg_test_case_rev1("values", tc.Tmp);
            v.Locations = [v.Locations; {"K3", 1, 36.6, -101.5, 10, 2001, "c1", 9, "EAST WEST"}];
            agg_test_case_rev1("write", tc.Tmp, v);
            [result, text] = tc.go();
            tc.verifyEqual(result.summary.towers_in_range.', [4 1 0]);
            tc.verifySubstring(text, "No tower in range: K3");
        end

        function rev_folder_meets_part1_input_checks(tc)
            % What part1_calc_pathloss_clutter2108_dist_max64_rev18 asks of
            % each site before it computes anything (its run_location,
            % steps 1 and 2). Part 1 itself runs in the acceptance run,
            % because it needs terrain
            rev = fullfile(tc.Tmp, "Rev7");
            result = tc.go("check_only", false);
            c = result.cell_sim_data;
            header = string(c(1, :));
            rev_inputs = struct();
            for name = ["reliability", "confidence", "FreqMHz", "Tpol", "tf_clutter", "tx_height_m", "grid_spacing", "sim_scale_factor", "max_itm_dist_km"]
                rev_inputs.(name) = load(fullfile(rev, name + ".mat")).(name);
            end
            for k = 1:2
                label = string(c{k + 1, 1});
                row = c(k + 1, :);
                file = @(name) fullfile(rev, label, label + "_" + name + ".mat");
                tc.verifyEqual(string(row{header == "tx_source"}), "base_stations");     % each tower keeps its own height
                inputs = location_sim_inputs_rev2(1, row, c(1, :).', rev_inputs);        % stops on a missing or bad run input
                tc.verifyEqual(numel(inputs.reliability), numel(rev_inputs.reliability));
                tc.verifyEqual(inputs.tf_clutter, 3);
                tc.verifyTrue(isequaln(load(file("sim_inputs")).part0_row, row(header ~= "array_mitigation")));        % the row Part 0 used
                marker = dir(file("file_7_grid_points_status"));
                tc.verifyGreaterThanOrEqual(marker.datenum, dir(file("sim_inputs")).datenum);
                pts = row{header == "base_protection_pts"};
                tc.verifyEqual(load(file("base_protection_pts")).base_protection_pts, pts);
                bs = load(file("sim_array_list_bs")).sim_array_list_bs;
                tc.verifyTrue(all(isfinite(bs(:, 1:3)), "all"));
                tc.verifyTrue(all(ismember(bs(:, 9), 1:3)));                             % tf_clutter 3 needs an area code
            end
        end
    end
end
