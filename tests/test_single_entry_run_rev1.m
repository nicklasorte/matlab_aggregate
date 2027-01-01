classdef test_single_entry_run_rev1 < matlab.unittest.TestCase
    %TEST_SINGLE_ENTRY_RUN_REV1 One workbook for single entry and the aggregate (run_mode).
    %   Made-up sites. The end-to-end test runs the real path loss, and is
    %   filtered without terrain (MATLAB_ITM_TERRAIN_DIR) or the census files.
    %   Run with: runtests('test_single_entry_run_rev1')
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
        function need_terrain(tc)
            terrain = string(getenv("MATLAB_ITM_TERRAIN_DIR"));
            tc.assumeTrue(terrain ~= "" && isfolder(terrain), "No terrain folder");
        end
        function v = values(tc, mode)
            v = agg_test_case_rev1("values", tc.Tmp);
            v.Run.run_mode = mode;
            v.Run.tx_height_m = 35;
            v.Run.grid_spacing = 5;
            v.Run.single_reliability = [50 10];
            v.Locations.tx_height_m = [NaN; 20; NaN];           % K2 has its own
            v.Locations.array_mitigation = ["0 10"; "0"; "0"];
        end
        function in = read(tc, v)
            in = read_aggregate_workbook_rev1(1, agg_test_case_rev1("write", tc.Tmp, v));
        end
        function msg = problem(tc, v)
            msg = "";
            try
                tc.read(v);
            catch e
                tc.verifyEqual(string(e.identifier), "agg:Workbook");
                msg = string(e.message);
            end
        end
        function [result, text] = go(tc, book, folder, varargin)
            args = [{"workbook", book, "rev_folder", fullfile(tc.Tmp, folder, "Rev3"), "matlab_single_entry", tc.Mse, "workers", 0}, varargin]; %#ok<NASGU> used in evalc
            [text, result] = evalc("run_aggregate_rev1(args{:})");
            text = string(text);
        end
    end

    methods (Static)
        function v = cells(c, name)
            v = c(2:end, string(c(1, :)) == name);
        end
        function c = without(c, names)
            c(:, ismember(string(c(1, :)), names)) = [];
        end
    end

    methods (Test)
        function blank_run_mode_is_the_aggregate(tc)
            % A workbook from before run_mode needs none of the new inputs
            in = tc.read(agg_test_case_rev1("values", tc.Tmp));
            tc.verifyEqual(in.Run.run_mode, "aggregate");
            tc.verifyTrue(isnan(in.Run.tx_height_m));
        end

        function missing_inputs_are_named(tc)
            v = tc.values("both");
            v.Run.grid_spacing = NaN;
            v.Run.single_reliability = NaN;
            v.Run.tx_height_m = NaN;                             % K1 has none of its own, K2 has
            msg = tc.problem(v);
            for word = ["(grid_spacing): blank", "(single_reliability): blank", "(tx_height_m): K1 needs a tower height"]
                tc.verifySubstring(msg, word);
            end
            tc.verifyFalse(contains(msg, "K2 needs") || contains(msg, "K9 needs"));       % K9 doesn't run
            v.Run.run_mode = "aggregate";
            tc.verifyEqual(tc.problem(v), "");
        end

        function height_must_give_an_area_type(tc)
            v = tc.values("single_entry");
            v.Run.tx_height_m = 30;                              % tf_clutter is 3
            tc.verifySubstring(tc.problem(v), "30 m. With tf_clutter 3");
            v.Run.tf_clutter = 1;
            tc.verifyEqual(tc.problem(v), "");
        end

        function messages_name_the_cell(tc)
            % A bad value on Run is a Run cell, once, and a bad site is its row (RT-307)
            v = tc.values("single_entry");
            v.Run.tx_height_m = 30;
            msg = tc.problem(v);
            tc.verifyMatches(msg, "Run!B\d+ \(tx_height_m\): 30 m");
            tc.verifySubstring(msg, "has 1 problem(s)");
            v = tc.values("single_entry");
            v.Locations.tx_height_m(2) = 21;
            tc.verifySubstring(tc.problem(v), "Locations row 3 (tx_height_m): 21 m");
            v = tc.values("single_entry");
            v.Run.single_reliability = "50 10 10";
            tc.verifyMatches(tc.problem(v), "Run!B\d+ \(single_reliability\): 10 is there twice");
            v = tc.values("single_entry");
            v.Run.sim_radius_km = 4;
            tc.verifySubstring(tc.problem(v), "8 km or more");
            % Several antennas with the dish pattern
            v = tc.values("single_entry");
            v.Run.rx_gain_model = "s580";
            v.Points = table(["K1"; "K1"], [38.5; 38.51], [-98.5; -98.5], [12; 12], VariableNames=["data_label1", "latitude", "longitude", "rx_height_m"]);
            tc.verifySubstring(tc.problem(v), "K1 has several antennas");
        end

        function single_entry_needs_no_tower_file(tc)
            v = tc.values("single_entry");
            v.Run.base_station_file = "";
            tc.verifyEqual(tc.problem(v), "");
            v.Run.run_mode = "both";
            tc.verifySubstring(tc.problem(v), "tx_source base_stations needs it");
            v.Run.run_mode = "single_entry";
            v.Run.bs_eirp_dbm_mhz = NaN;
            tc.verifySubstring(tc.problem(v), "run_mode single_entry needs it");
        end

        function rows_by_hand(tc)
            % K1: -138.7 + 10*log10(1) + 10*log10(200) + (-6) + 0 - (-3) + fdr
            % = -138.7 + 23.0103 - 6 + 3 = -118.6897 dBm/MHz, plus the FDR
            % beyond the bandwidth ratio. The aggregate's limit leaves the
            % gain out: k*T for 200 K is -115.5892 dBm/MHz, -6 is -121.5892,
            % and 3 dB more is -118.5892. So the two differ by 0.1005 dB
            in = tc.read(tc.values("both"));
            [c, run] = single_entry_cell_sim_data_rev1(1, in);
            [a, ~, f] = aggregate_cell_sim_data_rev3(1, in);
            get = @(name) tc.cells(c, name);
            fdr = tc.cells(a, "fdr_dB");
            limit = cell2mat(get("dpa_threshold"));
            tc.verifyEqual(limit, -118.6897 + cell2mat(fdr), AbsTol=1e-4);
            tc.verifyEqual(f.limit_dbm + 3 - limit, [0.1005; 0.1005], AbsTol=1e-3);
            tc.verifyEqual(cell2mat(get("required_pathloss")), ceil(60 - limit));
            tc.verifyEqual(cell2mat(get("tx_height_m")), [35; 20]);
            tc.verifyEqual(get("mitigation_dB"), {[0 10]; 0});
            tc.verifyEqual(get("reliability"), {[10 50]; [10 50]});
            tc.verifyEqual(string(get("tx_source")), ["grid"; "grid"]);
            tc.verifyEqual(cell2mat([get("sizing_mode"), get("steps_per_distance")]), [2 30; 2 30]);
            tc.verifyEqual(string(get("Antenna_Pattern_Str")), ["flat_gain"; "flat_gain"]);
            tc.verifyEqual(run.mitigation_dB, [0 10]);
            % The same inputs in both rows
            for name = ["data_label1", "base_protection_pts", "rx_ant_gain_mb", "Noise_TempK", "in_ratio", "fdr_dB", "X_POL_dB", "rx_if_bw_mhz", ...
                    "FreqMHz", "bs_eirp_reductions", "tf_clutter", "sim_radius_km", "confidence", "Tpol", "gs_azimuth"]
                tc.verifyEqual(get(name), tc.cells(a, name), name);
            end
        end

        function single_entry_can_have_its_own_clutter(tc)
            % tf_clutter 3 for the aggregate and 0 for single entry. Blank, or the same value, changes no row
            v = tc.values("both");
            a = aggregate_cell_sim_data_rev3(1, tc.read(v));
            s = single_entry_cell_sim_data_rev1(1, tc.read(v));
            tc.verifyEqual(tc.cells(s, "tf_clutter"), {3; 3});
            v.Run.single_tf_clutter = 3;
            tc.verifyEqual(aggregate_cell_sim_data_rev3(1, tc.read(v)), a);
            tc.verifyEqual(single_entry_cell_sim_data_rev1(1, tc.read(v)), s);
            v.Run.single_tf_clutter = 0;
            [a0, run_a] = aggregate_cell_sim_data_rev3(1, tc.read(v));
            [s0, run_s] = single_entry_cell_sim_data_rev1(1, tc.read(v));
            tc.verifyEqual(a0(:, 1:end - 1), a);                 % one more column, and nothing else
            tc.verifyEqual(a0(:, end), {'single_tf_clutter'; 0; 0});
            tc.verifyEqual(tc.cells(s0, "tf_clutter"), {0; 0});
            tc.verifyFalse(any(string(s0(1, :)) == "single_tf_clutter"));
            tc.verifyEqual([run_a.tf_clutter, run_s.tf_clutter], [3 0]);
            tc.verifyEqual(string(tc.cells(s0, "dpa_threshold")), string(tc.cells(s, "dpa_threshold")));   % clutter isn't in the limit
            v.Run.tx_height_m = 30;                              % with no clutter, the height doesn't have to give an area type
            tc.verifyEqual(tc.problem(v), "");
            v.Run.single_tf_clutter = 2;
            tc.verifySubstring(tc.problem(v), "must be 0 or 1 or 3");
        end

        function run_mode_leaves_the_aggregate_alone(tc)
            v = tc.values("aggregate");                          % one tower file: its hash is in the rows
            a = aggregate_cell_sim_data_rev3(1, tc.read(v));
            v.Run.run_mode = "both";
            v.Run.grid_spacing = 2;
            v.Run.single_reliability = 5;
            tc.verifyEqual(aggregate_cell_sim_data_rev3(1, tc.read(v)), a);
        end

        function aggregate_inputs_leave_single_entry_alone(tc)
            v = tc.values("both");
            c = single_entry_cell_sim_data_rev1(1, tc.read(v));
            v.Run.mc_size = 500;
            v.Run.base_seed = 99;
            v.Run.move_list_margin = 0;
            v.Run.tf_opt = 0;
            v.Run.mc_percentile = 90;
            v.Run.reliability = [5 50 95];
            tc.verifyEqual(single_entry_cell_sim_data_rev1(1, tc.read(v)), c);
            v.Run.in_ratio = -10;                                % both use this one
            tc.verifyNotEqual(single_entry_cell_sim_data_rev1(1, tc.read(v)), c);
        end

        function one_handset_by_hand(tc)
            % One 26 dBm handset at 2 m in a 10 MHz carrier. K1: -138.7 +
            % 10*log10(10) + 10*log10(200) - 6 + 3 = -108.6897 dBm in the
            % carrier, plus the FDR beyond the bandwidth ratio. No mitigation,
            % clutter for every handset, and none of the tower's inputs
            v = tc.values("single_entry");
            v.Run.tx_source = "ue_grid";
            v.Run.ue_eirp_dbm = 26;
            v.Run.ue_height_m = 2;
            v.Run.bs_eirp_dbm_mhz = NaN;
            v.Run.base_station_file = "";
            v.Run.tx_height_m = NaN;
            v.Run.grid_spacing = NaN;
            v.Run.single_reliability = NaN;
            in = tc.read(v);
            [c, run] = single_entry_cell_sim_data_rev1(1, in);
            get = @(name) cell2mat(tc.cells(c, name));
            limit = get("dpa_threshold");
            tc.verifyEqual(limit, -108.6897 + get("fdr_dB"), AbsTol=1e-4);
            tc.verifyLessThan(abs(get("fdr_dB")), 0.5);
            tc.verifyEqual(get("required_pathloss"), ceil(26 - limit));
            tc.verifyEqual([get("tx_height_m"), get("grid_spacing"), get("sim_radius_km"), get("reliability"), get("mitigation_dB"), get("tf_clutter"), get("rx_if_bw_mhz")], ...
                repmat([2 0.1 8 50 0 1 10], 2, 1));
            tc.verifyEqual([run.bs_eirp_reductions, run.tf_clutter, run.reliability], [26 1 50]);
            tc.verifyEqual(string(tc.cells(c, "tx_source")), ["grid"; "grid"]);
            v.Run.ue_eirp_dbm = NaN;
            tc.verifySubstring(tc.problem(v), "ue_grid needs it");
        end

        function one_handset_whole_run(tc)
            % Counted here from the files: 50% path loss plus 50% P.2108 clutter
            tc.need_terrain();
            tc.assumeNotEmpty(which("Cascade_new_full_census_2023_UA.mat"), "No census files");
            v = tc.values("single_entry");
            v.Run.tx_source = "ue_grid";
            v.Run.ue_eirp_dbm = 40;                              % more than a phone, so that there is a zone
            v.Run.ue_height_m = 2;
            v.Locations.run = [1; 0; 0];
            r = tc.go(agg_test_case_rev1("write", tc.Tmp, v), "ue", "check_only", false, "stop_after", "part2");
            z = r.single_entry.zones;
            f = @(name) load(fullfile(r.single_entry.rev_folder, "K1", name + "_1_3_K1.mat"));
            pl = f("ITM_pathloss").pathloss;
            cl = f("P2108_clutter_loss").clutter_loss;
            bs = load(fullfile(r.single_entry.rev_folder, "K1", "K1_sim_array_list_bs.mat")).sim_array_list_bs;
            km = distance(38.5, -98.5, bs(:, 1), bs(:, 2), wgs84Ellipsoid("km"));
            % 0 dB under 0.25 km, then the P.2108 curve, flat past 2 km. By hand
            % at 2 GHz and 50%: L_s = 32.98 + 23.9*log10(d) + 3*log10(2) = 33.88 at
            % 1 km and 41.08 at 2 km, and L_l = -2*log10(10^(-5*log10(2) - 12.5) +
            % 10^-16.5) = 28.01, so -5*log10(10^-5.602 + 10^(-0.2*L_s)) is 27.87 at
            % 1 km and 28.00 at 2 km
            tc.verifyEqual(min(km), 0.1, AbsTol=1e-6);
            tc.verifyEqual(unique(cl(km < 0.2499)), 0);
            on = km >= 0.2501;
            tc.verifyEqual(cl(on), p2108_terrestrial_rev1(2, km(on), 50), AbsTol=1e-6);
            tc.verifyEqual([mean(cl(abs(km - 1) < 0.01)), mean(cl(abs(km - 2) < 0.01)), max(cl)], [27.87 28.00 28.00], AbsTol=0.02);
            tc.verifyLessThan(abs(z.farthest_km - max(km(r.single_entry.summary.required_pathloss_db >= pl + cl))), 0.12);
            tc.verifyEqual(unique(bs(:, 3)), 2);
            tc.verifyEqual(z.n_points, nnz(r.single_entry.summary.required_pathloss_db >= pl + cl));
            tc.verifyGreaterThan(z.n_points, 0);
        end

        function aggregate_mistake_stops_before_single_entry(tc)
            % K2's own mc_percentile is an error for the aggregate only
            v = tc.values("both");
            v.Locations.mc_percentile = [NaN; 90; NaN];
            book = agg_test_case_rev1("write", tc.Tmp, v);
            tc.verifyError(@() tc.go(book, "run", "check_only", false, "stop_after", "part0"), "agg:CellSimData");
            tc.verifyFalse(isfolder(fullfile(tc.Tmp, "run")));
        end

        function only_land_in_the_united_states(tc)
            % Four made-up points: one on land, the Atlantic (no data), Canada, and
            % one at 0 m, which the rule takes for the sea. One is left
            bs = [38.5 -98.5 35 60 1; 36 -70 35 60 2; 45.5 -78 35 60 3; 38.7 -98.5 35 60 4];
            fake = @(lat, lon) deal(500*double(lat ~= 38.7), struct(source_code=uint8(lat ~= 36)));
            info = struct(label="S", base_protection_pts=[38.5 -98.5 10], spacing_km=5);
            got = single_entry_land_points_rev1(1, bs, info, elevation_fn=fake);
            tc.verifyEqual(got, [38.5 -98.5 35 60 1]);
            tc.verifyError(@() single_entry_land_points_rev1(1, bs(2:4, :), info, elevation_fn=fake), "agg:SingleEntry");
        end

        function grid_far_from_the_site_stops(tc)
            % The nearest point is 0.1 degree of latitude, 11.1 km, away. With
            % 5 km spacing it can be 10 km at most (RT-301)
            bs = [38.6 -98.5 35 60 1];
            info = struct(label="S", base_protection_pts=[38.5 -98.5 10], spacing_km=5);
            tc.verifyError(@() single_entry_land_points_rev1(1, bs, info), "agg:SingleEntry");
        end

        function code_record_has_the_grids_code(tc)
            [~, a] = aggregate_build_code_sha256_rev1();
            [~, s] = aggregate_build_code_sha256_rev1("single_entry");
            tc.verifyEqual(setdiff(s, a), "single_entry_cell_sim_data_rev1");
            tc.verifyNotEqual(aggregate_build_code_sha256_rev1("single_entry"), part0_code_sha256_rev1(fileparts(which("run_single_entry_rev1")), ...
                [s; "part0_set_aside_rev1"; "rx_satellite_pointing_rev1"; "rx_satellite_pointing_rev2"; tower_list()]));
        end

        function old_zone_table_goes_first(tc)
            tc.need_terrain();
            % A table of an earlier run can't stay beside new Part 0 results
            book = agg_test_case_rev1("write", tc.Tmp, tc.values("single_entry"));
            r = tc.go(book, "run", "check_only", false, "stop_after", "init");
            file = fullfile(r.single_entry.rev_folder, "single_entry_zones.csv");
            writelines("old", file);
            tc.go(book, "run", "check_only", false, "stop_after", "part0");
            tc.verifyFalse(isfile(file));
        end

        function check_only_writes_nothing(tc)
            book = agg_test_case_rev1("write", tc.Tmp, tc.values("both"));
            [r, text] = tc.go(book, "run");
            tc.verifyEqual(r.single_entry.stopped_after, "read");
            tc.verifyEqual(r.single_entry.summary.data_label1, ["K1"; "K2"]);
            tc.verifyEqual(r.summary.towers_in_range, [4; 1]);
            tc.verifySubstring(text, "Single entry: one possible tower");
            tc.verifyFalse(isfolder(fullfile(tc.Tmp, "run")));
        end

        function each_run_has_its_folder(tc)
            tc.need_terrain();
            % Part 0 of both. The grid has K1's 35 m and K2's
            % 20 m. A second call reuses both folders
            book = agg_test_case_rev1("write", tc.Tmp, tc.values("both"));
            r = tc.go(book, "run", "check_only", false, "stop_after", "part0");
            se = fullfile(tc.Tmp, "run", "single_entry", "Rev3");
            tc.verifyEqual(r.single_entry.rev_folder, se);
            for k = 1:2
                label = "K" + k;
                bs = load(fullfile(se, label, label + "_sim_array_list_bs.mat")).sim_array_list_bs;
                h = [35 20];
                tc.verifyEqual(unique(bs(:, 3)), h(k));
                tc.verifyEqual(size(bs, 1), r.single_entry.summary.grid_points(k));
            end
            bs = load(fullfile(tc.Tmp, "run", "Rev3", "K1", "K1_sim_array_list_bs.mat")).sim_array_list_bs;
            tc.verifyEqual(size(bs, 1), 4);                      % the towers
            [~, text] = tc.go(book, "run", "check_only", false, "stop_after", "part0");
            tc.verifyEqual(count(text, "Reusing"), 2);
            tc.verifySubstring(text, "(skipped)");
        end

        function whole_run_by_an_independent_count(tc)
            % The number of grid points over the limit, counted here from Part
            % 0's and Part 1's files: EIRP - reduction + gain - path loss -
            % clutter >= limit, with the limit rounded to a whole dB of path loss
            tc.need_terrain();
            tc.assumeNotEmpty(which("Cascade_new_full_census_2023_UA.mat"), "No census files");
            v = tc.values("single_entry");
            v.Run.sim_radius_km = 32;
            v.Run.bs_eirp_dbm_mhz = 20;
            book = agg_test_case_rev1("write", tc.Tmp, v);
            r = tc.go(book, "one", "check_only", false, "stop_after", "part2");
            z = r.single_entry.zones;
            tc.verifyEqual(height(z), 2*2 + 1*2);                % K1: 2 reductions, K2: 1; 2 percentages
            for j = 1:height(z)
                label = z.data_label1(j);
                file = @(name) fullfile(r.single_entry.rev_folder, label, name);
                pl = load(file("ITM_pathloss_1_3_" + label + ".mat")).pathloss;
                cl = load(file("P2108_clutter_loss_1_3_" + label + ".mat")).clutter_loss;
                q = [10 50] == z.reliability(j);
                need = r.single_entry.summary.required_pathloss_db(r.single_entry.summary.data_label1 == label);
                tc.verifyEqual(z.n_points(j), nnz(need - z.mitigation_dB(j) >= pl(:, q) + cl(:, q)), label + " " + j);
                if label == "K1"
                    tc.verifyEqual(unique(cl(:)), 0);            % 35 m is rural: no clutter
                else
                    tc.verifyGreaterThan(min(cl(:)), 0);         % 20 m is urban
                end
            end
            k = z.data_label1 == "K1" & z.mitigation_dB == 0;
            tc.verifyGreaterThan(max(z.n_points(k)), 0);
            % The farthest edge, against the farthest grid point over the limit:
            % a zone rounds distance up to a whole km, on the sphere, so it's 0
            % to 1.25 km longer
            pl = load(fullfile(r.single_entry.rev_folder, "K1", "ITM_pathloss_1_3_K1.mat")).pathloss;
            bs = load(fullfile(r.single_entry.rev_folder, "K1", "K1_sim_array_list_bs.mat")).sim_array_list_bs;
            km = distance(38.5, -98.5, bs(:, 1), bs(:, 2), wgs84Ellipsoid("km"));
            over = r.single_entry.summary.required_pathloss_db(1) - 10 >= pl(:, 1);
            gap = z.farthest_km(z.data_label1 == "K1" & z.mitigation_dB == 10 & z.reliability == 10) - max(km(over));
            tc.verifyGreaterThan(gap, -0.2);
            tc.verifyLessThan(gap, 1.25);
            tc.verifyEqual(unique(z.nearest_km(k)), min(km), AbsTol=1e-9);
            tc.verifyGreaterThanOrEqual(z.farthest_km(k & z.reliability == 10), z.farthest_km(k & z.reliability == 50));
            tc.verifyTrue(isfile(fullfile(r.single_entry.rev_folder, "single_entry_zones.csv")));
            % "both" gives the same zones as the run by itself
            v.Run.run_mode = "both";
            v.Run.bs_eirp_dbm_mhz = 20;
            b = tc.go(agg_test_case_rev1("write", tc.Tmp, v), "two", "check_only", false, "stop_after", "part2");
            tc.verifyEqual(b.single_entry.zones, z);
            tc.verifyEqual(b.stopped_after, "part2");
            % A changed limit: the folder refuses it, then updates. Old zones go
            % before the new ones are there. 10 dB more protection, larger zones
            v.Run.run_mode = "single_entry";
            v.Run.in_ratio = -16;
            book = agg_test_case_rev1("write", tc.Tmp, v);
            tc.verifyError(@() tc.go(book, "one", "check_only", false, "stop_after", "part2"), "agg:RevFolder");
            tc.go(book, "one", "check_only", false, "stop_after", "part0", "tf_recalculate", "part0");
            tc.verifyFalse(isfile(fullfile(r.single_entry.rev_folder, "single_entry_zones.csv")));
            tc.verifyFalse(isfile(fullfile(r.single_entry.rev_folder, "K1", "K1_ITM_3_zones.mat")));
            n = tc.go(book, "one", "check_only", false, "stop_after", "part2").single_entry.zones;
            tc.verifyGreaterThan(n.n_points(1), z.n_points(1));
            % 60 dB of reduction: 10 dB less than free space at 1 km allows
            % (required 149 - 60 = 89 dB, and 98.5 dB at 1 km), so no point
            v.Locations.array_mitigation(1) = "0 60";
            n = tc.go(agg_test_case_rev1("write", tc.Tmp, v), "one", "check_only", false, "stop_after", "part2", "tf_recalculate", "part0").single_entry.zones;
            n = n(n.mitigation_dB == 60, :);
            tc.verifyEqual(n.boundary, ["under_nearest"; "under_nearest"]);
            tc.verifyEqual(n.farthest_km, [0; 0]);
            % tf_recalculate part2 runs Part 2 again
            f = fullfile(r.single_entry.rev_folder, "K1", "K1_ITM_3_zones.mat");
            t0 = dir(f).datenum;
            pause(1.1);
            tc.go(agg_test_case_rev1("write", tc.Tmp, v), "one", "check_only", false, "stop_after", "part2", "tf_recalculate", "part2");
            tc.verifyGreaterThan(dir(f).datenum, t0);
        end

        function search_radius_leaves_a_smaller_zone_alone(tc)
            % RT-309. The zone ends well inside both radii. The spacing is 1 km
            % in both, so inside 32 km the points and the losses are the same,
            % and so are the zones and the people
            tc.need_terrain();
            tc.assumeNotEmpty(which("Cascade_new_full_census_2023_UA.mat"), "No census files");
            v = tc.values("single_entry");
            v.Locations.run = [1; 0; 0];
            v.Locations.array_mitigation = ["0"; "0"; "0"];
            v.Run.bs_eirp_dbm_mhz = 0;
            v.Run.grid_spacing = 1;
            v.Run.sim_radius_km = 32;
            a = tc.go(agg_test_case_rev1("write", tc.Tmp, v), "a", "check_only", false, "stop_after", "part2").single_entry.zones;
            v.Run.sim_radius_km = 64;
            b = tc.go(agg_test_case_rev1("write", tc.Tmp, v), "b", "check_only", false, "stop_after", "part2").single_entry.zones;
            tc.assertLessThan(max(b.farthest_km), 28);
            tc.assertGreaterThan(min(b.farthest_km), 3);
            tc.verifyEqual(a(:, ["n_points", "farthest_km", "population"]), b(:, ["n_points", "farthest_km", "population"]));
        end
    end
end

function names = tower_list()
[~, names] = part0_code_sha256_rev1("base_stations");
end
