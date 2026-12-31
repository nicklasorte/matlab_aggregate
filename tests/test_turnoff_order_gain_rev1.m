classdef test_turnoff_order_gain_rev1 < matlab.unittest.TestCase
    %TEST_TURNOFF_ORDER_GAIN_REV1 With an antenna that doesn't rotate, the turnoff order is received power with receive gain (2026-12-29).
    %   Run with: runtests('test_turnoff_order_gain_rev1')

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
        function receive_gain_changes_the_order(tc)
            % EIRP 65 for all. Loss 150, 155, and 160 dB. Without gain the
            % order is 1, 2, 3. Gains of -10, -10, and 5 dBi give -95,
            % -100, and -90, so the order is 3, 1, 2
            S = struct(reliability=50, loss_db=[150 155 160], clutter_db=[0 0 0], fixed_dbm=65 + [0; 0; 0]);
            tc.verifyEqual(mc_turnoff_order_rev2(1, S), [1; 2; 3]);
            S.fixed_dbm = 65 + [-10; -10; 5];
            tc.verifyEqual(mc_turnoff_order_rev2(1, S), [3; 1; 2]);
        end

        function same_as_turning_off_the_strongest_left_each_time(tc)
            % The near-optimal rule with one pointing: turn off the tower
            % whose removal lowers the total most, again and again
            s = RandStream("mt19937ar", Seed=4);
            n = 200;
            S = struct(reliability=50, loss_db=120 + 60*rand(s, 1, n), clutter_db=30*rand(s, 1, n), fixed_dbm=65 + (-10 + 55*rand(s, n, 1)));
            mw = 10.^((S.fixed_dbm - S.loss_db.' - S.clutter_db.')/10);
            near = zeros(n, 1);
            left = true(n, 1);
            for k = 1:n
                [~, near(k)] = max(mw.*left);              % with one pointing, that is the strongest one left
                left(near(k)) = false;
            end
            tc.verifyEqual(mc_turnoff_order_rev2(1, S), near);
        end
    end
end
