classdef test_redteam_operation_rev1 < matlab.unittest.TestCase
    %TEST_REDTEAM_OPERATION_REV1 Red team findings RT-15 to RT-18, RT-22 to RT-24, and RT-27 to RT-29.
    %   Made-up Kansas sites from agg_test_case_rev1 (K1, K2). Needs MATLAB_SINGLE_ENTRY. DRAFT//PRE-DECISIONAL.
    properties
        Tmp
        Book
    end
    properties (TestParameter)
        label = struct(parent="..", blank="")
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
            tc.Book = agg_test_case_rev1("write", tc.Tmp, agg_test_case_rev1("values", tc.Tmp));
        end
    end
    methods
        function [b, rev] = finished(tc, name)
            rev = fullfile(tc.Tmp, name);
            b = init_aggregate_rev_folder_rev1(1, tc.Book, rev);
            part0_sim_points_rev15(1, rev, b.cell_sim_data, b.towers);
        end
        function msg = message_of(~, fn)
            msg = "";
            try
                fn();
            catch e
                msg = string(e.message);
            end
        end
    end
    methods (Test)
        function symlinked_site_folder_is_not_emptied(tc)
            % Rev7/K1 points at a folder outside the Rev folder that holds
            % one file. Nothing outside the Rev folder may be deleted: the
            % file is still there afterward, whether or not the run stops
            rev = fullfile(tc.Tmp, "Rev7");
            b = init_aggregate_rev_folder_rev1(1, tc.Book, rev);
            own = fullfile(tc.Tmp, "own");
            mkdir(own);
            writelines("keep", fullfile(own, "notes.txt"));
            system("ln -s '" + own + "' '" + fullfile(rev, "K1") + "'");
            tc.message_of(@() part0_sim_points_rev15(1, rev, b.cell_sim_data, b.towers));
            tc.verifyTrue(isfile(fullfile(own, "notes.txt")));
        end
        function odd_label_deletes_nothing_outside_a_site_folder(tc, label)
            % Label ".." makes the site folder the Rev folder's parent, and ""
            % makes it the Rev folder. Expected: both files below survive
            rev = fullfile(tc.Tmp, "in", "Rev7");
            mkdir(fullfile(tc.Tmp, "in"));
            b = init_aggregate_rev_folder_rev1(1, tc.Book, rev);
            writelines("keep", fullfile(tc.Tmp, "in", "notes.txt"));
            c = b.cell_sim_data([1 2], :);
            c{2, 1} = char(label);
            tc.message_of(@() part0_sim_points_rev15(1, rev, c, b.towers));
            tc.verifyTrue(isfile(fullfile(tc.Tmp, "in", "notes.txt")));
            tc.verifyTrue(isfile(fullfile(rev, "cell_sim_data.mat")));
        end
        function folder_that_cannot_be_written_is_not_called_another_build(tc)
            % No other server exists. The error has to come at once (well
            % under the wait of 3 s) and not blame another build
            rev = fullfile(tc.Tmp, "Rev7");
            mkdir(rev);
            fileattrib(rev, "-w");
            back = onCleanup(@() fileattrib(rev, "+w"));
            t = tic;
            msg = tc.message_of(@() init_aggregate_rev_folder_rev1(1, tc.Book, rev, wait_s=3));
            tc.verifyLessThan(toc(t), 3);
            tc.verifyFalse(contains(msg, "started by another build"), msg);
        end
        function tilde_path_builds(tc)
            % "~/..." is a normal Mac path that mkdir and isfolder accept.
            % Expected: the folder is built (reused = false)
            name = "rt_b_" + extractAfter(string(tempname), strlength(tempdir));
            mkdir("~/" + name);
            back = onCleanup(@() rmdir("~/" + name, "s"));
            b = init_aggregate_rev_folder_rev1(1, tc.Book, "~/" + name + "/Rev7", wait_s=1);
            tc.verifyFalse(b.reused);
        end
        function build_killed_part_way_can_be_restarted(tc)
            % What a killed build leaves: the claim, naming a process that
            % isn't running, and some run files, but no record. Expected: a
            % rerun on the same folder builds it
            rev = fullfile(tc.Tmp, "Rev7");
            mkdir(rev);
            host = string(java.net.InetAddress.getLocalHost().getHostName());
            writelines(host + ", process 99999999, 2026-12-28 00:00:00", fullfile(rev, "aggregate_building.txt"));
            mc_size = 100;
            save(fullfile(rev, "mc_size.mat"), "mc_size");
            msg = tc.message_of(@() init_aggregate_rev_folder_rev1(1, tc.Book, rev, wait_s=1));
            tc.verifyEqual(msg, "");
            tc.verifyTrue(isfile(fullfile(rev, "aggregate_rev_record.mat")));
        end
        function zero_padded_rev_number_matches_part1(tc)
            % Part 1 reads the number: Rev07 is 7, so it looks for
            % K1_file_7_grid_points_status.mat. Expected: that marker is
            % there, or the name Rev07 is refused before anything is written
            rev = fullfile(tc.Tmp, "Rev07");
            msg = tc.message_of(@() tc.finished("Rev07"));
            tc.verifyTrue(msg ~= "" || isfile(fullfile(rev, "K1", "K1_file_7_grid_points_status.mat")));
        end
        function recomputed_site_leaves_no_old_distance_in_the_summary(tc)
            % cell_neighborhood_dataITM_7.mat is the old Part 2's table of
            % distances (label, done, km, moved). neighborhood_data_scrap_rev1
            % redoes only rows with done = 0. K1 is recomputed, so its row
            % has to go back to 0; K2 stays 1
            [b, rev] = tc.finished("Rev7");
            cell_status = {'K1', 1, 37, 5; 'K2', 1, 40, 6};
            save(fullfile(rev, "cell_neighborhood_dataITM_7.mat"), "cell_status");
            delete(fullfile(rev, "K1", "K1_sim_inputs.mat"));
            part0_sim_points_rev15(1, rev, b.cell_sim_data, b.towers);
            s = load(fullfile(rev, "cell_neighborhood_dataITM_7.mat")).cell_status;
            tc.verifyEqual([s{:, 2}], [0 1]);
        end
        function copied_rev_folder_keeps_its_results(tc)
            % A copy that doesn't keep dates can put the marker 1 s before
            % _sim_inputs.mat. The row, hash, and revision still match, so
            % the Part 2 result has to survive
            [b, rev] = tc.finished("Rev7");
            x = 1;
            result = fullfile(rev, "K1", "BaseStation_K1_7_all_data_stats_binary.mat");
            save(result, "x");
            java.io.File(fullfile(rev, "K1", "K1_file_7_grid_points_status.mat")).setLastModified(int64(1.7e12));
            java.io.File(fullfile(rev, "K1", "K1_sim_inputs.mat")).setLastModified(int64(1.7e12 + 1000));
            part0_sim_points_rev15(1, rev, b.cell_sim_data, b.towers);
            tc.verifyTrue(isfile(result));
        end
        function corrupt_site_file_is_not_current(tc)
            % part0_is_current_rev1's help: "A file that won't load counts as
            % not current". Expected: false, so a rerun repairs the site
            [b, rev] = tc.finished("Rev7");
            writelines("junk", fullfile(rev, "K1", "K1_tx_geometry.mat"));
            [tf, why] = part0_is_current_rev1(1, rev, "K1", b.cell_sim_data(2, 1:end - 1), "part0_base_stations_rev3");
            tc.verifyEqual({tf, why}, {false, "_tx_geometry.mat is damaged"});
            tc.verifyTrue(part0_is_current_rev1(1, rev, "K2", b.cell_sim_data(3, 1:end - 1), "part0_base_stations_rev3"));   % the same question, nothing damaged
        end
        function ready_check_compares_the_three_reliability_lists(tc)
            % Path loss gets one column for each value of reliability (K).
            % A move list of 2K values can't line up, so one row is expected
            [~, rev] = tc.finished("Rev7");
            move_list_reliability = repmat(load(fullfile(rev, "reliability.mat")).reliability, 2, 1);
            save(fullfile(rev, "move_list_reliability.mat"), "move_list_reliability");
            tc.verifyEqual(height(check_rev_folder_ready_rev1(1, rev, tf_error=false)), 1);
        end
        function changed_code_needs_a_new_rev_folder(tc)
            % RT-15. The record and each site file hold a hash of the code.
            % A record from other code is refused. A site made by other code
            % isn't current, so Part 0 computes it again
            [b, rev] = tc.finished("Rev7");
            now_code = part0_code_sha256_rev1();
            tc.verifyEqual(strlength(now_code), 64);
            tc.verifyEqual(string(load(fullfile(rev, "K1", "K1_sim_inputs.mat")).part0_code_sha256), now_code);
            [tf, why] = part0_is_current_rev1(1, rev, "K1", b.cell_sim_data(2, 1:end - 1), "part0_base_stations_rev3", "other");
            tc.verifyEqual({tf, why}, {false, "the code changed"});
            r = load(fullfile(rev, "aggregate_rev_record.mat"));
            r.aggregate_rev_record.code_sha256 = "other";
            save(fullfile(rev, "aggregate_rev_record.mat"), "-struct", "r");
            msg = tc.message_of(@() init_aggregate_rev_folder_rev1(1, tc.Book, rev, wait_s=1));
            tc.verifySubstring(msg, "the code");
        end
        function code_hash_ignores_line_ends_and_sees_an_edit(tc)
            % The same text with CRLF is the same code (git on Windows). One
            % changed character isn't
            f = tc.Tmp;
            write = @(name, s) fclose_after(fullfile(f, name), s);
            write("a.m", sprintf('x = 1;\ny = 2;\n'));
            h1 = part0_code_sha256_rev1(f, "a");
            write("a.m", sprintf('x = 1;\r\ny = 2;\r\n'));
            tc.verifyEqual(part0_code_sha256_rev1(f, "a"), h1);
            write("a.m", sprintf('x = 1;\ny = 3;\n'));
            tc.verifyNotEqual(part0_code_sha256_rev1(f, "a"), h1);
        end
        function code_hash_covers_every_function_used(tc)
            % A new helper that isn't on the list could change without a new hash
            % (the shared Part 0 has its own test, in matlab_single_entry)
            src = fullfile(fileparts(fileparts(mfilename("fullpath"))), "src");
            used = string(matlab.codetools.requiredFilesAndProducts(cellstr(fullfile(src, "init_aggregate_rev_folder_rev1.m"))));
            [folder, name] = fileparts(used);
            [~, listed] = aggregate_build_code_sha256_rev1();
            tc.verifyEqual(sort([listed; "single_entry_cell_sim_data_rev1"]), unique(name(folder == src)).');
            [~, single] = aggregate_build_code_sha256_rev1("single_entry");
            tc.verifyEqual(sort(single), unique(name(folder == src)).');
        end
        function stopped_build_of_this_session_can_be_restarted(tc)
            % Ctrl+C leaves a claim that names this MATLAB process. The same
            % process can't be building twice, so the rerun takes it over
            rev = fullfile(tc.Tmp, "Rev7");
            mkdir(rev);
            tc.verifyTrue(claim_take_rev1(fullfile(rev, "aggregate_building.txt")));
            b = init_aggregate_rev_folder_rev1(1, tc.Book, rev, wait_s=1);
            tc.verifyFalse(b.reused);
        end
        function claim_of_another_computer_is_respected(tc)
            claim = fullfile(tc.Tmp, "c.txt");
            writelines("some-other-computer, process 99999999, 2026-12-28 00:00:00", claim);
            tc.verifyFalse(claim_is_dead_rev1(claim));
            tc.verifyFalse(claim_take_rev1(claim));
            host = string(java.net.InetAddress.getLocalHost().getHostName());
            writelines(host + ", process 99999999, 2026-12-28 00:00:00", claim);
            tc.verifyTrue(claim_is_dead_rev1(claim));
        end
        function ready_check_finds_nan_in_the_polygon(tc)
            [~, rev] = tc.finished("Rev7");
            base_polygon = [NaN NaN];                            % Part 2 draws the zone from it: 1 problem
            save(fullfile(rev, "K1", "K1_base_polygon.mat"), "base_polygon");
            tc.verifyEqual(height(check_rev_folder_ready_rev1(1, rev, tf_error=false)), 1);
        end
    end
end

function fclose_after(file, s)
id = fopen(file, "w");
fwrite(id, s);
fclose(id);
end
