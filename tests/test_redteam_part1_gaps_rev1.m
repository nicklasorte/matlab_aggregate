classdef test_redteam_part1_gaps_rev1 < matlab.unittest.TestCase
    %TEST_REDTEAM_PART1_GAPS_REV1 Independent red team, 2026-12-29: tests that pass on 6ee5f23 and fail on a planted error that the committed tests miss.
    %   Made-up Kansas sites (agg_test_case_rev1). Needs MATLAB_SINGLE_ENTRY. DRAFT//PRE-DECISIONAL.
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
        function r = go(tc, varargin)
            args = [{"workbook", fullfile(tc.Tmp, "w.xlsx"), "rev_folder", fullfile(tc.Tmp, "Rev7"), "matlab_single_entry", tc.Mse, ...
                "stop_after", "part0", "check_only", false}, varargin]; %#ok<NASGU>
            [~, r] = evalc("run_aggregate_rev1(args{:})");
        end
        function [id, msg] = failure(~, fn)
            [id, msg] = deal("");
            try
                fn();
            catch e
                id = string(e.identifier); msg = string(e.message);
            end
        end
    end
    methods (Test)
        function damaged_file_alone_makes_a_site_not_current(tc)
            % The committed RT-18 test asks with revision rev2, so it passes
            % whatever the file check does. This one uses the real revision
            v = agg_test_case_rev1("values", tc.Tmp);
            b = init_aggregate_rev_folder_rev1(1, agg_test_case_rev1("write", tc.Tmp, v), fullfile(tc.Tmp, "Rev7"));
            part0_sim_points_rev15(1, fullfile(tc.Tmp, "Rev7"), b.cell_sim_data, b.towers);
            writelines("junk", fullfile(tc.Tmp, "Rev7", "K1", "K1_tx_geometry.mat"));
            [tf, why] = part0_is_current_rev1(1, fullfile(tc.Tmp, "Rev7"), "K1", b.cell_sim_data(2, 1:end - 1), "part0_base_stations_rev3");
            tc.verifyEqual({tf, why}, {false, "_tx_geometry.mat is damaged"});
        end
        function efficiency_reaches_the_pattern(tc)
            % Efficiency 0.5 in place of 0.7: peak gain falls by
            % 10*log10(0.7/0.5) = 1.461 dB, from 43.963 (D/lambda 60.04) to 42.502 dBi
            v = agg_test_case_rev1("values", tc.Tmp);
            v.Run.rx_gain_model = "s580"; v.Run.ant_efficiency = 0.5;
            agg_test_case_rev1("write", tc.Tmp, v);
            tc.go();
            q = load(fullfile(tc.Tmp, "Rev7", "K1", "K1_rx_pointing.mat")).rx_pointing;
            tc.verifyEqual(q.gmax_dbi, 42.502, AbsTol=0.002);
        end
        function row_noise_and_ratio_follow_the_override(tc)
            % K1: 400 K and I/N -10. Single entry's formula, G = 0, 1 MHz:
            % -138.599 + 10*log10(400) - 10 = -122.578, the row's own limit
            v = agg_test_case_rev1("values", tc.Tmp);
            v.Locations.Noise_TempK = [400; NaN; NaN]; v.Locations.in_ratio = [-10; NaN; NaN];
            c = aggregate_cell_sim_data_rev3(1, read_aggregate_workbook_rev1(1, agg_test_case_rev1("write", tc.Tmp, v)));
            get = @(n) c{2, string(c(1, :)) == n};
            tc.verifyEqual([get("Noise_TempK"), get("in_ratio")], [400 -10]);
            tc.verifyEqual(get("dpa_threshold"), -122.578, AbsTol=0.002);
        end
        function copied_folder_is_ready_after_part0(tc)
            % RT-27. The marker is 1 s older than _sim_inputs.mat. Part 0
            % skips the site and renews the marker, so nothing is wrong
            v = agg_test_case_rev1("values", tc.Tmp); agg_test_case_rev1("write", tc.Tmp, v); tc.go();
            f = @(n) java.io.File(fullfile(tc.Tmp, "Rev7", "K1", "K1_" + n + ".mat"));
            f("file_7_grid_points_status").setLastModified(int64(1.7e12)); f("sim_inputs").setLastModified(int64(1.7e12 + 1000));
            r = tc.go();
            tc.verifyEqual(r.summary.part0(1), "skipped");
        end
        function dead_claim_of_a_site_is_taken_over(tc)
            % A process that isn't running claimed K1 just now. Expected: taken over at once, not after 900 s
            v = agg_test_case_rev1("values", tc.Tmp); rev = fullfile(tc.Tmp, "Rev7");
            b = init_aggregate_rev_folder_rev1(1, agg_test_case_rev1("write", tc.Tmp, v), rev);
            mkdir(fullfile(rev, "K1"));
            writelines(claim_host_rev1() + ", process 99999999, 2026-12-29 00:00:00", fullfile(rev, "K1", "K1_part0_claim.txt"));
            r = part0_sim_points_rev15(1, rev, b.cell_sim_data, b.towers, claim_wait_s=1);
            tc.verifyEqual(r.status.', ["computed" "computed"]);
        end
        function failed_build_is_taken_over(tc)
            % Another computer's build stopped with an error, and wrote FAILED. No wait, no refusal
            v = agg_test_case_rev1("values", tc.Tmp); book = agg_test_case_rev1("write", tc.Tmp, v); rev = fullfile(tc.Tmp, "Rev7");
            mkdir(rev);
            writelines(["some-other-computer, process 4242, 2026-12-29 00:00:00"; "FAILED: disk full"], fullfile(rev, "aggregate_building.txt"));
            b = init_aggregate_rev_folder_rev1(1, book, rev, wait_s=1);
            tc.verifyFalse(b.reused);
        end
        function half_updated_folder_has_no_record(tc)
            % The update stops at mc_size.mat, which is a folder here, so it
            % can't be written. Expected: no record is left, so the old
            % workbook can't reuse a folder that is half new
            v = agg_test_case_rev1("values", tc.Tmp); agg_test_case_rev1("write", tc.Tmp, v); tc.go();
            f = fullfile(tc.Tmp, "Rev7", "mc_size.mat"); delete(f); mkdir(fullfile(f, "x"));
            v.Run.mc_size = 200; agg_test_case_rev1("write", tc.Tmp, v);
            id = tc.failure(@() tc.go("tf_recalculate", true));
            tc.verifyEqual(id, "agg:Save");
            tc.verifyFalse(isfile(fullfile(tc.Tmp, "Rev7", "aggregate_rev_record.mat")));
        end
        function site_that_stops_part_way_has_no_marker(tc)
            % K1 is recomputed and stops at its last data file, which is a
            % folder here. Expected: no completion marker, so nothing takes
            % K1 for finished
            v = agg_test_case_rev1("values", tc.Tmp); agg_test_case_rev1("write", tc.Tmp, v); tc.go();
            f = fullfile(tc.Tmp, "Rev7", "K1", "K1_tx_geometry.mat"); delete(f); mkdir(fullfile(f, "x"));
            id = tc.failure(@() tc.go("tf_recalculate", "part0"));
            tc.verifyEqual(id, "agg:Part0Failed");
            tc.verifyFalse(isfile(fullfile(tc.Tmp, "Rev7", "K1", "K1_file_7_grid_points_status.mat")));
        end
    end
end
