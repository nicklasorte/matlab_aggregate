classdef test_mitigation_input_rev1 < matlab.unittest.TestCase
    %TEST_MITIGATION_INPUT_REV1 The mitigation_dB input: a list, a range, and what Excel does to a typed range.
    %   Check M14 of the plan, the input side. Made-up
    %   sites in Kansas (agg_test_case_rev1).
    %   Run with: runtests('test_mitigation_input_rev1')

    properties
        Tmp
    end

    properties (TestParameter)
        % What the cell holds, and the reductions the reader must return.
        % Worked out by hand: a range is start:step:stop, and the list comes
        % back rising, as the reliability list does
        good = struct( ...
            list={{"0 10 20 30", [0 10 20 30]}}, ...
            range={{"0:10:30", [0 10 20 30]}}, ...                       % the usual one
            range_of_3={{"0:3:30", [0 3 6 9 12 15 18 21 24 27 30]}}, ...
            uneven={{"0 3 10 25", [0 3 10 25]}}, ...
            falling_range={{"30:-10:0", [0 10 20 30]}}, ...
            two_part_range={{"0:2", [0 1 2]}}, ...                       % MATLAB's start:stop has a step of 1
            range_and_values={{"0 5:5:15 40", [0 5 10 15 40]}}, ...
            fractions={{"0:2.5:5", [0 2.5 5]}}, ...
            commas={{"0, 10, 20", [0 10 20]}}, ...
            only_zero={{"0", 0}})
        % A cell the reader must refuse, and text the message must hold
        bad = struct( ...
            no_zero={{"10 20 30", "must hold 0"}}, ...
            no_zero_range={{"10:10:30", "must hold 0"}}, ...
            negative={{"-10 0 10", "outside 0 to 200"}}, ...
            repeat={{"0 10 10 20", "10 is there twice"}}, ...
            repeat_from_a_range={{"0:10:30 20", "20 is there twice"}}, ...
            zero_step={{"0:0:30", "isn't a number"}}, ...
            empty_range={{"30:10:0", "isn't a number"}}, ...
            four_parts={{"0:10:30:40", "isn't a number"}}, ...
            words={{"0:ten:30", "isn't a number"}}, ...
            code={{"0:10:30;disp(pi)", "isn't a number"}})
    end

    methods (TestClassSetup)
        function paths(tc)
            root = fileparts(fileparts(mfilename("fullpath")));
            for p = "src"
                tc.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, p)));
            end
        end
    end
    methods (TestMethodSetup)
        function temp(tc)
            tc.Tmp = string(tc.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
        end
    end

    methods
        function file = book(tc, mitigation)
            v = agg_test_case_rev1("values", tc.Tmp);
            v.Run.mitigation_dB = mitigation;
            file = agg_test_case_rev1("write", tc.Tmp, v);
        end
        function ref = cell_of(~, file)
            % Where mitigation_dB's value is on the Run sheet, for example "B40"
            names = string(readcell(file, Sheet="Run", Range="A:A"));
            ref = "B" + find(names == "mitigation_dB");
        end
        function msg = problems(tc, file)
            msg = "";
            try
                read_aggregate_workbook_rev1(1, file);
                tc.verifyFail("the reader took the workbook");
            catch e
                tc.verifyEqual(string(e.identifier), "agg:Workbook");
                msg = string(e.message);
            end
        end
    end

    methods (Test)
        function each_site_has_its_own_list(tc)
            % K1 has a range, K2 is blank and takes the run's list, K3 has 0
            v = agg_test_case_rev1("values", tc.Tmp);
            v.Run.mitigation_dB = "0 5";
            v.Locations.array_mitigation = ["0:10:30"; ""; "0"];
            in = read_aggregate_workbook_rev1(1, agg_test_case_rev1("write", tc.Tmp, v));
            tc.verifyEqual(in.Locations.array_mitigation, {[0 10 20 30]; [0 5]; 0});
            v.Locations.array_mitigation = ["10 20"; "0 10 10"; "0:ten:30"];
            msg = tc.problems(agg_test_case_rev1("write", tc.Tmp, v));
            tc.verifySubstring(msg, "Locations row 2 (array_mitigation): must hold 0");
            tc.verifySubstring(msg, "Locations row 3 (array_mitigation): 10 is there twice");
            tc.verifySubstring(msg, "isn't a number");
        end

        function a_list_or_a_range(tc, good)
            in = read_aggregate_workbook_rev1(1, tc.book(good{1}));
            tc.verifyEqual(in.Run.mitigation_dB, good{2}, AbsTol=1e-12);
        end

        function a_vector_from_code(tc)
            % A script that fills the workbook passes numbers, not text
            in = read_aggregate_workbook_rev1(1, tc.book(0:10:30));
            tc.verifyEqual(in.Run.mitigation_dB, [0 10 20 30]);
        end

        function range_equals_list(tc)
            % M14: 0:10:30 and 0 10 20 30 are the same input
            a = read_aggregate_workbook_rev1(1, tc.book("0:10:30"));
            delete(fullfile(tc.Tmp, "w.xlsx"));
            b = read_aggregate_workbook_rev1(1, tc.book("0 10 20 30"));
            tc.verifyEqual(a.Run, b.Run);
        end

        function blank_is_zero(tc)
            v = agg_test_case_rev1("values", tc.Tmp);
            in = read_aggregate_workbook_rev1(1, agg_test_case_rev1("write", tc.Tmp, v));
            tc.verifyEqual(in.Run.mitigation_dB, 0);
        end

        function refused_and_named_by_cell(tc, bad)
            file = tc.book(bad{1});
            msg = tc.problems(file);
            tc.verifySubstring(msg, "Run!" + tc.cell_of(file) + " (mitigation_dB)");
            tc.verifySubstring(msg, bad{2});
        end

        function excel_time_is_refused(tc)
            % Someone types 0:10:30 in a General cell. Excel stores the time
            % of day 0:10:30, which is (10*60 + 30)/86400 = 0.0072917 of a
            % day, with the format h:mm:ss. readcell returns the number
            % 0.0073 (checked in R2025b), which would run as a 0.0073 dB
            % reduction
            file = tc.book(0);
            ref = tc.cell_of(file);
            agg_test_xlsx_cell_rev1("time", file, "Run", ref, 630/86400);
            tc.verifyEqual(readcell(file, Sheet="Run", Range=ref + ":" + ref), {630/86400}, AbsTol=1e-15);
            msg = tc.problems(file);
            tc.verifySubstring(msg, "Run!" + ref + " (mitigation_dB)");
            tc.verifySubstring(msg, "time of day");
            tc.verifySubstring(msg, "Text");                              % the fix: the cell's format
            tc.verifySubstring(msg, "0 10 20 30");                        % or a list with spaces
        end

        function excel_time_of_a_larger_range_is_refused(tc)
            % 5:05:30 is (5*3600 + 5*60 + 30)/86400 = 0.2122 of a day: above
            % 0.1, so only the cell's format shows that it is a time
            file = tc.book(0);
            ref = tc.cell_of(file);
            agg_test_xlsx_cell_rev1("time", file, "Run", ref, 18330/86400);
            msg = tc.problems(file);
            tc.verifySubstring(msg, "Run!" + ref + " (mitigation_dB)");
            tc.verifySubstring(msg, "time of day");
        end

        function small_fraction_is_refused(tc)
            % A time pasted as a plain number: the format doesn't show it.
            % No real list has a reduction above 0 and under 0.1 dB
            file = tc.book([0 0.0072917]);
            msg = tc.problems(file);
            tc.verifySubstring(msg, "Run!" + tc.cell_of(file) + " (mitigation_dB)");
            tc.verifySubstring(msg, "under 0.1 dB");
        end

        function template_cell_is_text(tc)
            % In a Text cell, Excel keeps a typed 0:10:30 as text. 49 is
            % Excel's built-in format "@" (Text). The other cells stay General
            blank = make_aggregate_template_rev1(fullfile(tc.Tmp, "blank.xlsx"));
            filled = tc.book("0:10:30");
            for file = [blank, filled]
                ref = tc.cell_of(file);
                tc.verifyEqual(agg_test_xlsx_cell_rev1("format", file, "Run", ref), 49);
                tc.verifyEqual(agg_test_xlsx_cell_rev1("format", file, "Run", "B2"), 0);
                tc.verifyEqual(agg_test_xlsx_cell_rev1("format", file, "Run", "A" + extractAfter(ref, 1)), 0);
            end
            tc.verifyEqual(sheetnames(filled), sheetnames(blank));        % the workbook still opens, with every sheet
            c = readcell(filled, Sheet="Run", Range=tc.cell_of(filled) + ":" + tc.cell_of(filled));
            tc.verifyEqual(string(c{1}), "0:10:30");
            in = read_aggregate_workbook_rev1(1, filled);
            tc.verifyEqual(in.Run.mitigation_dB, [0 10 20 30]);
        end

        function help_says_how(tc)
            c = aggregate_input_columns_rev1();
            help = c.help(c.name == "mitigation_dB");
            tc.verifySubstring(help, "0:10:30");
            tc.verifySubstring(help, "Part 3");
            tc.verifyFalse(contains(help, "No effect"));
        end
    end
end
