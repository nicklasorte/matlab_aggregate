classdef test_redteam_part2_gaps_rev1 < matlab.unittest.TestCase
    %TEST_REDTEAM_PART2_GAPS_REV1 Behavior of Part 2 and the runner that no test checked. Made-up data only.
    %   From the independent review of 2026-12-29 (RT-43). All but the last
    %   pass on dc7d6f7. Each one fails on the change named beside it.

    properties
        Tmp
    end
    properties (Constant)
        Key = struct(site_label="K1", seed=12345, stream_base=16)
        R = struct(mc_size=100, percentile=95, limit_dbm=5, margin=0, move_list_margin=1, tf_full_turnoff=0)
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
        function gains_and_clutter_stay_with_their_tower_and_antenna(tc)
            % M12: receive gain not sorted with the towers. M07: antenna 2
            % read with antenna 1's clutter. Row k of antenna a gets a
            % receive gain of k + 1000*a, and clutter 5000*a + k
            [rev, csd] = mc_test_folder_rev1(tc.Tmp, "Rev3", sites="K1", points=[38.5 -98.5 12; 38.55 -98.4 12]);
            at = @(x) fullfile(rev, "K1", x + ".mat");
            g = load(at("K1_tx_geometry")).tx_geometry;
            n = height(g.dist_km);
            g.rx_gain_dbi = (1:n).' + [1000 2000];
            put(at("K1_tx_geometry"), "tx_geometry", g);
            for a = 1:2
                put(at("P2108_clutter_loss_" + a + "_3_K1"), "clutter_loss", repmat(5000*a + (1:n).', 1, 5));
            end
            S = mc_site_tables_rev1(1, rev, csd, "K1");
            bs = load(at("K1_sim_array_list_bs")).sim_array_list_bs;
            [~, row] = ismember(S.id, bs(:, 5));
            tc.verifyFalse(issorted(row));
            tc.verifyEqual(S.fixed_dbm, bs(row, 4) + g.tx_gain_db(row, :) + row + [1000 2000], AbsTol=1e-9);
            tc.verifyEqual(reshape(S.clutter_db(3, :, :), n, 2), row + [5000 10000]);
        end
        function each_antenna_uses_its_own_distances(tc)
            % M11. Tower 1 is loud and 1 km away for antenna 1, tower 2 for
            % antenna 2; each is 9 km from the other antenna. At 5 km each
            % antenna needs its own loud tower off: 20 dBm is over 4 dBm
            S = mc_test_site_rev1([20 -50; -50 20], [1 9; 9 1]);
            T = aggregate_turnoff_list_rev1(1, S, tc.Key, tc.R, 5);
            tc.verifyEqual(T.off, [true; true]);
        end
        function order_is_by_the_median(tc)
            % M10. Tower 1: 0 dBm at every percentage. Tower 2: -1 dBm at
            % 50%, +1 dBm at 90%. By median, tower 1 goes first
            S = mc_test_site_rev1([0; 0], [1; 1]);
            S.loss_db(:, 2) = [3; 2; 1; -1; -2];
            tc.verifyEqual(mc_turnoff_order_rev1(1, S), [1; 2]);
        end
        function in_db_is_the_level_as_I_over_N(tc)
            % M08. The limit is N + I/N, and I/N is -6 dB. A level x dB
            % under the limit is an I/N of -6 - x
            [rev, csd] = mc_test_folder_rev1(tc.Tmp, "Rev3", sites="K1");
            r = mc_test_one_set_rev1(part2_aggregate_site_rev1(1, rev, csd, "K1"));
            tc.verifyEqual(r.in_db, -6 + (r.level_dbm - r.limit_dbm), AbsTol=1e-9);
        end
        function runner_runs_part1_and_labels_each_site(tc)
            % M09: Part 1 left out. M13: rows of Part 2 paired with the wrong
            % site. Needs the ITM terrain tiles for Kansas
            tc.assumeTrue(isfolder(getenv("MATLAB_ITM_TERRAIN_DIR")), "no terrain folder");
            v = agg_test_case_rev1("values", tc.Tmp);
            v.Run.bs_eirp_dbm_mhz = 20;
            book = agg_test_case_rev1("write", tc.Tmp, v); %#ok<NASGU> used in evalc
            rev = fullfile(tc.Tmp, "Rev3");
            mse = fileparts(fileparts(which("stable_hash_rev1"))); %#ok<NASGU> used in evalc
            [~, r] = evalc("run_aggregate_rev1(""workbook"", book, ""rev_folder"", rev, ""check_only"", false, ""workers"", 0, ""matlab_single_entry"", mse)");
            tc.verifyEqual(r.stopped_after, "part2");
            for k = 1:2
                site = r.summary.data_label1(k);
                p = load(fullfile(rev, site, site + "_part2_result.mat")).part2_result;
                tc.verifyEqual([r.summary.zone_km(k), r.summary.n_off(k)], [p.zone_km, numel(p.off_id)]);
                tc.verifyEqual(r.summary.towers_in_range(k), p.record.n_towers);
            end
            tc.verifyNotEqual(r.summary.zone_km(1), r.summary.zone_km(2));       % the check above can tell them apart
        end
        function over_limit_is_negative_under_the_limit(tc)
            % A site that passes is at or under its limit, so over_limit_db
            % is level - limit, 0 or less. The next shorter distance fails,
            % so it is over, above 0
            [rev, csd] = mc_test_folder_rev1(tc.Tmp, "Rev3", sites="K1");
            t = part2_aggregate_rev1(1, rev, 0, 0, csd);
            r = mc_test_one_set_rev1(load(fullfile(rev, "K1", "K1_part2_result.mat")).part2_result);
            tc.assertEqual(t.status, "protected");
            tc.verifyEqual(t.over_limit_db, r.level_dbm(r.distance_km == r.zone_km) - r.limit_dbm, AbsTol=1e-12);
            tc.verifyLessThan(t.over_limit_db, 0);
            tc.verifyEqual(t.next_shorter_over_db, r.level_dbm(r.distance_km == r.zone_km - 1) - r.limit_dbm, AbsTol=1e-12);
            tc.verifyGreaterThan(t.next_shorter_over_db, 0);
        end
    end
end

function put(file, name, value)
s = load(file);
s.(name) = value;
save(file, "-struct", "s");
end
