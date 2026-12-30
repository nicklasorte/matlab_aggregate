classdef test_redteam_gaps_rev1 < matlab.unittest.TestCase
    %TEST_REDTEAM_GAPS_REV1 Red team finding RT-21: planted errors that the first tests missed.
    %   Made-up sites in Kansas (agg_test_case_rev1): K1 at 38.5 N, 98.5 W, K2 at 38.9 N, 99.5 W.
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
    methods
        function in = read(tc, v)
            in = read_aggregate_workbook_rev1(1, agg_test_case_rev1("write", tc.Tmp, v));
        end
    end
    methods (Test)
        function limit_with_site_noise_and_polarization_loss(tc)
            % K1: 400 K. 10*log10(1.380649e-23*400*1e6) + 30 = -112.579 dBm in
            % 1 MHz; I/N -6 and 3 dB of polarization loss give -115.579.
            % K2: the Run value, 200 K: -115.589 - 6 + 3 = -118.589.
            % Second criterion, I/N 0: 6 dB above each
            v = agg_test_case_rev1("values", tc.Tmp);
            v.Locations.Noise_TempK = [400; NaN; NaN];
            v.Run.X_POL_dB = 3; v.Run.second_in_ratio = 0; v.Run.second_mc_percentile = 99;
            c = aggregate_cell_sim_data_rev3(1, tc.read(v));
            col = @(n) cell2mat(c(2:end, string(c(1, :)) == n));
            tc.verifyEqual(col("dpa_threshold"), [-115.579; -118.589], AbsTol=0.01);
            tc.verifyEqual(col("dpa_second_threshold"), [-109.579; -112.589], AbsTol=0.01);
        end
        function receiver_outside_the_carrier_stops(tc)
            % Carrier 1995 to 2005 MHz, receiver at 2006
            v = agg_test_case_rev1("values", tc.Tmp);
            v.Locations.rx_tuned_mhz(1) = 2006;
            tc.verifyError(@() aggregate_cell_sim_data_rev3(1, tc.read(v)), "agg:Fdr");
        end
        function peak_gain_and_own_pointing(tc)
            % Peak gain, 9 m dish at 2000 MHz, efficiency 0.7: the wavelength is
            % 0.149896 m, pi*D/lambda = 188.62, 0.7*188.62^2 = 24905, 43.96 dBi.
            % Two dishes on EAST (80 W): azimuth = 180 - atand(tand(dlon)/sind(lat))
            %   38.90 N, 99.5 W: dlon 19.5, 180 - 29.42 = 150.58
            %   38.95 N, 98.5 W: dlon 18.5, 180 - 28.02 = 151.98
            v = agg_test_case_rev1("values", tc.Tmp);
            v.Run.rx_gain_model = "s580";
            v.Points = table(["K2"; "K2"], [38.9; 38.95], [-99.5; -98.5], [10; 10], VariableNames=["data_label1", "latitude", "longitude", "rx_height_m"]);
            rev = fullfile(tc.Tmp, "Rev7");
            b = init_aggregate_rev_folder_rev1(1, agg_test_case_rev1("write", tc.Tmp, v), rev);
            part0_sim_points_rev15(1, rev, b.cell_sim_data, b.towers);
            q = load(fullfile(rev, "K2", "K2_rx_pointing.mat")).rx_pointing;
            tc.verifyEqual(q.gmax_dbi, [43.96; 43.96], AbsTol=0.01);
            tc.verifyEqual(q.gs_azimuth(:, 1), [150.58; 151.98], AbsTol=0.3);
        end
        function tower_at_the_radius_is_kept(tc)
            % The help says "sim_radius_km or less"
            t = table(38.6, -98.5, VariableNames=["latitude", "longitude"]);
            r = distance(38.5, -98.5, 38.6, -98.5, wgs84Ellipsoid("km"));
            [~, idx] = part0_towers_in_range_rev1(1, t, [38.5 -98.5 12], r);
            tc.verifyEqual(idx, 1);
        end
    end
end
