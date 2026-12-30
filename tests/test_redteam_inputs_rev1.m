classdef test_redteam_inputs_rev1 < matlab.unittest.TestCase
    %TEST_REDTEAM_INPUTS_REV1 Red team findings RT-20, RT-24, RT-25, and RT-26.
    %   Made-up sites in Kansas (agg_test_case_rev1). Needs MATLAB_SINGLE_ENTRY.
    properties
        Tmp
        Mse
    end
    properties (TestParameter)
        cant_run = {"radius", "step", "satellite", "handsets"}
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
    methods (Test)
        function check_only_refuses_what_the_run_refuses(tc, cant_run)
            % RT-20. Each workbook is refused by the full run, after the Rev
            % folder is built. The check has to refuse or name it too.
            %   radius     100 km isn't a power of 2 (log2(100) = 6.64)
            %   step       0.5 km isn't a whole number of km
            %   satellite  100 E is 161.5 degrees of longitude from K1
            %              (98.5 W); a site sees at most 81.3
            %   handsets   ue_per_sector isn't built
            v = agg_test_case_rev1("values", tc.Tmp);
            switch cant_run
                case "radius"
                    v.Run.sim_radius_km = 100; word = "sim_radius_km";
                case "step"
                    v.Run.min_binaray_spacing = 0.5; word = "min_binaray_spacing";
                case "satellite"
                    v.Run.rx_gain_model = "s580"; v.Satellites.sat_lon_deg(1) = 100; word = "horizon";
                case "handsets"
                    v.Run = rmfield(v.Run, "bs_eirp_dbm_mhz"); v.Run.tx_source = "ue_per_sector";
                    v.Run.ue_eirp_dbm = 23; v.Run.ue_height_m = 1.5; v.Run.ue_per_sector = 3; v.Run.ue_max_dist_km = 1;
                    word = "supported";
            end
            args = {"workbook", agg_test_case_rev1("write", tc.Tmp, v), "matlab_single_entry", tc.Mse}; %#ok<NASGU> evalc
            try
                text = string(evalc("run_aggregate_rev1(args{:})"));
            catch e
                text = string(e.message);
            end
            tc.verifySubstring(text, word);
        end
        function rev_number_with_a_leading_zero(tc)
            % RT-24. Part 1 rev18 reads the number of Rev007 as 7
            % (str2double), so it looks for K1_file_7_grid_points_status.mat.
            % Either the name is refused, or that file is there
            book = agg_test_case_rev1("write", tc.Tmp, agg_test_case_rev1("values", tc.Tmp));
            rev = fullfile(tc.Tmp, "Rev007");
            args = {"workbook", book, "rev_folder", rev, "check_only", false, "stop_after", "part0", "matlab_single_entry", tc.Mse}; %#ok<NASGU> evalc
            try
                evalc("run_aggregate_rev1(args{:})");
            catch e
                tc.verifyTrue(ismember(string(e.identifier), ["aggRun:Settings", "agg:RevFolder"]));
                return
            end
            tc.verifyTrue(isfile(fullfile(rev, "K1", "K1_file_7_grid_points_status.mat")));
        end
        function shallow_curve_does_not_relax_the_limit(tc)
            % RT-25. Curve 3 dB at 0.5 MHz, 20 at 1, 22 at 4, on the center of
            % a flat 10 MHz carrier. k*T for 200 K in 1 MHz is -115.59 dBm,
            % so with I/N -6 the limit is -121.59 dBm/MHz: a density ratio
            % doesn't depend on the curve. An error is fine too
            try
                out = aggregate_fdr_threshold_rev2(1, [500 1000 4000], [3 20 22], 10, 0, 200, -6);
            catch e
                tc.verifyEqual(string(e.identifier), "agg:Fdr");
                return
            end
            tc.verifyEqual(out.threshold_dbm_mhz, -121.59, AbsTol=0.1);
        end
        function runner_path_has_part1_helpers(tc)
            % RT-26. Part 1 rev18 calls disp_progress when a site fails. After
            % the runner sets the path, the function has to be there
            % An earlier test's run may have set the path already, so this
            % takes the function's folders off it first, and puts the path back
            was = path;
            tc.addTeardown(@() path(was));
            for k = 1:20
                f = which("disp_progress");
                if isempty(f)
                    break
                end
                rmpath(fileparts(f));
            end
            tc.assertEmpty(which("disp_progress"));
            args = {"workbook", agg_test_case_rev1("write", tc.Tmp, agg_test_case_rev1("values", tc.Tmp)), "matlab_single_entry", tc.Mse}; %#ok<NASGU> evalc
            evalc("run_aggregate_rev1(args{:})");
            tc.verifyNotEmpty(which("disp_progress"));
        end
    end
end
