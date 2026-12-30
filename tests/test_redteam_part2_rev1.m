classdef test_redteam_part2_rev1 < matlab.unittest.TestCase
    %TEST_REDTEAM_PART2_REV1 Red team tests for Part 2. Made-up data only.
    %   From the independent review of 2026-12-29 (RT-42 to RT-48).
    %   Fail on dc7d6f7: larger_distance_that_fails_is_reported (D-03),
    %   tower_id_over_the_draw_limit_stops_at_the_read (D-01), and
    %   stale_frequency_stops (D-04). count_rounds_up (D-02) passes there,
    %   and fails when ceil is changed to floor.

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
        function larger_distance_that_fails_is_reported(tc)
            % Work in mW with the limit at 3.162 (5 dBm) and the list limit
            % at 2.512 (4 dBm). Towers, by strength:
            %   A 1000 at 1 km;  G 1.900 at 7 km;  F 1.122 at 5.2 km;
            %   B 1.000 at 1 km, up to 1.45 dB more: 1.35 at the 95th percentile
            % 1 km: A off leaves B, 1.35 <= 2.512, so k = 1, and the extra
            %   tower is B. On: F + G = 3.022 <= 3.162. PASS
            % 6 km: A off leaves B + F = 2.47 <= 2.512, so k = 1, and the
            %   extra tower is F. On: B + G = 3.25 > 3.162. FAIL
            % 7 km: k = 2 (A, G), extra F. On: B. PASS
            % The search tries 64, 0, 32, 16, 8, 4, 2, 1 and reports 1 km.
            % The look-ahead computed 6 km too, and it failed
            [rev, csd] = mc_test_folder_rev1(tc.Tmp, "Rev3", sites="K1", run=struct(mc_size=2000));
            at = @(x) fullfile(rev, "K1", x + ".mat");
            bs = load(at("K1_sim_array_list_bs")).sim_array_list_bs(1:4, :);
            limit = csd{2, string(csd(1, :)) == "dpa_threshold"};
            bs(:, 4) = limit - 5 + 200 + [30; 0; 0.5; 10*log10(1.9)];      % A, B, F, G, through 200 dB of loss
            d = [1; 1; 5.2; 7];
            loss = repmat(200, 4, 5);                                      % at 1, 10, 50, 90, 99 percent
            loss(2, 1:2) = 200 - 1.45*[1, 40/49];                          % B: a straight line from 50 to 1 percent
            put(at("K1_sim_array_list_bs"), "sim_array_list_bs", bs);
            zero = zeros(4, 1);
            put(at("K1_tx_geometry"), "tx_geometry", struct(dist_km=d, az_site_to_tx_deg=zero, rx_gain_dbi=zero, tx_gain_db=zero));
            put(at("ITM_pathloss_1_3_K1"), "pathloss", loss);
            put(at("P2108_clutter_loss_1_3_K1"), "clutter_loss", zeros(4, 5));
            c = dir(fullfile(rev, "K1", "pathloss_*", "chunk_*.mat"));
            c = fullfile(c.folder, c.name);
            put(c, "key", bs(:, 1:3));
            put(c, "loss_db", loss);
            r = mc_test_one_set_rev1(part2_aggregate_site_rev1(1, rev, csd, "K1"));
            tc.assertEqual(r.zone_km, 1);
            tc.assertEqual(r.pass(ismember(r.distance_km, [1 6 7])), [true; false; true]);
            % By now the result has to say so: 6 km, in a field and in words.
            % 5 km passes: A off leaves B, and B is the extra one. On: F + G
            tc.verifyEqual(r.fails_above_km, 6);
            tc.verifySubstring(strjoin(r.notes), "above the zone");
        end
        function tower_id_over_the_draw_limit_stops_at_the_read(tc)
            % mc_draw_uniform_rev1 takes IDs 1 to 1,000,000. An ID outside
            % that has to stop before Part 1 spends hours on path loss
            for id = [1000001 0 12.5]
                f = fullfile(tc.Tmp, "towers.xlsx");
                writecell({'Latitude', 'Longitude', 'Height_M', 'AZI', 'ID'; 38.6, -98.5, 20, 0, id}, f, WriteMode="replacefile");
                tc.verifyError(@() read_base_stations_rev1(1, f), "agg:BaseStations", "ID " + id);
            end
        end
        function stale_frequency_stops(tc)
            % Path loss made at 2000 MHz. The rows change to 1000 MHz, Part 0
            % runs again, and Part 1 doesn't: Part 2 has to stop
            [rev, csd] = mc_test_folder_rev1(tc.Tmp, "Rev3", sites="K1");
            csd{2, string(csd(1, :)) == "FreqMHz"} = 1000;
            towers = read_base_stations_rev1(1, fullfile(tc.Tmp, "book_Rev3", "towers.xlsx"));
            part0_sim_points_rev15(1, rev, csd, towers);
            tc.verifyError(@() mc_site_tables_rev1(1, rev, csd, "K1"), "agg:Part2Inputs");
        end
        function count_rounds_up(tc)
            % 100 iterations, one tower inside, 95th percentile. The limit
            % sits between the 5th and 6th strongest iterations, so need is 1
            % in 5 iterations and 0 in 95. prctile is halfway between the
            % 95th value (0) and the 96th (1): 0.5. Rounded up, k = 1
            key = struct(site_label="K1", seed=12345, stream_base=16);
            S = mc_test_site_rev1(0, 1);
            S.loss_db = [100; 110; 150; 190; 199];
            p = sort(10*log10(mc_received_power_rev1(1, S, key, 1, 1:100)), "descend");
            R = struct(mc_size=100, percentile=95, limit_dbm=(p(5) + p(6))/2, margin=0, move_list_margin=0, tf_full_turnoff=0);
            T = aggregate_turnoff_list_rev1(1, S, key, R, 1);
            tc.verifyEqual(sum(T.need), 5);
            tc.verifyEqual(T.k, 1);
        end
    end
end

function put(file, name, value)
% Change one variable of a .mat file, and keep the others
s = load(file);
s.(name) = value;
save(file, "-struct", "s");
end
