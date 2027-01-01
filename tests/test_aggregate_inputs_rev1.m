classdef test_aggregate_inputs_rev1 < matlab.unittest.TestCase
    %TEST_AGGREGATE_INPUTS_REV1 Workbook template, reader, and tower file reader.
    %   Made-up sites in Kansas. Run with: runtests('test_aggregate_inputs_rev1')

    properties
        Tmp
    end

    properties (TestParameter)
        % One planted problem each: field, value, text the error must hold
        run_problem = struct( ...
            blank_study_value={{"mc_size", NaN, "(mc_size): blank"}}, ...
            fraction={{"mc_size", 100.5, "whole number"}}, ...
            out_of_range={{"mc_percentile", 101, "outside 1 to 100"}}, ...
            bad_clutter={{"tf_clutter", 2, "must be 0 or 1 or 3"}}, ...
            in_ratio_too_low={{"in_ratio", -101, "outside -100 to 50"}}, ...
            half_second_criterion={{"second_in_ratio", 0, "both or neither"}}, ...
            no_path_loss_for_it={{"agg_check_reliability", 20, "isn't on reliability"}}, ...
            missing_tower_file={{"base_station_file", "none.xlsx", "no file"}}, ...
            blank_eirp={{"bs_eirp_dbm_mhz", NaN, "needs it"}})
    end

    methods (TestClassSetup)
        function paths(tc)
            root = fileparts(fileparts(mfilename("fullpath")));
            tc.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, "src")));
        end
    end
    methods (TestMethodSetup)
        function temp(tc)
            tc.Tmp = string(tc.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
        end
    end

    methods
        function v = values(tc)
            tc.towers([38.6 -98.5 20 0 1; 38.7 -98.4 25 120 2; 38.8 -98.3 35 240 3]);
            v.Run = struct(tx_source="base_stations", base_station_file="towers.xlsx", bs_eirp_dbm_mhz=60, ...
                carrier_center_mhz=2000, carrier_bw_mhz=10, FreqMHz=2000, reliability=[50 10 90], tf_clutter=3, ...
                in_ratio=-6, mc_percentile=95, Noise_TempK=200, rx_gain_model="flat", rx_ant_gain_dbi=0, mc_size=100, base_seed=7, ...
                sim_radius_km=64, min_binaray_spacing=1, margin=0, move_list_margin=1);
            v.Locations = table(["K1"; "K2"; "K3"], [1; 1; 0], [38.5; 38.9; 39.3], [-98.5; -99.5; -99], [12; NaN; NaN], ...
                [2000; 2001; 2000], ["c1"; "c1"; "c1"], [NaN; 300; NaN], VariableNames=["data_label1", "run", ...
                "latitude", "longitude", "rx_height_m", "rx_tuned_mhz", "selectivity_curve", "Noise_TempK"]);
            v.Points = table(["K2"; "K2"], [38.9; 38.95], [-99.5; -99.45], [12; 15], ...
                VariableNames=["data_label1", "latitude", "longitude", "rx_height_m"]);
            v.Selectivity = table(["c1"; "c1"; "c1"], [1; 2; 10], [3; 20; 60], VariableNames=["curve_id", "offset_khz", "attenuation_db"]);
        end

        function file = towers(tc, m, head)
            if nargin < 3
                head = {'Latitude', 'Longitude', 'Height_M', 'AZI', 'ID'};
            end
            if isnumeric(m)
                m = num2cell(m);
            end
            file = fullfile(tc.Tmp, "towers.xlsx");
            writecell([head; m], file, WriteMode="replacefile");
        end

        function file = write(tc, v)
            file = make_aggregate_template_rev1(fullfile(tc.Tmp, "w.xlsx"), v);
        end

        function msg = problems(tc, file)
            msg = "";
            try
                read_aggregate_workbook_rev1(1, file);
            catch e
                tc.verifyEqual(string(e.identifier), "agg:Workbook");
                msg = string(e.message);
            end
        end
    end

    methods (Test)
        function very_low_in_ratio(tc)
            % Some receivers average for a long time, so their limit is far under the noise. The limit is k*T in 1 MHz plus I/N
            v = tc.values();
            v.Run.in_ratio = -80;
            v.Locations.in_ratio = [NaN; -60; NaN];
            in = read_aggregate_workbook_rev1(1, tc.write(v));
            tc.verifyEqual(in.Locations.in_ratio(1:2), [-80; -60]);
        end

        function draw_lists(tc)
            % reliability is for path loss. A blank draw list is the whole of it
            v = tc.values();
            in = read_aggregate_workbook_rev1(1, tc.write(v));
            tc.verifyEqual(in.Run.move_list_reliability, [10 50 90]);
            tc.verifyEqual(in.Run.agg_check_reliability, [10 50 90]);
            v.Run.move_list_reliability = 50;
            v.Run.agg_check_reliability = [90 10];
            delete(fullfile(tc.Tmp, "w.xlsx"));
            in = read_aggregate_workbook_rev1(1, tc.write(v));
            tc.verifyEqual(in.Run.move_list_reliability, 50);
            tc.verifyEqual(in.Run.agg_check_reliability, [10 90]);
            tc.verifyEqual(in.Run.reliability, [10 50 90]);
        end

        function round_trip(tc)
            in = read_aggregate_workbook_rev1(1, tc.write(tc.values()));
            tc.verifyEqual(in.Run.reliability, [10 50 90]);                % sorted
            tc.verifyEqual([in.Run.tf_clutter, in.Run.Tpol, in.Run.tf_opt, in.Run.tf_full_turnoff, in.Run.confidence], [3 1 1 0 50]);
            tc.verifyEqual(in.Run.mitigation_dB, 0);
            tc.verifyEqual(in.Run.mc_draw_sets, 5);                        % the default
            tc.verifyEqual(in.Locations.Noise_TempK, [200; 300; 200]);     % the override stays, blanks take Run
            tc.verifyEqual(in.Locations.workbook_row, [2; 3; 4]);
            tc.verifyEqual(in.Points.rx_height_m, [12; 15]);
            tc.verifyTrue(isfile(in.base_station_file));
        end

        function sites_come_first_then_run_values(tc)
            file = tc.write(tc.values());
            tc.verifyEqual(sheetnames(file).', ["Locations", "Run", "Points", "Satellites", "Selectivity", "README"]);
            c = readcell(file, Sheet="Run");
            cols = aggregate_input_columns_rev1();
            tc.verifyEqual(string(c(2:end, 1)), cols.name(cols.sheet == "Run"));      % every simulation input is there
        end

        function blank_template_lists_every_required_value(tc)
            msg = tc.problems(tc.write(struct()));
            c = aggregate_input_columns_rev1();
            for name = c.name(c.sheet == "Run" & c.required).'
                tc.verifySubstring(msg, "(" + name + "): blank");
            end
            tc.verifySubstring(msg, "Locations: no sites");
        end

        function run_value_problems(tc, run_problem)
            v = tc.values();
            v.Run.(run_problem{1}) = run_problem{2};
            tc.verifySubstring(tc.problems(tc.write(v)), run_problem{3});
        end

        function site_problems_are_all_listed(tc)
            v = tc.values();
            v.Locations.rx_height_m(1) = NaN;                 % K1 runs with no height
            v.Locations.selectivity_curve(2) = "c9";
            v.Locations.data_label1(3) = "k1";                % repeats K1 on a disk that ignores case
            v.Points.data_label1(2) = "K7";
            v.Points.rx_height_m(1) = NaN;
            v.Selectivity.attenuation_db(3) = 5;              % falls as offset rises
            msg = tc.problems(tc.write(v));
            for s = ["K1 runs, so it needs a height", "c9 isn't on Selectivity", "k1 is repeated", ...
                    "K7 isn't on Locations", "Points row 2 (rx_height_m)", "Selectivity (c1)", "6 problem(s)"]
                tc.verifySubstring(msg, s);
            end
        end

        function text_in_a_number_cell_is_named(tc)
            file = tc.write(tc.values());
            writecell({'?'}, file, Sheet="Locations", Range="L2");        % rx_height_m of K1
            tc.verifySubstring(tc.problems(file), "Locations!L2 (rx_height_m): ""?"" isn't a number");
        end

        function a_site_that_does_not_run_can_have_gaps(tc)
            % K3 has run = no, so a missing frequency or curve is allowed.
            % The same gaps on K1, which runs, are two problems
            v = tc.values();
            v.Locations.rx_tuned_mhz(3) = NaN;
            v.Locations.selectivity_curve(3) = "";
            v.Locations.service = ["S1"; "S2"; ""];
            v.Locations.site_list = ["permanent"; "temporary"; "temporary"];
            v.Locations.last_phase = [3; 2; 1];
            in = read_aggregate_workbook_rev1(1, tc.write(v));
            tc.verifyEqual(in.Locations.rx_tuned_mhz, [2000; 2001; NaN]);
            tc.verifyEqual(in.Locations.service, ["S1"; "S2"; ""]);
            tc.verifyEqual(in.Locations.last_phase, [3; 2; 1]);
            tc.verifyEqual(in.Locations.site_list, ["permanent"; "temporary"; "temporary"]);
            delete(fullfile(tc.Tmp, "w.xlsx"));
            v.Locations.rx_tuned_mhz(1) = NaN;
            v.Locations.selectivity_curve(1) = "";
            msg = tc.problems(tc.write(v));
            for s = ["Locations row 2 (rx_tuned_mhz)", "Locations row 2 (selectivity_curve)", "2 problem(s)"]
                tc.verifySubstring(msg, s);
            end
        end

        function handset_inputs_stay_in_a_tower_workbook(tc)
            % 2026-12-29: the handset inputs belong in the workbook.
            % With towers they are read, with no problem listed
            v = tc.values();
            v.Run.ue_eirp_dbm = 26; v.Run.ue_height_m = 2; v.Run.ue_grid_km = 1;
            in = read_aggregate_workbook_rev1(1, tc.write(v));
            tc.verifyEqual([in.Run.ue_eirp_dbm, in.Run.ue_height_m, in.Run.ue_grid_km], [26 2 1]);
        end

        function handset_sources(tc)
            v = tc.values();
            v.Run.tx_source = "ue_grid";
            v.Run = rmfield(v.Run, ["base_station_file", "bs_eirp_dbm_mhz"]);
            msg = tc.problems(tc.write(v));
            for s = ["(ue_eirp_dbm)", "(ue_height_m)", "(ue_grid_km)", "3 problem(s)"]
                tc.verifySubstring(msg, s);
            end
            delete(fullfile(tc.Tmp, "w.xlsx"));
            v.Run.ue_eirp_dbm = 20; v.Run.ue_height_m = 2; v.Run.ue_grid_km = 1;
            in = read_aggregate_workbook_rev1(1, tc.write(v));
            tc.verifyEqual(in.base_station_file, "");
        end

        function pattern_needs_a_dish_and_a_satellite(tc)
            v = tc.values();
            v.Run.rx_gain_model = "s580";
            msg = tc.problems(tc.write(v));
            for s = ["Locations row 2 (ant_diameter_m)", "Locations row 3 (satellites)", "4 problem(s)"]
                tc.verifySubstring(msg, s);                      % K3 doesn't run, so it isn't listed
            end
        end

        function satellites_have_to_be_listed(tc)
            v = tc.values();
            v.Run.rx_gain_model = "s580";
            v.Locations.ant_diameter_m = [9; 9; NaN];
            v.Locations.satellites = ["EAST WEST"; "EAST"; ""];
            v.Satellites = table("EAST", -80, VariableNames=["sat_id", "sat_lon_deg"]);
            tc.verifySubstring(tc.problems(tc.write(v)), "Locations row 2 (satellites): WEST isn't on Satellites");
            delete(fullfile(tc.Tmp, "w.xlsx"));
            v.Satellites(2, :) = {"WEST", -130};
            in = read_aggregate_workbook_rev1(1, tc.write(v));
            tc.verifyEqual(in.Satellites.sat_lon_deg, [-80; -130]);
        end

        function template_rejects_unknown_names(tc)
            tc.verifyError(@() tc.write(struct(Run=struct(mc_sise=1))), "agg:Template");
            tc.verifyFalse(isfile(fullfile(tc.Tmp, "w.xlsx")));           % nothing half written
            tc.write(tc.values());
            tc.verifyError(@() tc.write(tc.values()), "agg:Template");    % the file exists
        end

        function towers_get_area_codes(tc)
            t = read_base_stations_rev1(1, tc.towers([38 -98 35 0 5; 39 -99 20 10 6; 40 -97 25 20 7]));
            tc.verifyEqual(t.area_code, [3; 1; 2]);
            tc.verifyEqual(t.id, [5; 6; 7]);
            % Columns are found by name, in any order
            t2 = read_base_stations_rev1(1, tc.towers([5 35 -98 38 0], {'ID', 'Height_M', 'Longitude', 'Latitude', 'AZI'}));
            tc.verifyEqual(t2{1, 1:5}, [38 -98 35 0 5]);
        end

        function bad_towers_stop(tc)
            good = [38 -98 35 0 5; 39 -99 20 10 6];
            f = @(m) @() read_base_stations_rev1(1, tc.towers(m));
            for e = {[1 3 30], [1 1 95], [2 4 400], [2 5 5]}    % height, latitude, azimuth, repeated ID
                m = good; m(e{1}(1), e{1}(2)) = e{1}(3);
                tc.verifyError(f(m), "agg:BaseStations");
            end
            m = num2cell(good); m{2, 1} = 'north';
            tc.verifyError(f(m), "agg:BaseStations");
            tc.verifyError(@() read_base_stations_rev1(1, tc.towers(good, {'Lat', 'Longitude', 'Height_M', 'AZI', 'ID'})), "agg:BaseStations");
        end
    end
end
