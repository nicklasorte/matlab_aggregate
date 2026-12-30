classdef test_redteam_ue_grid_rev1 < matlab.unittest.TestCase
    %TEST_REDTEAM_UE_GRID_REV1 Findings RT-240 to RT-245. Made-up values.
    %   Site K1 in Kansas, radius 8 km, 194 handsets (test_ue_run_rev1).
    %   Run with: runtests('test_redteam_ue_grid_rev1')

    methods (TestClassSetup)
        function paths(tc)
            p = agg_test_case_rev1("paths");
            tc.assumeNotEmpty(p, "matlab_single_entry not found");
            for f = p
                tc.applyFixture(matlab.unittest.fixtures.PathFixture(f));
            end
        end
    end

    methods (Test)
        function a_zone_cut_off_by_the_radius_is_in_the_saved_result(tc)
            % RT-240. 117 dB of loss and no clutter for every handset. One
            % handset: 26 - 117 - 3 = -94 dBm, 17.6 dB over the -111.59 dBm
            % limit. So every distance under 8 km fails, and 8 km passes only
            % because no handset is left there
            [t, x] = tc.part2(117);
            tc.assertEqual(t.zone_km, 8);
            tc.assertEqual(x.zone_level_dbm, -Inf);
            tc.verifySubstring(strjoin(x.notes), "Run again with ue_sim_radius_km = 16");
            tc.verifySubstring(t.note, "Run again with ue_sim_radius_km = 16");
        end

        function a_zone_inside_the_radius_has_no_note(tc)
            % 300 dB of loss: far under the limit, so no zone is needed
            [t, x] = tc.part2(300);
            tc.verifyEqual(t.zone_km, 0);
            tc.verifyEmpty(x.notes);
        end

        function a_grid_too_coarse_for_the_radius_stops(tc)
            % RT-242. 50 km apart in a 1 km circle leaves only the handset at
            % the antenna, which is off at every distance, so the answer would
            % be "no zone needed". Half the radius is the most
            land = @(a, b) deal(300*ones(size(a)), struct(source_code=ones(size(a))));
            tc.verifyError(@() part0_ue_grid_rev1(1, [38.5 -98.5 12], 50, 1, 2, elevation_fn=land), "agg:UeGrid");
            tc.verifyError(@() part0_ue_grid_rev1(1, [38.5 -98.5 12], 4.1, 8, 2, drop=false), "agg:UeGrid");
            tc.verifyGreaterThan(height(part0_ue_grid_rev1(1, [38.5 -98.5 12], 4, 8, 2, drop=false)), 8);
        end

        function far_antennas_keep_every_handset(tc)
            % RT-244. Two antennas 600 km apart, 32 km around each. The second
            % circle has pi*32^2 = 3217 handsets, within 1% on the first
            % antenna's plane. Without the factor "loose", its edge is lost
            [lat, lon] = reckon(38.5, -98.5, 600, 90, wgs84Ellipsoid("km"));
            t = part0_ue_grid_rev1(1, [38.5 -98.5 5; lat lon 5], 1, 32, 2, drop=false);
            d = distance(lat, lon, t.latitude, t.longitude, wgs84Ellipsoid("km"));
            tc.verifyEqual(nnz(d <= 32), 3217, RelTol=0.01);
            tc.verifyGreaterThan(max(d(d <= 32)), 31.99);
        end
    end

    methods
        function [t, x] = part2(tc, loss_db)
            tmp = string(tc.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
            v = agg_test_case_rev1("values", tmp);
            v.Run = rmfield(v.Run, ["base_station_file", "bs_eirp_dbm_mhz"]);
            v.Run.tx_source = "ue_grid";
            v.Run.ue_eirp_dbm = 26; v.Run.ue_height_m = 2; v.Run.ue_grid_km = 1; v.Run.ue_sim_radius_km = 8;
            v.Run.mc_draw_sets = 1; v.Run.ue_mc_size = 100;
            v.Locations.run = [1; 0; 0];
            rev = fullfile(tmp, "Rev7");
            built = init_aggregate_rev_folder_rev1(1, agg_test_case_rev1("write", tmp, v), rev);
            part0_sim_points_rev15(1, rev, built.cell_sim_data, built.towers, elevation_fn=@(a, b) test_ue_run_rev1.terrain(a, b, 180));
            test_ue_run_rev1.fake_part1(rev, built.cell_sim_data, @(d) repmat(loss_db, size(d)), 0);
            t = part2_aggregate_rev1(1, rev, 0, 0, built.cell_sim_data);
            x = load(fullfile(rev, "K1", "K1_part2_result.mat")).part2_result;
        end
    end
end
