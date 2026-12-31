classdef test_ue_run_rev1 < matlab.unittest.TestCase
    %TEST_UE_RUN_REV1 The handset grid through Part 0, Part 2, and the runner (U3, U6, U8, U10, U11, and U13).
    %   Site K1 in Kansas (agg_test_case_rev1), radius 8 km. The circle has
    %   194 handsets: 197 whole-number points with x^2 + y^2 <= 64, less the
    %   ones 8 km east, west, and north, which are 1 to 5 mm outside on the
    %   ground. The one 8 km south is 4 mm inside (see test_ue_grid_rev1).
    %   Terrain is an injected function. The last two tests use the real
    %   terrain and Part 1, and are filtered without MATLAB_ITM_TERRAIN_DIR.
    %   Run with: runtests('test_ue_run_rev1')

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

    methods (Static)
        function [z, info] = terrain(lat, lon, edge)
            % 300 m, and 0 m (the sea) east of edge
            z = 300*double(lon <= edge);
            info = struct(source_code=ones(size(lat), "uint8"));
        end
        function [z, info] = no_tile(~, ~) %#ok<STOUT>
            error("itm:terrain:TileMissing", "no tile here");
        end
        function [text, result] = quiet_run(args) %#ok<INUSD> used in evalc
            [text, result] = evalc("run_aggregate_rev1(args{:})");
        end
        function v = site_file(rev, name)
            v = load(fullfile(rev, "K1", "K1_" + name + ".mat"));
        end
        function fake_part1(rev, csd, loss_fn, clutter_db)
            % What Part 1 leaves for K1: loss_fn(distance in km) and one
            % clutter value, the same at every reliability, so nothing is random
            sim = regexp(rev, "\d+$", "match", "once");
            at = @(x) fullfile(rev, "K1", x + ".mat");
            bs = load(at("K1_sim_array_list_bs")).sim_array_list_bs;
            g = load(at("K1_tx_geometry")).tx_geometry;
            row = csd(2, :);
            get = @(name) row{string(csd(1, :)) == name};
            k = numel(get("reliability"));
            x.pathloss = repmat(loss_fn(g.dist_km(:, 1)), 1, k);
            x.part1_digest = 'made up';
            y.clutter_loss = repmat(clutter_db, height(bs), k);
            y.part1_digest = 'made up';
            save(at("ITM_pathloss_1_" + sim + "_K1"), "-struct", "x");
            save(at("P2108_clutter_loss_1_" + sim + "_K1"), "-struct", "y");
            cache = fullfile(rev, "K1", "pathloss_0123456789ab_rx_1");
            mkdir(cache);
            pts = get("base_protection_pts");
            q = struct(key=bs(:, 1:3), loss_db=x.pathloss, rx=pts(1, :));
            save(fullfile(cache, "chunk_0123456789ab.mat"), "-struct", "q");
            for f = ["FreqMHz", "reliability", "confidence", "Tpol", "tf_clutter"]
                used.(f) = reshape(get(f), 1, []);
            end
            z.part1_inputs = struct(digest='made up', engine='made up', settings=used);
            save(at("K1_ITM_" + sim + "_part1_inputs"), "-struct", "z");
            w.comp_list = 1;
            save(at("K1_ITM_" + sim + "_dll_status"), "-struct", "w");
        end
    end

    methods
        function v = values(tc)
            % K1 alone, handsets, no tower file
            v = agg_test_case_rev1("values", tc.Tmp);
            delete(fullfile(tc.Tmp, "towers.xlsx"));
            v.Run = rmfield(v.Run, ["base_station_file", "bs_eirp_dbm_mhz"]);
            v.Run.tx_source = "ue_grid";
            v.Run.ue_eirp_dbm = 26; v.Run.ue_height_m = 2; v.Run.ue_grid_km = 1; v.Run.ue_sim_radius_km = 8;
            v.Run.mc_draw_sets = 1; v.Run.ue_mc_size = 100;
            v.Locations.run = [1; 0; 0];
        end

        function [rev, built] = build(tc, name, v)
            rev = fullfile(tc.Tmp, name);
            built = init_aggregate_rev_folder_rev1(1, agg_test_case_rev1("write", tc.Tmp, v), rev);
        end

        function r = part0(tc, rev, built, edge)
            r = part0_sim_points_rev15(1, rev, built.cell_sim_data, built.towers, elevation_fn=@(a, b) test_ue_run_rev1.terrain(a, b, edge));
            tc.verifyEqual(height(r), 1);
        end

        function msg = failure(tc, fn, id)
            msg = "";
            try
                fn();
                tc.verifyFail("no error; expected " + id);
            catch e
                tc.verifyEqual(string(e.identifier), id);
                msg = string(e.message);
            end
        end
    end

    methods (Test)
        function rows_of_the_transmitter_list(tc)
            % U3. Height 2 m, 26 dBm, IDs 1 to 194, pattern 1, azimuth 0,
            % area code 1, and 0 dB of transmit gain
            [rev, built] = tc.build("Rev7", tc.values());
            r = tc.part0(rev, built, 180);
            tc.verifyEqual({r.status, r.n_tx}, {"computed", 194});
            bs = tc.site_file(rev, "sim_array_list_bs").sim_array_list_bs;
            tc.verifyEqual(bs(:, 3:9), [repmat([2 26], 194, 1), (1:194).', repmat([1 0 0 1], 194, 1)]);
            g = tc.site_file(rev, "tx_geometry").tx_geometry;
            tc.verifyEqual(g.tx_gain_db, zeros(194, 1));
            tc.verifyLessThanOrEqual(max(g.dist_km), 8);
            s = tc.site_file(rev, "sim_inputs");
            tc.verifyEqual([s.ue_grid.n_full, s.ue_grid.n_sea, s.ue_grid.n_outside_us], [194 0 0]);
            tc.verifyEqual(strlength(s.ue_grid.sha256), 64);
            tc.verifyEqual(height(check_rev_folder_ready_rev1(1, rev)), 0);
        end

        function pattern_that_is_not_flat_stops(tc)
            % U3. 3 dB less in one row of the Rev folder's transmit pattern
            [rev, built] = tc.build("Rev7", tc.values());
            f = fullfile(rev, "norm_aas_zero_elevation_data.mat");
            norm_aas_zero_elevation_data = load(f).norm_aas_zero_elevation_data;
            norm_aas_zero_elevation_data(91, 2) = -3;
            save(f, "norm_aas_zero_elevation_data");
            msg = tc.failure(@() tc.part0(rev, built, 180), "agg:Part0Failed");
            tc.verifySubstring(msg, "0 dB");
            tc.verifyFalse(isfile(fullfile(rev, "K1", "K1_file_7_grid_points_status.mat")));
        end

        function one_handset_by_hand(tc)
            % U6. Path loss 140 dB and clutter 30 dB for every handset, and the
            % flat receive gain is -3 dBi:
            %   26 - 140 - 30 - 3 = -147 dBm at the terminal
            % Limit in the 10 MHz carrier: -121.59 + 10 = -111.59 dBm at I/N
            % -6 dB, so one handset is at -147 + 111.59 - 6 = -41.41 dB I/N.
            % At 0 km the handset at the antenna is off and 193 are on:
            % -147 + 10*log10(193) = -147 + 22.86 = -124.14 dBm, under the
            % limit, so no zone is needed
            [rev, built] = tc.build("Rev7", tc.values());
            tc.part0(rev, built, 180);
            c = built.cell_sim_data;
            tc.fake_part1(rev, c, @(d) repmat(140, size(d)), 30);
            [S, R] = mc_site_tables_rev1(1, rev, c, "K1");
            tc.verifyEqual([R.tf_full_turnoff, R.sim_radius_km], [1 8]);
            P = 10*log10(mc_received_power_rev2(1, S, mc_draw_key_rev2(1, 7, 7, "K1", 1), 1, 1:5));
            tc.verifyEqual(P, repmat(-147, 194, 5), AbsTol=1e-9);
            tc.verifyEqual(P(1) - R.limit_dbm + R.in_ratio_db, -41.41, AbsTol=0.01);
            t = part2_aggregate_rev1(1, rev, 0, 0, c);
            tc.verifyEqual([t.zone_km, t.towers], [0 194]);
            r = tc.site_file(rev, "part2_result").part2_result;
            tc.verifyEqual(r.zone_level_dbm, -124.14, AbsTol=0.01);
        end

        function zone_from_the_workbook_through_part2(tc)
            % U11. A loss of 122 + 40*log10(km) dB, no clutter, and nothing
            % random. Under 1 km the loss stays 122 dB. The zone by adding up here: the shortest whole km where
            % the handsets past it are at or under the limit, -111.59 dBm
            v = tc.values();
            v.Run.move_list_margin = 0;
            [rev, built] = tc.build("Rev7", v);
            tc.part0(rev, built, 180);
            c = built.cell_sim_data;
            tc.fake_part1(rev, c, @(d) 122 + 40*log10(max(d, 1)), 0);
            d = tc.site_file(rev, "tx_geometry").tx_geometry.dist_km;
            mw = 10.^((26 - 3 - 122 - 40*log10(max(d, 1)))/10);
            level = arrayfun(@(km) 10*log10(sum(mw(d > km))), 0:7);
            zone = find(level <= -111.59, 1) - 1;                 % level falls with km
            tc.assertNotEmpty(zone);
            tc.assertGreaterThan(zone, 1);
            check_rev_folder_ready_rev1(1, rev, stage="part2");
            t = part2_aggregate_rev1(1, rev, 0, 0, c);
            tc.verifyEqual([t.zone_km, t.n_off], [zone, nnz(d <= zone)]);
        end

        function sea_handsets_are_out_and_the_draws_stay(tc)
            % U5 and U8. K1 is at 98.5 W, and the sea is east of it. The
            % column x = 0 has 16 points (y = -8 to 7), so (194 - 16)/2 = 89
            % go, and 105 stay, with their own IDs
            [rev, built] = tc.build("Rev7", tc.values());
            tc.part0(rev, built, 180);
            all_bs = tc.site_file(rev, "sim_array_list_bs").sim_array_list_bs;
            r = tc.part0(rev, built, -98.4999);            % the same row, another coast: the hash of the points changes
            tc.verifyEqual({r.status, r.n_tx}, {"computed", 105});
            bs = tc.site_file(rev, "sim_array_list_bs").sim_array_list_bs;
            tc.verifyEqual(bs, all_bs(all_bs(:, 2) <= -98.4999, :));
            tc.verifyEqual(tc.site_file(rev, "sim_inputs").ue_grid.n_sea, 89);
            r = tc.part0(rev, built, -98.4999);
            tc.verifyEqual(r.status, "skipped");
        end

        function changed_grid_recomputes(tc)
            % U8. 2 km in place of 1: whole x, y with x^2 + y^2 <= 16 are 49,
            % less the 3 on the circle that are outside it: 46
            v = tc.values();
            [rev, built] = tc.build("Rev7", v);
            tc.part0(rev, built, 180);
            v.Run.ue_grid_km = 2;
            built = init_aggregate_rev_folder_rev1(1, agg_test_case_rev1("write", tc.Tmp, v), rev, tf_update=true);
            r = tc.part0(rev, built, 180);
            tc.verifyEqual({r.status, r.n_tx}, {"computed", 46});
        end

        function missing_tile_stops_the_site(tc)
            % U10
            [rev, built] = tc.build("Rev7", tc.values());
            msg = tc.failure(@() part0_sim_points_rev15(1, rev, built.cell_sim_data, built.towers, elevation_fn=@tc.no_tile), "agg:Part0Failed");
            tc.verifySubstring(msg, "agg:UeGrid");
            tc.verifyFalse(isfile(fullfile(rev, "K1", "K1_file_7_grid_points_status.mat")));
        end

        function tower_site_files_have_no_handset_field(tc)
            % U7. _sim_inputs.mat of a tower run holds what it held before,
            % and no terrain is read
            v = agg_test_case_rev1("values", tc.Tmp);
            [rev, built] = tc.build("Rev7", v);
            part0_sim_points_rev15(1, rev, built.cell_sim_data, built.towers, elevation_fn=@(a, b) error("test:Called", "terrain"));
            tc.verifyEqual(string(fieldnames(tc.site_file(rev, "sim_inputs"))).', ...
                ["part0_row", "part0_header", "part0_inputs_sha256", "part0_rev", "site_label", "tower_file_sha256", "part0_code_sha256"]);
        end

        function towers_and_handsets_never_mix(tc)
            % U13. They are separate runs (2026-12-29). A Rev folder of
            % towers refuses a handset workbook. With tf_update, Part 0 makes
            % the site again and the tower result is gone, and Part 2 refuses
            % the towers' path loss, which is still there. Then back again
            towers = agg_test_case_rev1("values", tc.Tmp);
            towers.Locations.run = [1; 0; 0];
            towers.Run.mc_draw_sets = 1;
            keep = fullfile(tc.Tmp, "keep.xlsx");
            copyfile(fullfile(tc.Tmp, "towers.xlsx"), keep);
            [rev, built] = tc.build("Rev7", towers);
            part0_sim_points_rev15(1, rev, built.cell_sim_data, built.towers);
            tc.fake_part1(rev, built.cell_sim_data, @(d) repmat(140, size(d)), 0);
            part2_aggregate_rev1(1, rev, 0, 0, built.cell_sim_data);
            old = fullfile(rev, "K1", "K1_part2_result.mat");
            tc.assertTrue(isfile(old));
            book = agg_test_case_rev1("write", tc.Tmp, tc.values());
            tc.failure(@() init_aggregate_rev_folder_rev1(1, book, rev), "agg:RevFolder");
            built = init_aggregate_rev_folder_rev1(1, book, rev, tf_update=true);
            r = tc.part0(rev, built, 180);
            tc.verifyEqual({r.status, r.n_tx}, {"computed", 194});
            tc.verifyFalse(isfile(old));
            tc.verifyFalse(any(tc.site_file(rev, "sim_array_list_bs").sim_array_list_bs(:, 3) ~= 2));
            tc.failure(@() part2_aggregate_rev1(1, rev, 0, 0, built.cell_sim_data), "agg:Part2Failed");
            copyfile(keep, fullfile(tc.Tmp, "towers.xlsx"));
            book = agg_test_case_rev1("write", tc.Tmp, towers);
            tc.failure(@() init_aggregate_rev_folder_rev1(1, book, rev), "agg:RevFolder");
            built = init_aggregate_rev_folder_rev1(1, book, rev, tf_update=true);
            r = part0_sim_points_rev15(1, rev, built.cell_sim_data, built.towers);
            tc.verifyEqual({r.status, r.n_tx}, {"computed", 4});
            tc.verifyEqual(tc.site_file(rev, "sim_array_list_bs").sim_array_list_bs(:, 5).', [11 12 14 15]);
        end

        function two_servers_share_a_handset_site(tc)
            pool = agg_test_pool_rev1(tc);
            [rev, built] = tc.build("Rev7", tc.values());
            for k = 2:-1:1
                f(k) = parfeval(pool, @part0_sim_points_rev15, 1, 1, rev, built.cell_sim_data, built.towers, ...
                    "elevation_fn", @(a, b) test_ue_run_rev1.terrain(a, b, -98.4999));
            end
            out = fetchOutputs(f, UniformOutput=false);
            tc.verifyEqual(sort([out{1}.status, out{2}.status]), ["computed", "skipped"]);
            tc.verifyEqual([out{1}.n_tx, out{2}.n_tx], [105 105]);
            tc.verifyEqual(height(check_rev_folder_ready_rev1(1, rev)), 0);
            for leftover = ["*.part.mat", "*_part0_claim.txt", "*_part0_error.mat"]
                tc.verifyEmpty(dir(fullfile(rev, "**", leftover)), leftover);
            end
        end

        function runner_check_speaks_of_handsets(tc)
            % check_only, with no tower file and no terrain folder. The limit
            % is -111.59 dBm in the 10 MHz carrier
            tc.applyFixture(matlab.unittest.fixtures.EnvironmentVariableFixture("MATLAB_ITM_TERRAIN_DIR", ""));
            args = {"workbook", agg_test_case_rev1("write", tc.Tmp, tc.values()), "matlab_single_entry", tc.Mse};
            [text, result] = tc.quiet_run(args);
            tc.verifyEqual(result.summary.handsets_in_range, 194);
            tc.verifyEqual(result.summary.limit_dbm, -111.59, AbsTol=0.01);
            for s = ["handsets 1 km apart", "limit (dBm)", "in the 10 MHz carrier", "before Part 0 leaves out"]
                tc.verifySubstring(text, s);
            end
            tc.verifyEmpty(regexp(text, "tower|dBm/MHz", "match"));
        end

        function runner_needs_terrain_for_part0(tc)
            % The stop comes before anything is written
            tc.applyFixture(matlab.unittest.fixtures.EnvironmentVariableFixture("MATLAB_ITM_TERRAIN_DIR", ""));
            rev = fullfile(tc.Tmp, "Rev7");
            args = {"workbook", agg_test_case_rev1("write", tc.Tmp, tc.values()), "matlab_single_entry", tc.Mse, ...
                "rev_folder", rev, "check_only", false, "stop_after", "part0"};
            msg = tc.failure(@() tc.quiet_run(args), "aggRun:Settings");
            tc.verifySubstring(msg, "terrain_folder");
            tc.verifyFalse(isfolder(rev));
        end

        function runner_whole_path(tc)
            % U11, with the real terrain and Part 1. At 60 dBm the zone is
            % past 7.2 km, 90% of the radius: the summary says so and names 16 km.
            % At -50 dBm no zone is needed, and there is no warning
            terrain = string(getenv("MATLAB_ITM_TERRAIN_DIR"));
            tc.assumeTrue(terrain ~= "" && isfolder(terrain), "MATLAB_ITM_TERRAIN_DIR isn't a folder");
            v = tc.values();
            k = 6;
            for eirp = [60 -50]
                k = k + 1;
                v.Run.ue_eirp_dbm = eirp;
                args = {"workbook", agg_test_case_rev1("write", tc.Tmp, v), "matlab_single_entry", tc.Mse, ...
                    "rev_folder", fullfile(tc.Tmp, "Rev" + k), "check_only", false, "workers", 0};
                [text, result] = tc.quiet_run(args);
                tc.verifyEqual(result.stopped_after, "part2");
                tc.verifyEqual(result.summary.handsets_in_range, 194);      % Kansas: no sea
                if eirp == 60
                    tc.verifyGreaterThan(result.summary.zone_km, 7.2);
                    tc.verifySubstring(text, "ue_sim_radius_km = 16");
                else
                    tc.verifyEqual(result.summary.zone_km, 0);
                    tc.verifyEmpty(strfind(text, "ue_sim_radius_km = "));
                end
                tc.verifyEmpty(regexp(text, "tower|dBm/MHz", "match"));
            end
        end
    end
end
