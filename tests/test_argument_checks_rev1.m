classdef test_argument_checks_rev1 < matlab.unittest.TestCase
    %TEST_ARGUMENT_CHECKS_REV1 Bad inputs stop at the start of a function, and good ones pass.
    %   Run with: runtests('test_argument_checks_rev1')

    properties
        S
        R
        Key
        Csd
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
        function inputs(tc)
            % Three towers and one antenna. The losses are the same at each percentage
            tc.S = struct(site_label="K1", id=(1:3).', reliability=[10; 90], dist_km=[1; 2; 3], fixed_dbm=[0; 0; 0], ...
                loss_db=repmat([100 110 120], 2, 1), clutter_db=zeros(2, 3));
            tc.R = struct(mc_size=20, percentile=95, limit_dbm=-105, margin=0, move_list_margin=0, tf_full_turnoff=0);
            tc.Key = mc_draw_key_rev1(1, 7, 1, "K1");
            tc.Csd = {'data_label1', 'base_protection_pts', 'sim_radius_km'; 'K1', [39 -98 10], 64};
        end
    end

    methods (Test)
        function good_inputs_pass(tc)
            % Tower 1 is at -100 dBm, over the limit of -105. Tower 2 at -110 and
            % tower 3 at -120 add up to -109.6. So the count is 1, and the rule of
            % one more tower makes it 2
            T = aggregate_turnoff_list_rev1(1, tc.S, tc.Key, tc.R, 5);
            tc.verifyEqual(T.n_off, 2);
            C = aggregate_check_rev1(1, tc.S, tc.Key, tc.R, T.off, workers=0);
            tc.verifyEqual(C.level_dbm, -120, AbsTol=1e-9);
            tc.verifyTrue(C.pass);
            tc.verifyEqual(aggregate_check_rev1(1, tc.S, tc.Key, tc.R, double(T.off)).level_dbm, C.level_dbm);     % 0 and 1 work too
            must_be_cell_sim_data_rev1(tc.Csd, ["data_label1", "sim_radius_km"]);
            must_have_columns_rev1(table(1, VariableNames="a"), "a");
            must_be_lat_lon_rev1([90 -180; NaN NaN]);
            must_be_lat_lon_rev1(zeros(0, 2));
        end

        function a_list_that_is_too_short_stops(tc)
            % MATLAB takes it without an error, and leaves out the last tower
            P = ones(3, 1);
            tc.verifyError(@() mc_aggregate_power_rev1(1, P, tc.S, false(2, 1)), "agg:Input");
            tc.verifyError(@() mc_tier_power_rev1(1, P, tc.S, ones(2, 1)), "agg:Input");
            tc.verifyError(@() mc_turnoff_count_rev1(1, P, tc.S, [1; 2], 5, 0), "agg:Input");
            tc.verifyError(@() mc_tier_count_rev1(1, P, tc.S, [1; 2], 5, 0, struct(tier_n=zeros(1, 1, 0), tier_factor=[], a=0, b=1)), "agg:Input");
            tc.verifyError(@() aggregate_check_rev1(1, tc.S, tc.Key, tc.R, false(2, 1)), "agg:Input");
        end

        function a_missing_field_is_named(tc)
            f = @(s, name) rmfield(s, name);
            check = @(call, name) tc.verifyThat(call, matlab.unittest.constraints.Throws("agg:Input"), "no error for " + name);
            check(@() aggregate_turnoff_list_rev1(1, f(tc.S, "dist_km"), tc.Key, tc.R, 5), "S.dist_km");
            check(@() aggregate_turnoff_list_rev1(1, tc.S, f(tc.Key, "seed"), tc.R, 5), "key.seed");
            check(@() aggregate_turnoff_list_rev1(1, tc.S, tc.Key, f(tc.R, "move_list_margin"), 5), "R.move_list_margin");
            check(@() aggregate_mitigation_list_rev1(1, tc.S, tc.Key, f(tc.R, "limit_dbm"), 5, [0 10]), "R.limit_dbm");
            check(@() aggregate_mitigation_check_rev1(1, tc.S, tc.Key, f(tc.R, "margin"), 5, [0 10], false(3, 1)), "R.margin");
            check(@() mc_received_power_rev1(1, f(tc.S, "clutter_db"), tc.Key, 1, 1), "S.clutter_db");
            check(@() mc_turnoff_order_rev1(1, f(tc.S, "loss_db")), "S.loss_db");
            check(@() mc_rebuild_draw_rev1(1, f(tc.S, "dist_km"), tc.Key, 1, 1, 1), "S.dist_km");
            check(@() aggregate_cell_sim_data_rev3(1, struct(Run=1)), "in.Locations");
            check(@() part4_area_tables_rev1(1, struct(pea=1), tempdir, "a"), "r.urban_area");
            try
                must_have_fields_rev1(struct(a=1), ["a", "b", "c"]);
            catch e
                tc.verifyEqual(e.message, 'The struct has no field b, c.');
            end
        end

        function numbers_out_of_range_stop(tc)
            tc.verifyError(@() aggregate_turnoff_list_rev1(1, tc.S, tc.Key, tc.R, -1), "MATLAB:validators:mustBeNonnegative");
            tc.verifyError(@() aggregate_turnoff_list_rev1(1, tc.S, tc.Key, tc.R, NaN), "MATLAB:validators:mustBeNonnegative");
            tc.verifyError(@() mc_received_power_rev1(1, tc.S, tc.Key, 4, 1), "MATLAB:validators:mustBeMember");
            tc.verifyError(@() mc_turnoff_count_rev1(1, ones(3, 1), tc.S, (1:3).', 5, NaN), "MATLAB:validators:mustBeNonNan");
            tc.verifyError(@() mc_tier_power_rev1(1, ones(3, 1), tc.S, [1; 1; Inf]), "MATLAB:validators:mustBeFinite");
            tc.verifyError(@() mc_run_step_rev1(1, tc.S, tc.Key, 1, 10, @mc_aggregate_power_rev1, {false(3, 1)}, num_chunks=1/2), "MATLAB:validators:mustBeInteger");
            tc.verifyError(@() get_terrain_tiles_rev1(1, [39 -98], Inf), "MATLAB:validators:mustBeFinite");
        end

        function swapped_latitude_and_longitude_stop(tc)
            tc.verifyError(@() mitigation_zone_rev1(1, [-98 39], [39 -97]), "agg:Input");
            tc.verifyError(@() mitigation_zone_rev1(1, [39 -98], [-97 39]), "agg:Input");
            tc.verifyError(@() get_terrain_tiles_rev1(1, [-98 39], 20), "agg:Input");
            tc.verifyError(@() must_be_lat_lon_rev1(39), "agg:Input");
        end

        function cell_sim_data_rules(tc)
            two = [tc.Csd, {'sim_radius_km'; 128}];
            number = tc.Csd;
            number{1, 2} = 5;
            for bad = {tc.Csd(1, :), {}, struct(a=1), two, number}
                tc.verifyError(@() must_be_cell_sim_data_rev1(bad{1}), "agg:Input");
            end
            tc.verifyError(@() must_be_cell_sim_data_rev1(tc.Csd, ["data_label1", "base_seed"]), "agg:Input");
            tc.verifyError(@() aggregate_zone_table_rev1(1, tempdir, tc.Csd(:, 1:2)), "agg:Input");
            tc.verifyError(@() part2_aggregate_rev1(1, tempdir, 0, 0, tc.Csd), "agg:Input");
            tc.verifyError(@() part2_aggregate_site_rev1(1, tempdir, tc.Csd, ""), "MATLAB:validators:mustBeNonzeroLengthText");
            tc.verifyError(@() part2_aggregate_site_rev1(1, tempdir, tc.Csd, "K1", workers=0.5), "MATLAB:validators:mustBeInteger");
        end

        function a_missing_column_stops(tc)
            t = table("a", VariableNames="data_label1");
            tc.verifyError(@() merge_zones_rev1(1, t, t), "agg:Input");
            tc.verifyError(@() location_zones_rev1(1, t, t), "agg:Input");
            tc.verifyError(@() aggregate_zone_kml_rev1(1, t, "a.kml"), "agg:Input");
            tc.verifyError(@() part4_site_tables_rev1(1, t, tempdir, "a"), "agg:Input");
            tc.verifyError(@() union_zones_rev1(1, tempdir, tempdir, t, 50), "agg:Input");
            tc.verifyError(@() zone_area_workbook_rev1(1, t, "a.xlsx"), "agg:Input");
            tc.verifyError(@() must_have_columns_rev1(1, "a"), "agg:Input");
        end
    end
end
