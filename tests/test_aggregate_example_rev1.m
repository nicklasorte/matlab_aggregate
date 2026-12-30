classdef test_aggregate_example_rev1 < matlab.unittest.TestCase
    %TEST_AGGREGATE_EXAMPLE_REV1 The example calculation of one site, the coordination map, and the mitigation levels.
    %   Made-up towers and path loss (mc_test_folder_rev1).
    %   Run with: runtests('test_aggregate_example_rev1')

    properties
        Tmp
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
        function temp(tc)
            tc.Tmp = string(tc.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
        end
    end

    methods (Test)
        function table_and_cdfs_are_the_search(tc)
            [rev, csd] = mc_test_folder_rev1(tc.Tmp, "Rev3", sites="K1", run=struct(mc_draw_sets=3));
            r = part2_aggregate_site_rev1(1, rev, csd, "K1");
            out = aggregate_example_rev1(1, rev, csd, "K1", basemap="darkwater");
            % The set is the one whose own zone is the site's zone
            s = r.sets(out.draw_set);
            tc.verifyEqual(s.zone_km, r.zone_km);
            % The table: the distances that the binary search tried, rising
            tc.verifyEqual(out.table.distance_km, unique(s.visited_km));
            [~, k] = ismember(out.table.distance_km, s.distance_km);
            tc.verifyEqual(out.table.turnoff_list_size, s.n_off(k));
            tc.verifyEqual(out.table.in_db, s.in_db(k), AbsTol=1e-12);
            tc.verifyEqual(out.table.meets_limit, s.pass(k));
            tc.verifyEqual(out.table.is_zone, out.table.distance_km == r.zone_km);
            % The plots: the longest distance, 0 km, halfway, and the zone
            tc.verifyEqual(out.plots.distance_km, [64; 0; 32; r.zone_km]);
            for j = 1:4
                q = out.table(out.table.distance_km == out.plots.distance_km(j), :);
                x = out.plots.draws_in_db{j};
                tc.verifySize(x, [100 1]);                              % one value for each iteration
                tc.verifyEqual(prctile(x, 95), q.in_db, AbsTol=1e-9);
                tc.verifyEqual(nnz(out.plots.off{j}), q.turnoff_list_size);
            end
            tc.verifyFalse(any(out.plots.off{2}));                      % 0 km: no tower can go off
            for f = out.files.'
                tc.verifyTrue(isfile(f), f);
            end
            tc.verifyEqual(numel(out.files), 9);                        % 4 maps, 4 CDFs, and the table
            t = readtable(out.files(1), VariableNamingRule="preserve");
            tc.verifyEqual(t{:, 1}, out.table.distance_km);
            tc.verifyEqual(t{:, 2}, out.table.turnoff_list_size);
            tc.verifyEqual(t{:, 3}, round(out.table.in_db, 2), AbsTol=1e-9);
        end

        function a_site_without_a_zone_stops(tc)
            [rev, csd] = mc_test_folder_rev1(tc.Tmp, "Rev3", sites="K1");
            tc.verifyError(@() aggregate_example_rev1(1, rev, csd, "K1"), "agg:Example");     % no Part 2 result
        end

        function example_sites_is_an_input(tc)
            v = agg_test_case_rev1("values", tc.Tmp);
            v.Run.example_sites = "K1 K2";
            in = read_aggregate_workbook_rev1(1, agg_test_case_rev1("write", tc.Tmp, v));
            tc.verifyEqual(in.Run.example_sites, "K1 K2");
            v.Run.example_sites = "K1 K9";
            try
                read_aggregate_workbook_rev1(1, agg_test_case_rev1("write", tc.Tmp, v));
                tc.verifyFail("K9 was taken");
            catch e
                tc.verifySubstring(string(e.message), "(example_sites): K9 isn't a site with run = yes");
            end
        end

        function coordination_map_joins_zones_that_touch(tc)
            % Two squares that overlap, and one far away: 2 areas
            sq = @(lat, lon) [lat lon; lat+1 lon; lat+1 lon+1; lat lon+1; lat lon];
            file = fullfile(tc.Tmp, "map.png");
            n = aggregate_coordination_map_rev1(1, {sq(38, -98); sq(38.5, -97.5); sq(42, -90); zeros(0, 2)}, file, basemap="darkwater");
            tc.verifyEqual(n, 2);
            tc.verifyTrue(isfile(file));
        end

        function mitigation_levels_are_one_level_at_a_time(tc)
            % K1 with 0, 10, and 20 dB. 0 dB is Part 2's list. Each other
            % level is Part 3's off tier with that reduction alone
            [rev, csd] = mc_test_folder_rev1(tc.Tmp, "Rev3", sites="K1", run=struct(bs_eirp_dbm_mhz=18, mc_draw_sets=2));
            census = part4_test_census_rev1([1 38.5 -98.5 100 10 1; 2 38.5 -95 400 20 2]);
            [~, out] = evalc("mitigation_levels_rev1(1, rev, csd, 0:10:20, fullfile(tc.Tmp, ""levels""), census=census, basemap=""darkwater"")");
            r = part2_aggregate_site_rev1(1, rev, csd, "K1");
            csd{2, end} = [0 20];
            q = part3_mitigation_site_rev1(1, rev, csd, "K1", save_result=false);
            tc.verifyEqual(out.sites.mitigation_db, [0; 10; 20]);
            tc.verifyEqual(out.sites.n_off([1 3]), [numel(r.off_id); q.n_off]);
            tc.verifyEqual(out.sites.n_reduced([1 3]), [0; q.n_changed - q.n_off]);
            tc.verifyTrue(all(diff(out.sites.n_off) <= 0));                 % more mitigation, fewer towers off
            tc.verifyTrue(all(diff(out.sites.max_km) <= 0));
            tc.verifyEqual(out.sites.population(1), 100);                   % the tract at the site. The other is 300 km away
            tc.verifyEqual(out.nationwide.availability, 1 - out.nationwide.population_inside/500, AbsTol=1e-12);
            tc.verifyEqual(out.pea.PEA_Population, 100);
            tc.verifyTrue(all(isfile(out.files)));
            tc.verifyError(@() mitigation_levels_rev1(1, rev, csd, [10 20], tc.Tmp), "agg:Levels");
        end
    end
end
