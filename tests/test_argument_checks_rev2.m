classdef test_argument_checks_rev2 < matlab.unittest.TestCase
    %TEST_ARGUMENT_CHECKS_REV2 The rev2 functions stop on bad inputs, and give rev1's results on good ones.
    %   Every site is made up (mc_test_site_rev1). Needs matlab_single_entry
    %   (stable_hash_rev1).
    %   Run with: runtests('test_argument_checks_rev2')

    properties
        S, Key, R, P, Order, N
    end

    methods (TestClassSetup)
        function setup(tc)
            p = agg_test_case_rev1("paths");
            tc.assumeNotEmpty(p, "matlab_single_entry not found");
            for f = p
                tc.applyFixture(matlab.unittest.fixtures.PathFixture(f));
            end
            folder = tc.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            tc.applyFixture(matlab.unittest.fixtures.EnvironmentVariableFixture("MATLAB_ITM_TERRAIN_DIR", folder));
            tc.N = 30;
            tc.S = mc_test_site_rev1(tc.N, 2, 5);
            tc.Key = mc_draw_key_rev2(1, 7, 3, "K1", 1:2);
            tc.R = struct(mc_size=40, percentile=95, limit_dbm=0, margin=0, move_list_margin=1, tf_full_turnoff=0);
            C = aggregate_check_rev1(1, tc.S, tc.Key(1), tc.R, false(tc.N, 1));
            tc.R.limit_dbm = max(C.level_dbm) - 6;       % so that some towers have to go off
            tc.P = mc_received_power_rev2(1, tc.S, tc.Key(1), 1, 1:20);
            tc.Order = mc_turnoff_order_rev2(1, tc.S);
        end
    end

    methods
        function s = with(~, s, name, value)
            s.(name) = value;
        end
        function stops(tc, id, name, varargin)
            tc.verifyError(@() feval(name, varargin{:}), id, name);
        end
    end

    methods (Test)
        function good_inputs_give_the_results_of_rev1(tc)
            [s, key, r, p, o] = deal(tc.S, tc.Key, tc.R, tc.P, tc.Order);
            off = false(tc.N, 2);
            off(o(1:5, 1), 2) = true;
            tier = struct(tier_n=zeros(1, 2, 0), tier_factor=zeros(1, 0), a=0, b=0.1);
            a = {"mc_draw_key", {1, 7, 3, ["K1", "K2"], 1:3}; "mc_draw_uniform", {1, key(1), 1, 2, 1:4, s.id}
                "mc_received_power", {1, s, key(1), 1, [3 1]}; "mc_turnoff_order", {1, s}
                "mc_turnoff_count", {1, p, s, o, [0; 20; 61], r.limit_dbm}; "mc_tier_count", {1, p, s, o, 40, r.limit_dbm, tier}
                "mc_aggregate_power", {1, p, s, off}; "mc_tier_power", {1, p, s, 1 - 0.9*off}
                "mc_run_step", {1, s, key(1), 2, 30, @mc_aggregate_power_rev1, {off}, "num_chunks", 3}
                "aggregate_turnoff_list", {1, s, key(1), r, [0 20 61], "num_chunks", 2}; "aggregate_check", {1, s, key(1), r, off}
                "aggregate_zone_search", {1, @(d) d(:) >= 17, 64, 1, 4, [16; 18]}
                "aggregate_zone_sets", {1, [7 3], 4, 12, @(d) true(2, 2), @(x, d) deal([true, d == 12], zeros(1, 1, 2))}
                "aggregate_mitigation_list", {1, s, key, r, 40, [0 10 20], [0 0.5]}; "aggregate_mitigation_check", {1, s, key, r, 61, [0 10], off(:, 2)}
                "radius_note", {NaN, 128, "ue_grid", 1}; "radius_note", {120, 128, "base_stations"}
                "mitigation_zone", {1, [38.5 -98.5 10], [38.6 -98.4; 38.7 -98.9; 38.2 -98.6]}};
            for k = 1:height(a)
                tc.verifyEqual(feval(a{k, 1} + "_rev2", a{k, 2}{:}), feval(a{k, 1} + "_rev1", a{k, 2}{:}), a{k, 1});
            end
            % Not a trivial case: 5 towers off lower the aggregate, and the list isn't empty
            x = mc_aggregate_power_rev2(1, p, s, off);
            tc.verifyLessThan(x(:, 2, 1), x(:, 1, 1));
            tc.verifyGreaterThan(aggregate_turnoff_list_rev2(1, s, key(1), r, 61).n_off, 0);
        end
        function a_blank_list_of_options_is_the_default(tc)
            a = mc_run_step_rev2(1, tc.S, tc.Key(1), 2, 30, @mc_aggregate_power_rev2, {false(tc.N, 1)});
            b = mc_run_step_rev2(1, tc.S, tc.Key(1), 2, 30, @mc_aggregate_power_rev2, {false(tc.N, 1)}, num_chunks=[], folder="");
            tc.verifyEqual(a, b);
            tc.verifyEqual(aggregate_mitigation_list_rev2(1, tc.S, tc.Key, tc.R, 40, [0 10], 0, {}), aggregate_mitigation_list_rev2(1, tc.S, tc.Key, tc.R, 40, [0 10]));
        end
        function monte_carlo_core(tc)
            v = "MATLAB:validators:";
            [s, p, o] = deal(tc.S, tc.P, tc.Order);
            bad = p;
            bad(2) = NaN;
            tier = struct(tier_n=zeros(1, 2, 0), tier_factor=zeros(1, 0), a=0, b=0.1);
            tc.stops(v + "mustBeNonNan", "mc_aggregate_power_rev2", 1, bad, s, false(tc.N, 1));
            tc.stops("agg:Towers", "mc_aggregate_power_rev2", 1, p, s, false(tc.N - 1, 1));
            tc.stops(v + "mustBeNonNan", "mc_tier_power_rev2", 1, bad, s, ones(tc.N, 1));
            tc.stops("agg:Towers", "mc_tier_power_rev2", 1, p, s, ones(tc.N - 1, 1));
            tc.stops(v + "mustBeInRange", "mc_tier_power_rev2", 1, p, s, 2*ones(tc.N, 1));
            tc.stops(v + "mustBeNonNan", "mc_turnoff_count_rev2", 1, bad, s, o, 60, 0);
            tc.stops(v + "mustBeNonNan", "mc_turnoff_count_rev2", 1, p, s, o, NaN, 0);
            tc.stops(v + "mustBeNonnegative", "mc_turnoff_count_rev2", 1, p, s, o, -1, 0);
            tc.stops(v + "mustBeNonNan", "mc_turnoff_count_rev2", 1, p, s, o, 60, NaN);
            tc.stops("agg:Towers", "mc_turnoff_count_rev2", 1, p, s, o(2:end, :), 60, 0);
            tc.stops("agg:Towers", "mc_turnoff_count_rev2", 1, p, s, ones(tc.N, 1), 60, 0);
            tc.stops("agg:Towers", "mc_turnoff_count_rev2", 1, p, tc.with(s, "dist_km", NaN(tc.N, 2)), o, 60, 0);
            tc.stops(v + "mustBeNonNan", "mc_tier_count_rev2", 1, bad, s, o, 40, 0, tier);
            tc.stops("agg:Towers", "mc_tier_count_rev2", 1, p, s, o(2:end, :), 40, 0, tier);
            tc.stops(v + "mustBeNonNan", "mc_tier_count_rev2", 1, p, s, o, NaN, 0, tier);
            tc.stops(v + "mustBeNonnegative", "mc_tier_count_rev2", 1, p, s, o, -1, 0, tier);
            tc.stops(v + "mustBeNonNan", "mc_tier_count_rev2", 1, p, s, o, 40, NaN, tier);
            tc.stops("agg:TierState", "mc_tier_count_rev2", 1, p, s, o, 40, 0, rmfield(tier, "a"));
            tc.stops("agg:TierState", "mc_tier_count_rev2", 1, p, s, o, 40, 0, tc.with(tier, "b", 10));
            tc.stops("agg:TierState", "mc_tier_count_rev2", 1, p, s, o, 40, 0, tc.with(tier, "tier_n", zeros(1, 1, 0)));
        end
        function draws(tc)
            v = "MATLAB:validators:";
            key = tc.with(tc.Key(1), "stream_base", tc.Key(1).stream_base + 1);
            tc.stops(v + "mustBeFinite", "mc_draw_key_rev2", 1, Inf, 3, "K1");
            tc.stops(v + "mustBeFinite", "mc_draw_key_rev2", 1, 7, Inf, "K1");
            tc.stops(v + "mustBeLessThanOrEqual", "mc_draw_key_rev2", 1, 1e17, 3, "K1");
            tc.stops(v + "mustBeLessThanOrEqual", "mc_draw_key_rev2", 1, 7, 1e17, "K1");
            tc.stops(v + "mustBeNonzeroLengthText", "mc_draw_key_rev2", 1, 7, 3, "");
            tc.stops(v + "mustBeFinite", "mc_draw_key_rev2", 1, 7, 3, "K1", Inf);
            tc.stops("agg:DrawKey", "mc_draw_uniform_rev2", 1, key, 1, 1, 1, 1);
            tc.stops("agg:DrawKey", "mc_draw_uniform_rev2", 1, struct(seed=1), 1, 1, 1, 1);
            tc.stops(v + "mustBeFinite", "mc_draw_uniform_rev2", 1, tc.Key(1), 1, 1, Inf, 1);
            tc.stops(v + "mustBeFinite", "mc_draw_uniform_rev2", 1, tc.Key(1), 1, 1, 1, NaN);
            tc.stops("agg:DrawKey", "mc_received_power_rev2", 1, tc.S, key, 1, 1);
            tc.stops(v + "mustBeMember", "mc_received_power_rev2", 1, tc.S, tc.Key(1), 4, 1);
            tc.stops(v + "mustBeInteger", "mc_received_power_rev2", 1, tc.S, tc.Key(1), 1, 3/2);
            tc.stops(v + "mustBePositive", "mc_received_power_rev2", 1, tc.S, tc.Key(1), 1, 0);
        end
        function site_tables(tc)
            must_be_site_tables_rev1(tc.S);                 % the good one passes
            bad = {rmfield(tc.S, "loss_db"), tc.with(tc.S, "loss_db", NaN(5, tc.N, 2)), tc.with(tc.S, "fixed_dbm", 1i*tc.S.fixed_dbm), ...
                tc.with(tc.S, "clutter_db", zeros(4, tc.N, 2)), tc.with(tc.S, "id", tc.S.id.'), tc.with(tc.S, "id", tc.S.id - 0.5), ...
                tc.with(tc.S, "dist_km", -tc.S.dist_km), tc.with(tc.S, "reliability", flip(tc.S.reliability)), ...
                tc.with(tc.S, "reliability", ""), mc_test_site_rev1(zeros(0, 1), zeros(0, 1))};
            for k = 1:numel(bad)
                tc.verifyError(@() must_be_site_tables_rev1(bad{k}), "agg:SiteTables", "case " + k);
            end
            b = bad{2};
            for name = ["mc_received_power_rev2", "mc_turnoff_order_rev2", "mc_run_step_rev2", "aggregate_turnoff_list_rev2", "aggregate_check_rev2", ...
                    "aggregate_mitigation_list_rev2", "aggregate_mitigation_check_rev2"]
                rest = struct(mc_received_power_rev2={{tc.Key(1), 1, 1}}, mc_turnoff_order_rev2={{}}, mc_run_step_rev2={{tc.Key(1), 2, 5, @mc_aggregate_power_rev2, {false(tc.N, 1)}}}, ...
                    aggregate_turnoff_list_rev2={{tc.Key(1), tc.R, 20}}, aggregate_check_rev2={{tc.Key(1), tc.R, false(tc.N, 1)}}, ...
                    aggregate_mitigation_list_rev2={{tc.Key, tc.R, 20, [0 10]}}, aggregate_mitigation_check_rev2={{tc.Key, tc.R, 20, [0 10], false(tc.N, 1)}});
                tc.stops("agg:SiteTables", name, 1, b, rest.(name){:});
            end
        end
        function a_function_asks_only_for_the_tables_it_reads(tc)
            % Neither the order nor the received power reads dist_km, and the order doesn't read id
            some = rmfield(tc.S, ["dist_km", "id"]);
            tc.verifyEqual(mc_turnoff_order_rev2(1, some), mc_turnoff_order_rev1(1, some));
            some = rmfield(tc.S, "dist_km");
            tc.verifyEqual(mc_received_power_rev2(1, some, tc.Key(1), 1, 1:3), mc_received_power_rev1(1, some, tc.Key(1), 1, 1:3));
        end
        function run_values(tc)
            all_of = ["mc_size", "percentile", "limit_dbm", "margin", "move_list_margin", "tf_full_turnoff"];
            must_be_run_values_rev1(tc.R, all_of);
            bad = {"mc_size", 3/2; "mc_size", 0; "percentile", 101; "percentile", [95 50]; "limit_dbm", NaN; "limit_dbm", []; "margin", Inf; ...
                "margin", [0 0]; "move_list_margin", "1"; "tf_full_turnoff", 2};
            for k = 1:height(bad)
                r = tc.with(tc.R, bad{k, :});
                tc.verifyError(@() must_be_run_values_rev1(r, all_of), "agg:RunValues", bad{k, 1});
            end
            r = rmfield(tc.R, "mc_size");
            tc.stops("agg:RunValues", "aggregate_turnoff_list_rev2", 1, tc.S, tc.Key(1), r, 20);
            tc.stops("agg:RunValues", "aggregate_check_rev2", 1, tc.S, tc.Key(1), r, false(tc.N, 1));
            tc.stops("agg:RunValues", "aggregate_mitigation_list_rev2", 1, tc.S, tc.Key, r, 20, [0 10]);
            tc.stops("agg:RunValues", "aggregate_mitigation_check_rev2", 1, tc.S, tc.Key, r, 20, [0 10], false(tc.N, 1));
        end
        function lists_and_steps(tc)
            v = "MATLAB:validators:";
            [s, key, r] = deal(tc.S, tc.Key, tc.R);
            tc.stops(v + "mustBeFolder", "mc_run_step_rev2", 1, s, key(1), 2, 5, @mc_aggregate_power_rev2, {false(tc.N, 1)}, "folder", "none_here");
            tc.stops(v + "mustBeNonzeroLengthText", "mc_run_step_rev2", 1, s, key(1), 2, 5, @mc_aggregate_power_rev2, {false(tc.N, 1)}, "name", "");
            tc.stops(v + "mustBeMember", "mc_run_step_rev2", 1, s, key(1), 0, 5, @mc_aggregate_power_rev2, {false(tc.N, 1)});
            tc.stops(v + "mustBeNonNan", "aggregate_turnoff_list_rev2", 1, s, key(1), r, NaN);
            tc.stops(v + "mustBeNonnegative", "aggregate_turnoff_list_rev2", 1, s, key(1), r, -1);
            tc.stops("agg:Towers", "aggregate_check_rev2", 1, s, key(1), r, false(tc.N - 1, 1));
            tc.stops(v + "mustBeMember", "aggregate_check_rev2", 1, s, key(1), r, 2*ones(tc.N, 1));
            for name = ["aggregate_mitigation_list_rev2", "aggregate_mitigation_check_rev2"]
                rest = {[0 10]};
                if contains(name, "check")
                    rest = {[0 10], false(tc.N, 1)};
                end
                tc.stops(v + "mustBeNonNan", name, 1, s, key, r, NaN, rest{:});
                tc.stops(v + "mustBeNonnegative", name, 1, s, key, r, -1, rest{:});
                tc.stops("agg:DrawKey", name, 1, s, struct(seed={}, stream_base={}), r, 20, rest{:});
            end
            tc.stops("agg:Part3Inputs", "aggregate_mitigation_list_rev2", 1, s, key, r, 20, [0 10], 0, {{}});
            tc.stops("agg:Part3Inputs", "aggregate_mitigation_check_rev2", 1, s, key, r, 20, [0 10], false(tc.N, 1), {{}});
            tc.stops(v + "mustBeFinite", "aggregate_mitigation_check_rev2", 1, s, key, r, 20, [0 10], false(tc.N, 1), {}, "step_db", Inf);
            tc.stops(v + "mustBeFinite", "aggregate_mitigation_check_rev2", 1, s, key, r, 20, [0 10], false(tc.N, 1), {}, "max_extra_db", Inf);
        end
        function zones(tc)
            v = "MATLAB:validators:";
            passes = @(d) d(:) >= 3;
            tc.stops(v + "mustBeFinite", "aggregate_zone_search_rev2", 1, passes, Inf, 1);     % rev1 doesn't end
            tc.stops(v + "mustBeNonNan", "aggregate_zone_search_rev2", 1, passes, 64, 1, 1, NaN);
            tc.stops(v + "mustBeNonnegative", "aggregate_zone_search_rev2", 1, passes, 64, 1, 1, -5);
            f = {@(d) true, @(off, d) deal(true, 0)};
            tc.stops("agg:ZoneSets", "aggregate_zone_sets_rev2", 1, 20, 1, 16, f{:});          % rev1 returns 16 km
            tc.stops(v + "mustBeNonnegative", "aggregate_zone_sets_rev2", 1, -3, 1, 16, f{:});
            tc.stops(v + "mustBeFinite", "aggregate_zone_sets_rev2", 1, 5, Inf, 16, f{:});
            tc.stops(v + "mustBeFinite", "aggregate_zone_sets_rev2", 1, 5, 1, NaN, f{:});
            tc.stops(v + "mustBeNonnegative", "radius_note_rev2", -5, 128, "ue_grid");
            tc.stops(v + "mustBeFinite", "radius_note_rev2", 120, Inf, "ue_grid");
            tc.stops(v + "mustBeMember", "radius_note_rev2", 120, 128, "ue_gird");
            tc.stops(v + "mustBePositive", "radius_note_rev2", 120, 128, "ue_grid", 0);
            tc.stops("agg:Input", "mitigation_zone_rev2", 1, [-98.5 38.5], [38.6 -98.5]);
            tc.stops("agg:Input", "mitigation_zone_rev2", 1, [38.5 -98.5], [-98.6 38.5]);
        end
        function terrain_points(tc)
            get = @(region) region;
            tc.verifyEqual(get_terrain_tiles_rev2(1, zeros(0, 2), 20, get), 0);
            % 38.5 N, 98.5 W with 30 km is inside one tile, 55 km or 43 km from its edges
            tc.verifyEqual(get_terrain_tiles_rev2(1, [38.5 -98.5 10], 30, get), 1);
            tc.stops("agg:Input", "get_terrain_tiles_rev2", 1, [-98.5 38.5], 20, get);
            tc.stops("MATLAB:validators:mustBeFinite", "get_terrain_tiles_rev2", 1, [38.5 NaN], 20, get);
            tc.stops("agg:Input", "get_terrain_tiles_rev2", 1, 38.5, 20, get);
            tc.stops("MATLAB:validators:mustBeFinite", "get_terrain_tiles_rev2", 1, [38.5 -98.5], Inf, get);
        end
    end
end
