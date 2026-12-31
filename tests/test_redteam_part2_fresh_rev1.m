classdef test_redteam_part2_fresh_rev1 < matlab.unittest.TestCase
    %TEST_REDTEAM_PART2_FRESH_REV1 Red team tests of Part 2 (RT-70 to RT-73). Made-up data only.
    %   From the fresh review of 2026-12-29. Fail on 06cc6b2:
    %   half_finished_part0_stops, unfinished_part1_stops,
    %   runner_says_what_its_zone_lines_mean, and
    %   runner_says_what_the_range_covers. The others pass there. Each one
    %   fails on the planted error named beside it, which no other test
    %   catches.
    %
    %   DRAFT//PRE-DECISIONAL.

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
    methods (Test)
        function half_finished_part0_stops(tc)
            % The EIRP in the row goes up by 10 dB and Part 0 runs again. It
            % saves _sim_inputs (the new row) before _sim_array_list_bs and
            % _tx_geometry, and the marker last. A kill between them leaves
            % the new row, the old towers, and no marker. The towers' places
            % are the same, so the path loss still fits. Part 2 has to stop:
            % the answer would be the one for the old EIRP
            [rev, csd] = mc_test_folder_rev1(tc.Tmp, "Rev3", sites="K1");
            at = @(x) fullfile(rev, "K1", x + ".mat");
            old = load(at("K1_sim_array_list_bs")).sim_array_list_bs;
            k = string(csd(1, :)) == "bs_eirp_reductions";
            csd{2, k} = csd{2, k} + 10;
            towers = read_base_stations_rev1(1, fullfile(tc.Tmp, "book_Rev3", "towers.xlsx"));
            part0_sim_points_rev15(1, rev, csd, towers);
            new = load(at("K1_sim_array_list_bs")).sim_array_list_bs;
            tc.assertEqual(new(:, 4) - old(:, 4), repmat(10, height(old), 1), AbsTol=1e-9);
            sim_array_list_bs = old;
            save(at("K1_sim_array_list_bs"), "sim_array_list_bs");
            delete(at("K1_file_3_grid_points_status"));
            tc.verifyError(@() mc_site_tables_rev1(1, rev, csd, "K1"), "agg:Part2Inputs");
        end
        function unfinished_part1_stops(tc)
            % Part 1 deletes its marker before it computes a site again, and
            % writes it last. No marker: its files might be from two runs
            [rev, csd] = mc_test_folder_rev1(tc.Tmp, "Rev3", sites="K1");
            tc.verifyWarningFree(@() mc_site_tables_rev1(1, rev, csd, "K1"));
            delete(fullfile(rev, "K1", "K1_ITM_3_dll_status.mat"));
            tc.verifyError(@() mc_site_tables_rev1(1, rev, csd, "K1"), "agg:Part2Inputs");
        end
        function runner_says_what_the_range_covers(tc)
            % RT-70: draws are independent for each tower, and path loss and
            % clutter of each other, so the range is random-draw noise only
            text = string(fileread(which("run_aggregate_rev1")));
            printed = extractAfter(text, "function print_zones");
            tc.verifySubstring(printed, "random-draw noise only");
            tc.verifySubstring(printed, "independent");
        end
        function runner_says_what_its_zone_lines_mean(tc)
            % A set passes at limit + margin, so with margin 1 a level can be
            % 0.9 dB over the limit at the zone. And "next shorter" is for a
            % set's own list, not for the list that the run reports
            text = string(fileread(which("run_aggregate_rev1")));
            zone = extractBetween(text, "The zone is the largest result over the sets of draws.", newline);
            tc.verifySubstring(zone(1), "margin");
            next = extractBetween(text, "Next shorter: how far", newline);
            tc.verifySubstring(next(1), "own list");
        end
        function at_the_limit_nothing_is_turned_off(tc)
            % Planted error N13: >= in place of >. One tower at 0 dBm is
            % 1 mW exactly, and the list limit is 0 dBm, 1 mW. "At or under"
            % passes: 0 to turn off. Two towers are 2 mW: 1 to turn off
            S = mc_test_site_rev1([0; 0], [1; 2]);
            order = mc_turnoff_order_rev2(1, S);
            tc.verifyEqual(mc_turnoff_count_rev2(1, [1; 1], S, order, [1; 2], 0), [0 1]);
        end
        function full_curve_failures_are_reported(tc)
            % Planted error N19. The towers of larger_distance_that_fails_is_reported
            % (test_redteam_part2_rev1): 1 km passes, 6 km fails, 7 km on
            % passes. With look_ahead 1 the search computes 64, 0, 32, 16, 8,
            % 4, 2, and 1 km only, so it can't know. The full curve does
            [rev, csd] = four_towers(tc.Tmp);
            r = part2_aggregate_site_rev1(1, rev, csd, "K1", look_ahead=1, save_result=false);
            tc.assertEqual(r.zone_km, 1);
            tc.assertEqual(r.sets.distance_km, [0; 1; 2; 4; 8; 16; 32; 64]);
            tc.verifyEmpty(r.fails_above_km);
            r = part2_aggregate_site_rev1(1, rev, csd, "K1", look_ahead=1, save_result=false, tf_full_curve=true);
            tc.verifyEqual([r.zone_km, r.fails_above_km.'], [1 6]);
        end
        function over_limit_is_the_worst_antenna_and_criterion(tc)
            % Planted errors N20 (each criterion judged at the other's limit)
            % and N21 (the best antenna). The second limit is 3 dB lower, so
            % by hand: the highest of four levels, each less its own limit
            [rev, csd] = mc_test_folder_rev1(tc.Tmp, "Rev3", sites="K1", points=[38.5 -98.5 12; 38.55 -98.4 12], ...
                run=struct(second_in_ratio=-9, second_mc_percentile=50));
            r = part2_aggregate_site_rev1(1, rev, csd, "K1", save_result=false);
            v = r.zone_level_dbm;                                          % antennas by criteria
            tc.assertSize(v, [2 2]);
            tc.assertEqual(diff(r.limit_dbm), -3, AbsTol=1e-12);
            own = max([v(1, 1) - r.limit_dbm(1), v(2, 1) - r.limit_dbm(1), v(1, 2) - r.limit_dbm(2), v(2, 2) - r.limit_dbm(2)]);
            tc.assertGreaterThan(abs(v(1, :) - v(2, :)), 0.01);
            tc.verifyEqual(r.over_limit_db, own, AbsTol=1e-12);
        end
        function next_shorter_is_the_worst_of_the_widest_sets(tc)
            % Planted error N18: min in place of max. With these draws all
            % five sets find 8 km, and each misses at 7 km by its own amount.
            % The result has to hold the largest miss
            [rev, csd] = mc_test_folder_rev1(tc.Tmp, "Rev205", sites="K1", points=[38.5 -98.5 12; 38.55 -98.4 12], ...
                run=struct(mc_draw_sets=5, mc_size=60, bs_eirp_dbm_mhz=7));
            r = part2_aggregate_site_rev1(1, rev, csd, "K1", save_result=false);
            tc.assertEqual([r.sets.zone_km, r.zone_km], repmat(8, 1, 6));
            miss = zeros(1, 5);
            for m = 1:5
                s = r.sets(m);
                miss(m) = max(s.level_dbm(s.distance_km == 7, :)) - r.limit_dbm;
            end
            tc.assertGreaterThan(max(miss) - min(miss), 0.01);
            tc.verifyEqual(r.next_shorter_over_db, max(miss), AbsTol=1e-12);
        end
        function edited_core_never_meets_an_old_chunk(tc)
            % Planted error: the chunk key leaves out the code's hash. The
            % same folder and inputs, run by a copy of src, before and after
            % a comment is added to one core function: another key
            [rev, csd] = mc_test_folder_rev1(tc.Tmp, "Rev3", sites="K1");
            copy = fullfile(tc.Tmp, "src_copy");
            copyfile(fileparts(which("part2_aggregate_site_rev1")), copy);
            tc.applyFixture(matlab.unittest.fixtures.PathFixture(copy));
            tc.assertEqual(string(fileparts(which("part2_aggregate_site_rev1"))), copy);
            a = part2_aggregate_site_rev1(1, rev, csd, "K1", save_result=false);
            writelines("% edited", fullfile(copy, "mc_received_power_rev2.m"), WriteMode="append");
            [b, folder] = part2_aggregate_site_rev1(1, rev, csd, "K1", save_result=false);
            tc.verifyNotEqual(b.record.set_key, a.record.set_key);
            tc.verifyNotEqual(b.record.key, a.record.key);
            tc.verifyTrue(endsWith(folder, b.record.set_key));
        end
        function loss_far_below_free_space_stops(tc)
            % Planted error: the 6 dB guard turned off. One tower's loss goes
            % to 5 dB, then 7 dB, below free space at 2000 MHz, in Part 1's
            % file and in its cache, so only the guard can see it
            [rev, csd] = mc_test_folder_rev1(tc.Tmp, "Rev3", sites="K1");
            at = @(x) fullfile(rev, "K1", x + ".mat");
            km = load(at("K1_tx_geometry")).tx_geometry.dist_km(3);
            loss = load(at("ITM_pathloss_1_3_K1")).pathloss;
            for below = [5 7]
                loss(3, 1) = 20*log10(km) + 20*log10(2000) + 32.45 - below;
                put(at("ITM_pathloss_1_3_K1"), "pathloss", loss);
                put(fullfile(rev, "K1", "pathloss_0123456789ab_rx_1", "chunk_0123456789ab.mat"), "loss_db", loss);
                if below < 6
                    tc.verifyWarningFree(@() mc_site_tables_rev1(1, rev, csd, "K1"));
                else
                    tc.verifyError(@() mc_site_tables_rev1(1, rev, csd, "K1"), "agg:Part2Inputs");
                end
            end
        end
        function runner_prints_the_range_smallest_first(tc)
            % Planted error: the range printed backward. The saved result of
            % K1 gets a range of 10 to 30 km, under the same key, so the
            % second run prints it. Needs the ITM terrain tiles
            tc.assumeTrue(isfolder(getenv("MATLAB_ITM_TERRAIN_DIR")), "no terrain folder");
            v = agg_test_case_rev1("values", tc.Tmp);
            v.Run.bs_eirp_dbm_mhz = 20;
            v.Run.mc_draw_sets = 2;
            book = agg_test_case_rev1("write", tc.Tmp, v);
            rev = fullfile(tc.Tmp, "Rev3");
            mse = fileparts(fileparts(which("stable_hash_rev1")));
            args = {"workbook", book, "rev_folder", rev, "check_only", false, "workers", 0, "matlab_single_entry", mse}; %#ok<NASGU> used in evalc
            evalc("run_aggregate_rev1(args{:})");
            file = fullfile(rev, "K1", "K1_part2_result.mat");
            r = load(file).part2_result;
            r.zone_range_km = [10 30];
            put(file, "part2_result", r);
            text = string(evalc("run_aggregate_rev1(args{:});"));
            tc.verifySubstring(text, " 10 to 30 ");
        end
        function runner_prints_a_warning(tc)
            % Planted error N35: the loop that prints the warnings gone. With
            % steps of 40 km the longest distance is 40 km. A tower 56 km
            % from K1 stays on at 100 dBm/MHz with no clutter, so no set is protected.
            % Runs the whole pipeline. Needs the ITM terrain tiles
            tc.assumeTrue(isfolder(getenv("MATLAB_ITM_TERRAIN_DIR")), "no terrain folder");
            v = agg_test_case_rev1("values", tc.Tmp);
            v.Run.min_binaray_spacing = 40;
            v.Run.bs_eirp_dbm_mhz = 100;
            v.Run.tf_clutter = 0;
            v.Run.mc_draw_sets = 2;
            book = agg_test_case_rev1("write", tc.Tmp, v);
            mse = fileparts(fileparts(which("stable_hash_rev1")));
            args = {"workbook", book, "rev_folder", fullfile(tc.Tmp, "Rev3"), "check_only", false, "workers", 0, "matlab_single_entry", mse}; %#ok<NASGU> used in evalc
            [text, r] = evalc("run_aggregate_rev1(args{:})");
            k = r.summary.data_label1 == "K1";
            tc.assertEqual(r.summary.part2(k), "not_protected");
            tc.verifySubstring(string(text), "WARNING: K1: 2 of 2 sets of draws aren't protected");
        end
    end
end

function [rev, csd] = four_towers(folder)
[rev, csd] = mc_test_folder_rev1(folder, "Rev3", sites="K1", run=struct(mc_size=2000));
at = @(x) fullfile(rev, "K1", x + ".mat");
bs = load(at("K1_sim_array_list_bs")).sim_array_list_bs(1:4, :);
limit = csd{2, string(csd(1, :)) == "dpa_threshold"};
bs(:, 4) = limit - 5 + 200 + [30; 0; 0.5; 10*log10(1.9)];
loss = repmat(200, 4, 5);
loss(2, 1:2) = 200 - 1.45*[1, 40/49];
zero = zeros(4, 1);
put(at("K1_sim_array_list_bs"), "sim_array_list_bs", bs);
put(at("K1_tx_geometry"), "tx_geometry", struct(dist_km=[1; 1; 5.2; 7], az_site_to_tx_deg=zero, rx_gain_dbi=zero, tx_gain_db=zero));
put(at("ITM_pathloss_1_3_K1"), "pathloss", loss);
put(at("P2108_clutter_loss_1_3_K1"), "clutter_loss", zeros(4, 5));
c = dir(fullfile(rev, "K1", "pathloss_*", "chunk_*.mat"));
c = fullfile(c.folder, c.name);
put(c, "key", bs(:, 1:3));
put(c, "loss_db", loss);
end

function put(file, name, value)
s = load(file);
s.(name) = value;
save(file, "-struct", "s");
end
