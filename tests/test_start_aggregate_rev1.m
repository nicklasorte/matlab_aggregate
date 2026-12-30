classdef test_start_aggregate_rev1 < matlab.unittest.TestCase
    %TEST_START_AGGREGATE_REV1 The one-file starter, and the made-up example that it runs.
    %   The starter's download needs the network, so these tests stop before
    %   it, or give it a folder that is already there. A full check is a run in
    %   an empty folder.
    %   Run with: runtests('test_start_aggregate_rev1')
    %
    %   DRAFT//PRE-DECISIONAL.

    properties
        Tmp
        Mse
    end

    methods (TestClassSetup)
        function paths(tc)
            p = agg_test_case_rev1("paths");
            tc.assumeNotEmpty(p, "matlab_single_entry not found");
            root = fileparts(fileparts(mfilename("fullpath")));
            starter = fileparts(string(dir(fullfile(root, "**", "start_aggregate_rev1.m")).folder) + filesep);    % the top folder, or one of its own
            for f = [p, fullfile(root, "examples"), starter]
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

    methods (Test)
        function example_passes_the_check(tc)
            % The receiver, 2001 MHz with 2 MHz on each side, is inside the
            % 1995 to 2005 MHz carrier. Two sites, and towers near both
            book = make_example_workbook_rev1(tc.Tmp);
            args = {"workbook", book, "rev_folder", fullfile(tc.Tmp, "Rev1"), "matlab_single_entry", tc.Mse, "workers", 0}; %#ok<NASGU> used in evalc
            [~, r] = evalc("run_aggregate_rev1(args{:})");
            tc.verifyEqual(r.summary.data_label1, ["A"; "B"]);
            tc.verifyGreaterThan(min(r.summary.towers_in_range), 100);
        end

        function bad_settings_stop_before_a_download(tc)
            bad = {{"speed", 1}, {"rev_number", -1}, {"rev_number", 1.75}, {"workers", "two"}, {"version", "newest"}, {"workbook", "nowhere.xlsx"}, {"workers", -1}};
            for b = bad
                tc.verifyError(@() start_aggregate_rev1(b{1}{:}, "folder", tc.Tmp), "aggStart:Settings");
            end
            tc.verifyFalse(isfolder(fullfile(tc.Tmp, "code")));
        end

        function rev_number_is_already_set(tc)
            % Pressing Run with nothing filled in makes Rev1
            text = fileread(which("start_aggregate_rev1"));
            tc.verifyMatches(text, "s\.rev_number\s+= 1;");
        end

        function files_that_arent_a_download_stay(tc)
            folder = fullfile(tc.Tmp, "code", "matlab_aggregate");
            mkdir(folder);
            writelines("mine", fullfile(folder, "notes.txt"));
            tc.verifyError(@() start_aggregate_rev1("folder", tc.Tmp), "aggStart:Download");
            tc.verifyTrue(isfile(fullfile(folder, "notes.txt")));
        end
    end
end
