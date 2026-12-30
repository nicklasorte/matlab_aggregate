classdef test_pointing_option_rev1 < matlab.unittest.TestCase
    %TEST_POINTING_OPTION_REV1 The two ways to find the dish pointing, and the workbook option.
    %   Made-up sites. Needs matlab_single_entry (set MATLAB_SINGLE_ENTRY).

    properties
        Tmp
    end

    methods (TestClassSetup)
        function paths(tc)
            tc.applyFixture(matlab.unittest.fixtures.PathFixture(fileparts(mfilename("fullpath"))));
            p = agg_test_case_rev1("paths");
            tc.assumeNotEmpty(p, "matlab_single_entry not found");
            for folder = p
                tc.applyFixture(matlab.unittest.fixtures.PathFixture(folder));
            end
        end
    end
    methods (TestMethodSetup)
        function temp(tc)
            tc.Tmp = string(tc.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
        end
    end

    methods
        function toolbox(tc)
            tc.assumeNotEmpty(which("satelliteScenario"), "no Satellite Communications Toolbox");
        end

        function q = part0_pointing(tc, method)
            % rx_pointing of K1 toward WEST, through the whole workbook path
            folder = fullfile(tc.Tmp, "m_" + method);
            mkdir(folder);
            v = agg_test_case_rev1("values", folder);
            v.Run.rx_gain_model = "s580";
            v.Locations.satellites(1) = "WEST";
            if method ~= ""
                v.Run.pointing_method = method;
            end
            file = agg_test_case_rev1("write", folder, v);
            rev = fullfile(folder, "Rev5");
            built = init_aggregate_rev_folder_rev1(1, file, rev);
            part0_sim_points_rev15(1, rev, built.cell_sim_data, built.towers);
            q = load(fullfile(rev, "K1", "K1_rx_pointing.mat"), "rx_pointing").rx_pointing;
        end
    end

    methods (Test)
        function geometry_is_rev1(tc)
            [a1, e1] = rx_satellite_pointing_rev1(1, [38; 40], [-98; -100], [10; 0], -130);
            [a2, e2] = rx_satellite_pointing_rev2(1, [38; 40], [-98; -100], [10; 0], -130);
            tc.verifyEqual([a2, e2], [a1, e1]);
        end

        function toolbox_known_geometry(tc)
            tc.toolbox();
            % Due north of the satellite, the dish looks due south. Textbook
            % sphere: tan(el) = (cos(40) - 6378.137/42164.17)/sin(40), 43.7 degrees
            [az, el] = rx_satellite_pointing_rev2(1, 40, -100, 0, -100, "satellite_toolbox");
            tc.verifyEqual(az, 180, AbsTol=1e-3);
            tc.verifyEqual(el, atand((cosd(40) - 6378.137/42164.17)/sind(40)), AbsTol=0.2);
        end

        function methods_agree_for_many_dishes(tc)
            tc.toolbox();
            lat = [38; 25; 48; 61; -30]; lon = [-75; -110; -124; -149; -140]; h = [10; 5; 30; 100; 0];
            [a1, e1] = rx_satellite_pointing_rev2(1, lat, lon, h, -135, "geometry");
            [a2, e2] = rx_satellite_pointing_rev2(1, lat, lon, h, -135, "satellite_toolbox");
            tc.verifySize(a2, [5 1]);
            tc.verifyEqual(mod(a2 - a1 + 180, 360) - 180, zeros(5, 1), AbsTol=0.01);
            tc.verifyEqual(e2, e1, AbsTol=0.01);
        end

        function both_stop_below_the_horizon(tc)
            tc.verifyError(@() rx_satellite_pointing_rev2(1, 40, -100, 0, 100, "geometry"), "agg:Pointing");
            tc.toolbox();
            tc.verifyError(@() rx_satellite_pointing_rev2(1, 40, -100, 0, 100, "satellite_toolbox"), "agg:Pointing");
        end

        function workbook_option_reaches_part0(tc)
            blank = tc.part0_pointing("");                       % blank uses geometry
            geom = tc.part0_pointing("geometry");
            tc.verifyEqual(geom, blank);
            tc.verifyEqual(blank.pointing_method, "geometry");
            [az, el] = rx_satellite_pointing_rev1(1, 38.5, -98.5, 12, -130);
            tc.verifyEqual([blank.gs_azimuth, blank.gs_elevation], [az, el]);
            tc.toolbox();
            tool = tc.part0_pointing("satellite_toolbox");
            tc.verifyEqual(tool.pointing_method, "satellite_toolbox");
            [az, el] = rx_satellite_pointing_rev2(1, 38.5, -98.5, 12, -130, "satellite_toolbox");
            tc.verifyEqual([tool.gs_azimuth, tool.gs_elevation], [az, el]);
            tc.verifyEqual(tool.gain_dbi, geom.gain_dbi, AbsTol=0.05);
        end

        function unknown_method_is_a_workbook_error(tc)
            v = agg_test_case_rev1("values", tc.Tmp);
            v.Run.pointing_method = "guess";
            tc.verifyError(@() read_aggregate_workbook_rev1(1, agg_test_case_rev1("write", tc.Tmp, v)), "agg:Workbook");
        end
    end
end
