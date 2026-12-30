classdef test_redteam_part1_rev1 < matlab.unittest.TestCase
    %TEST_REDTEAM_PART1_REV1 Independent red team, 2026-12-29 (RT-49 to RT-59): tests that fail on 6ee5f23.
    %   The reviewer's nine tests come first. The ones after them came with the fixes.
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
        function site_taken_out_of_the_run(tc)
            % K1 and K2 are finished. K2 goes to run = no, and the folder is
            % updated with tf_recalculate = true. Expected: the run goes on
            % with K1 alone (1 site)
            v = agg_test_case_rev1("values", tc.Tmp);
            agg_test_case_rev1("write", tc.Tmp, v);
            tc.go();
            v.Locations.run(2) = 0;
            agg_test_case_rev1("write", tc.Tmp, v);
            [id, msg] = tc.failure(@() tc.go("tf_recalculate", true));
            tc.verifyEqual(id, "", msg);
        end
        function stopped_update_on_another_computer_follow_the_message(tc)
            % An update on another computer deletes the record, writes some
            % files, and is killed. The message says to delete the claim and
            % run again. Expected: doing that works
            v = agg_test_case_rev1("values", tc.Tmp);
            book = agg_test_case_rev1("write", tc.Tmp, v);
            tc.go();
            rev = fullfile(tc.Tmp, "Rev7");
            claim = fullfile(rev, "aggregate_building.txt");
            delete(fullfile(rev, "aggregate_rev_record.mat"));
            writelines("some-other-computer, process 4242, 2026-12-28 00:00:00", claim);
            [~, msg] = tc.failure(@() init_aggregate_rev_folder_rev1(1, book, rev, wait_s=1, tf_update=true));
            tc.assertSubstring(msg, "delete " + claim + " and run again");
            delete(claim);
            [id, msg] = tc.failure(@() init_aggregate_rev_folder_rev1(1, book, rev, wait_s=1, tf_update=true));
            tc.verifyEqual(id, "", msg);
        end
        function repeated_satellite_is_a_workbook_problem(tc)
            % EAST listed twice for K1. Expected: it runs as EAST alone, or
            % agg:Workbook names the cell
            v = agg_test_case_rev1("values", tc.Tmp);
            v.Run.rx_gain_model = "s580";
            v.Locations.satellites(1) = "EAST EAST";
            agg_test_case_rev1("write", tc.Tmp, v);
            [id, msg] = tc.failure(@() tc.go("check_only", true));
            tc.verifyTrue(ismember(id, ["", "agg:Workbook"]), id + ": " + msg);
        end
        function dish_too_small_names_the_site(tc)
            % The workbook takes 0.3 m. At 2000 MHz D/lambda = 0.3/0.1499 =
            % 2.00, phi_r = 100/2 = 50 degrees, past phi_b = 47.86, so the
            % pattern isn't defined. Expected: the message names K2
            v = agg_test_case_rev1("values", tc.Tmp);
            v.Run.rx_gain_model = "s580";
            v.Locations.ant_diameter_m(2) = 0.3;
            agg_test_case_rev1("write", tc.Tmp, v);
            [~, msg] = tc.failure(@() tc.go("check_only", true));
            tc.verifySubstring(msg, "K2");
        end
        function nearest_row_across_north(tc)
            % A tower 10 km out at azimuth 359.97. The rows on each side are
            % 359.9 (0.07 away) and 0 (0.03 away): row 0, gain 5
            [lat, lon] = reckon(38.5, -98.5, km2deg(10), 359.97);
            g = part0_tx_geometry_rev1(1, [lat lon 20 60 1 1 0 0 1], [38.5 -98.5 12], ...
                {[(0:0.1:359.9).', [5; zeros(3599, 1)]]}, [(-180:180).', zeros(361, 1)]);
            tc.verifyEqual(g.az_site_to_tx_deg, 359.97, AbsTol=1e-6);
            tc.verifyEqual(g.rx_gain_dbi, 5);
        end
        function renamed_case_of_a_label(tc)
            % K1 becomes k1. macOS and Windows see one folder
            v = agg_test_case_rev1("values", tc.Tmp);
            agg_test_case_rev1("write", tc.Tmp, v); tc.go();
            v.Locations.data_label1(1) = "k1";
            agg_test_case_rev1("write", tc.Tmp, v);
            [id, msg] = tc.failure(@() tc.go("tf_recalculate", true));
            tc.verifyEqual(id, "", msg);
        end
        function site_folder_linked_to_another_site(tc)
            % RT-17. K2's folder is a link to K1's folder, inside the same
            % Rev folder. Expected: Part 0 refuses it, and K1's finished
            % files are still there
            v = agg_test_case_rev1("values", tc.Tmp);
            rev = fullfile(tc.Tmp, "Rev7");
            b = init_aggregate_rev_folder_rev1(1, agg_test_case_rev1("write", tc.Tmp, v), rev);
            part0_sim_points_rev15(1, rev, b.cell_sim_data([1 2], :), b.towers);
            system("ln -s '" + fullfile(rev, "K1") + "' '" + fullfile(rev, "K2") + "'");
            tc.failure(@() part0_sim_points_rev15(1, rev, b.cell_sim_data([1 3], :), b.towers));
            tc.verifyTrue(isfile(fullfile(rev, "K1", "K1_sim_array_list_bs.mat")));
        end
        function shallow_curve_just_over_the_slope_rule(tc)
            % RT-25. 3 dB at 0.1 MHz and 20.2 dB at 5 MHz: (20.2 - 3)/log10(50)
            % = 10.12 dB per decade, so the rule of 10 lets it through. A flat
            % 10 MHz carrier. k*T for 200 K in 1 MHz is -115.59 dBm, and I/N
            % -6 dB gives -121.59 dBm/MHz. The help says that the part of the
            % curve outside the carrier barely changes the result
            try
                out = aggregate_fdr_threshold_rev2(1, [100 5000], [3 20.2], 10, 0, 200, -6);
            catch e
                tc.verifyEqual(string(e.identifier), "agg:Fdr");
                return
            end
            tc.verifyEqual(out.threshold_dbm_mhz, -121.59, AbsTol=0.1);
        end
        function part1_code_is_part_of_the_code_check(tc)
            % The runner says that tf_recalculate = false refuses a folder
            % built from other code. Part 1 is in matlab_single_entry, p2p/src.
            % Expected: its file is hashed, here or in Part 1's own digest
            [~, names] = part0_code_sha256_rev1();
            part1 = "part1_calc_pathloss_clutter2108_dist_max64_rev18";
            text = string(fileread(which(part1)));
            tc.verifyTrue(ismember(part1, names) || contains(text, "part0_code_sha256_rev1") || contains(text, "mfilename"));
        end
        % ---- Added with the fixes
        function dropped_site_is_moved_and_nothing_is_lost(tc)
            % RT-49. K2 leaves the run. Its files, and one that isn't Part
            % 0's, are in "set aside" afterward, and K1 isn't computed again
            v = agg_test_case_rev1("values", tc.Tmp); agg_test_case_rev1("write", tc.Tmp, v); tc.go();
            rev = fullfile(tc.Tmp, "Rev7");
            writelines("keep", fullfile(rev, "K2", "ITM_pathloss_1_7_K2.mat"));
            before = sort(string({dir(fullfile(rev, "K2", "*.mat")).name}));
            v.Locations.run(2) = 0; agg_test_case_rev1("write", tc.Tmp, v);
            r = tc.go("tf_recalculate", "part2");
            tc.verifyEqual(r.summary.part0, "skipped");
            tc.verifyFalse(isfolder(fullfile(rev, "K2")));
            d = dir(fullfile(rev, "set aside", "K2 *", "*.mat"));
            tc.verifyEqual(sort(string({d.name})), before);
            tc.go();                                       % and a second server just joins
            % K2 comes back, and leaves again: two folders, one for each time
            v.Locations.run(2) = 1; agg_test_case_rev1("write", tc.Tmp, v); tc.go("tf_recalculate", "part2");
            v.Locations.run(2) = 0; agg_test_case_rev1("write", tc.Tmp, v); tc.go("tf_recalculate", "part2");
            tc.verifyNumElements(dir(fullfile(rev, "set aside", "K2 *", "K2_sim_inputs.mat")), 2);
        end
        function only_site_folders_are_moved(tc)
            % A folder of the user's own stays, and the ready check names it.
            % K7, left by an earlier version, is a site's: tf_recalculate =
            % false names it and what to do, and tf_recalculate moves it
            v = agg_test_case_rev1("values", tc.Tmp); agg_test_case_rev1("write", tc.Tmp, v); tc.go();
            rev = fullfile(tc.Tmp, "Rev7");
            mkdir(fullfile(rev, "K7")); x = 1; save(fullfile(rev, "K7", "K7_sim_inputs.mat"), "x");
            [id, msg] = tc.failure(@() tc.go());
            tc.verifyEqual(id, "agg:NotReady");
            tc.verifySubstring(msg, "K7: "); tc.verifySubstring(msg, "tf_recalculate");
            tc.go("tf_recalculate", "part2");
            tc.verifyNumElements(dir(fullfile(rev, "set aside", "K7 *", "K7_sim_inputs.mat")), 1);
            mkdir(fullfile(rev, "mine")); writelines("a", fullfile(rev, "mine", "notes.txt"));
            [id, msg] = tc.failure(@() tc.go("tf_recalculate", "part2"));
            tc.verifyEqual(id, "agg:NotReady"); tc.verifySubstring(msg, "mine: ");
            tc.verifyTrue(isfile(fullfile(rev, "mine", "notes.txt")));
        end
        function dropped_site_in_use_stays(tc)
            % Another computer claimed K2 just now. Expected: the update stops,
            % names the claim, and K2 is where it was. After the claim goes, it works
            v = agg_test_case_rev1("values", tc.Tmp); agg_test_case_rev1("write", tc.Tmp, v); tc.go();
            rev = fullfile(tc.Tmp, "Rev7"); claim = fullfile(rev, "K2", "K2_part0_claim.txt");
            writelines("some-other-computer, process 4242, 2026-12-29 00:00:00", claim);
            v.Locations.run(2) = 0; agg_test_case_rev1("write", tc.Tmp, v);
            [id, msg] = tc.failure(@() tc.go("tf_recalculate", true));
            tc.verifyEqual(id, "agg:SetAside"); tc.verifySubstring(msg, claim);
            tc.verifyTrue(isfile(fullfile(rev, "K2", "K2_sim_inputs.mat")));
            delete(claim);
            [id, msg] = tc.failure(@() tc.go("tf_recalculate", true));
            tc.verifyEqual(id, "", msg);
        end
        function stopped_update_keeps_the_path_loss(tc)
            % RT-50, through the runner, with the message followed word for
            % word. Without tf_recalculate it stops and says to set it
            v = agg_test_case_rev1("values", tc.Tmp); agg_test_case_rev1("write", tc.Tmp, v); tc.go();
            rev = fullfile(tc.Tmp, "Rev7"); loss = fullfile(rev, "K1", "ITM_pathloss_1_7_K1.mat");
            writelines("path loss", loss);
            delete(fullfile(rev, "aggregate_rev_record.mat")); delete(fullfile(rev, "aggregate_building.txt"));
            [id, msg] = tc.failure(@() tc.go());
            tc.verifyEqual(id, "agg:RevFolder"); tc.verifySubstring(msg, "tf_recalculate");
            r = tc.go("tf_recalculate", "part2");
            tc.verifyEqual(r.summary.part0, ["skipped"; "skipped"]);
            tc.verifyEqual(strip(string(fileread(loss))), "path loss");
        end
        function limit_stays_within_a_twentieth_of_a_db(tc)
            % RT-53, both sides of 0.05 dB, on a 10 MHz carrier. The limit is
            % k*T in 1 MHz for 200 K, -115.589 dBm, plus I/N of -6: -121.589.
            % A curve of 3 dB at 100 kHz, 20 at 200, and 60 at 1000 is well
            % inside. The same 3 dB point with a slope just over the old rule
            % of 10 dB per decade isn't, at any width
            out = aggregate_fdr_threshold_rev2(1, [100 200 1000], [3 20 60], 10, 0, 200, -6);
            tc.verifyEqual(out.threshold_dbm_mhz, -121.589, AbsTol=0.001);
            for f = [0.01 0.1 1]
                tc.verifyError(@() aggregate_fdr_threshold_rev2(1, [100 5000]*f, [3 20.2], 10, 0, 200, -6), "agg:Fdr");
            end
        end
        function repeated_satellite_names_its_row(tc)
            % RT-57. K2 is on row 3 of Locations
            v = agg_test_case_rev1("values", tc.Tmp);
            v.Locations.satellites(2) = "EAST WEST EAST";
            [id, msg] = tc.failure(@() read_aggregate_workbook_rev1(1, agg_test_case_rev1("write", tc.Tmp, v)));
            tc.verifyEqual(id, "agg:Workbook");
            tc.verifySubstring(msg, "Locations row 3 (satellites): EAST is listed twice");
        end
        function another_programs_folder_is_never_taken_up(tc)
            % A single-entry Rev folder has a cell_sim_data.mat too, with no
            % tower_file_sha256 column. Expected: refused, and not one file changed
            rev = fullfile(tc.Tmp, "Rev7"); mkdir(rev);
            book = agg_test_case_rev1("write", tc.Tmp, agg_test_case_rev1("values", tc.Tmp));
            cell_sim_data = {'data_label1', 'latitude'; 'K1', 38.5};
            save(fullfile(rev, "cell_sim_data.mat"), "cell_sim_data");
            id = tc.failure(@() init_aggregate_rev_folder_rev1(1, book, rev, wait_s=1, tf_update=true));
            tc.verifyEqual(id, "agg:RevFolder");
            d = dir(rev);
            tc.verifyEqual(string({d(~[d.isdir]).name}), "cell_sim_data.mat");
            tc.verifySize(load(fullfile(rev, "cell_sim_data.mat")).cell_sim_data, [2 2]);
        end
    end
end
