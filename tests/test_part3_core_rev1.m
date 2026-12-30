classdef test_part3_core_rev1 < matlab.unittest.TestCase
    %TEST_PART3_CORE_REV1 Part 3's count, tiers, check, and margin rule on made-up towers.
    %   Checks M1 to M8, M13, and M14 of the plan, for
    %   the functions below Part 3's site function. The hand cases use
    %   towers with known received powers and no randomness
    %   (mc_test_site_rev1 with two inputs), so every draw gives the same
    %   power and the percentile is the value itself.
    %   Needs matlab_single_entry (stable_hash_rev1).
    %   Run with: runtests('test_part3_core_rev1')
    %
    %   The four towers of the hand cases receive 100, 10, 1, and 0.1 mW
    %   (20, 10, 0, and -10 dBm), strongest first, all 10 km away. Added up
    %   from the weakest: 0.1, 1.1, 11.1, 111.1 mW.

    properties
        Tmp
        Key
    end

    methods (TestClassSetup)
        function paths(tc)
            p = agg_test_case_rev1("paths");
            tc.assumeNotEmpty(p, "matlab_single_entry not found");
            for f = p
                tc.applyFixture(matlab.unittest.fixtures.PathFixture(f));
            end
            tc.Key = mc_draw_key_rev1(1, 7, 3, "K1", 1:2);
        end
    end
    methods (TestMethodSetup)
        function temp(tc)
            tc.Tmp = string(tc.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
        end
    end

    methods
        function S = four(~, extra_mw, extra_km)
            % The four towers, and any more: received mW, and km
            mw = [100; 10; 1; 0.1];
            km = [10; 10; 10; 10];
            if nargin > 1
                mw = [mw; extra_mw(:)];
                km = [km; extra_km(:)];
            end
            S = mc_test_site_rev1(10*log10(mw), km);
        end
        function R = settings(~, limit_mw)
            R = struct(mc_size=20, percentile=95, limit_dbm=10*log10(limit_mw), margin=0, move_list_margin=0, tf_full_turnoff=0);
        end
        function [S, R] = random_site(tc, n, p, seed, down_db)
            % Made-up towers with random path loss. The limit is down_db
            % under the 95th percentile of the aggregate with every tower on
            S = mc_test_site_rev1(n, p, seed);
            R = struct(mc_size=200, percentile=95, limit_dbm=0, margin=0, move_list_margin=1, tf_full_turnoff=0);
            C = aggregate_check_rev1(1, S, tc.Key(1), R, false(n, 1));
            R.limit_dbm = max(C.level_dbm, [], "all") - down_db;
        end
    end

    methods (Test)
        % ---- The count (M2, M3)
        function count_by_hand(tc)
            % Off tier, reductions 0 and 10, limit 5 mW. Every tower at
            % 10 dB: 0.01, 0.11, 1.11, 11.11 mW from the weakest. One total
            % is over 5, so 1 tower has to go off
            S = tc.four();
            P = repmat(10.^(S.fixed_dbm/10), 1, 3);                        % 3 iterations, all alike
            state = struct(tier_n=zeros(1, 1, 0), tier_factor=zeros(1, 0), a=0, b=0.1);
            need = mc_tier_count_rev1(1, P, S, (1:4).', 50, 10*log10(5), state);
            tc.verifyEqual(need, [1; 1; 1]);
            % 10 dB tier, limit 15 mW, nothing off. With the k weakest at
            % 0 dB and the others at 10 dB:
            %   total(k) = 0.1*111.1 + 0.9*[0.1 1.1 11.1 111.1] = 11.2, 12.1, 21.1, 111.1
            % Two are over 15, so the 2 strongest need 10 dB
            state = struct(tier_n=zeros(1, 1, 1), tier_factor=0, a=0.1, b=1);
            need = mc_tier_count_rev1(1, P, S, (1:4).', 50, 10*log10(15), state);
            tc.verifyEqual(need, [2; 2; 2]);
            % The same tier when the strongest tower is already off: the
            % other three give 0.1, 1.1, 11.1, so
            %   total(k) = 0.1*11.1 + 0.9*[0.1 1.1 11.1] = 1.2, 2.1, 11.1
            % Limit 2 mW: two are over. Limit 15 mW: none
            state.tier_n(1, 1, 1) = 1;
            need = mc_tier_count_rev1(1, P, S, (1:4).', 50, 10*log10([2 15]), state);
            tc.verifyEqual(squeeze(need(1, 1, 1, :)).', [2 0]);
            % A tower already at 10 dB still adds power. Off: none. At
            % 10 dB: the strongest (10 mW of its 100). 0 dB tier (a = 0.1 is
            % the 10 dB tier's factor, b = 1):
            %   total(k) = 10 + 0.1*11.1 + 0.9*[0.1 1.1 11.1] = 11.2, 12.1, 21.1
            % Limit 12 mW: two are over. Counting the 10 dB tower as off
            % would give 1.2, 2.1, 11.1: none
            state = struct(tier_n=cat(3, 0, 1), tier_factor=[0 0.1], a=0.1, b=1);
            need = mc_tier_count_rev1(1, P, S, (1:4).', 50, 10*log10(12), state);
            tc.verifyEqual(need(1), 2);
        end

        function count_leaves_out_towers_outside(tc)
            % A fifth tower of 1000 mW, 60 km away, outside the 50 km zone
            S = tc.four(1000, 60);
            P = 10.^(S.fixed_dbm/10);
            order = mc_turnoff_order_rev1(1, S);
            tc.verifyEqual(order.', [5 1 2 3 4]);
            state = struct(tier_n=zeros(1, 1, 0), tier_factor=zeros(1, 0), a=0, b=0.1);
            tc.verifyEqual(mc_tier_count_rev1(1, P, S, order, 50, 10*log10(5), state), 1);
            tc.verifyEqual(mc_tier_count_rev1(1, P, S, order, 70, 10*log10(5), state), 2);    % inside too: 0.01, 0.11, 1.11, 11.11, 111.11
        end

        function count_equals_trying_every_number(tc)
            % M3: 50 random cases against a loop that tries every k
            s = RandStream("mt19937ar", Seed=21);
            for trial = 1:50
                n = randi(s, [3 9]);
                p = randi(s, 2);
                j = 7;
                g = randi(s, 3);
                S = mc_test_site_rev1(zeros(n, p), 100*rand(s, n, p));
                P = 10.^(3*randn(s, n, j, p));
                order = zeros(n, p);
                for a = 1:p
                    order(:, a) = randperm(s, n).';
                end
                zone = 20 + 70*rand(s);
                b = rand(s);
                a_factor = b*rand(s)*(trial > 5);                          % the first cases are the off tier
                tiers = 2;
                factor = [0, a_factor*rand(s)];
                tier_n = zeros(g, p, tiers);
                for a = 1:p
                    inside = nnz(S.dist_km(:, a) <= zone);
                    for m = 1:g
                        first = randi(s, [0 inside]);
                        tier_n(m, a, :) = [first, randi(s, [0 inside - first])];
                    end
                end
                limit = 10*log10(sum(P(:, 1, 1))*rand(s, g, 2));
                state = struct(tier_n=tier_n, tier_factor=factor, a=a_factor, b=b);
                need = mc_tier_count_rev1(1, P, S, order, zone, limit, state);
                tc.verifySize(need, [j g p 2]);
                tc.verifyEqual(need, every_k(P, S, order, zone, limit, state), "trial " + trial);
            end
        end

        function power_by_hand(tc)
            % Factors 0 (off), 0.1 (10 dB), 1, 1: 1 + 1 + 0.1 = 2.1 mW
            S = tc.four();
            P = repmat(10.^(S.fixed_dbm/10), 1, 2);
            agg = mc_tier_power_rev1(1, P, S, [[0; 0.1; 1; 1], zeros(4, 1), ones(4, 1)]);
            tc.verifySize(agg, [2 3]);
            tc.verifyEqual(agg(1, :), [10*log10(2.1), -Inf, 10*log10(111.1)], AbsTol=1e-12);
        end

        function power_of_an_off_list_is_part2s(tc)
            % With factors of 0 and 1 only, the level is Part 2's, to the
            % last bit: so reductions of 0 give Part 2's own check
            S = mc_test_site_rev1(40, 2, 4);
            P = mc_received_power_rev1(1, S, tc.Key(1), 2, 1:30);
            off = mod(S.id, 3) == 0;
            tc.verifyEqual(mc_tier_power_rev1(1, P, S, double(~off)), mc_aggregate_power_rev1(1, P, S, off));
        end

        % ---- Tiers (M1, M2, M7, M8, M14)
        function tiers_by_hand(tc)
            % Reductions 0 and 10 dB.
            % Limit 5 mW. Off tier: count 1 (see count_by_hand), and one
            % more: the 2 strongest go off. 10 dB tier: the 1 and 0.1 mW
            % towers are left, total(k) = 0.1*1.1 + 0.9*[0.1 1.1] = 0.2, 1.1:
            % none over 5. So: off, off, no change, no change
            S = tc.four();
            L = aggregate_mitigation_list_rev1(1, S, tc.Key(1), tc.settings(5), 50, [0 10], 0);
            tc.verifyEqual(L.reduction_db.', [Inf Inf 0 0]);
            tc.verifyEqual(squeeze(L.tier_n).', [2 0]);
            tc.verifyEqual(L.tier_db, [Inf 10]);
            % Limit 15 mW. Off tier: 0.01 to 11.11, none over 15. 10 dB
            % tier: 11.2, 12.1, 21.1, 111.1: count 2, and one more. So:
            % 10 dB for the 3 strongest. Check: 10 + 1 + 0.1 + 0.1 = 11.2 mW
            L = aggregate_mitigation_list_rev1(1, S, tc.Key(1), tc.settings(15), 50, [0 10], 0);
            tc.verifyEqual(L.reduction_db.', [10 10 10 0]);
            tc.verifyEqual(squeeze(L.tier_n).', [0 3]);
            % The order of the input doesn't matter, and a tower outside
            % the zone gets nothing
            S = tc.four(1000, 60);
            L = aggregate_mitigation_list_rev1(1, S, tc.Key(1), tc.settings(15), 50, [10 0], 0);
            tc.verifyEqual(L.reduction_db.', [10 10 10 0 0]);
            tc.verifyEqual(L.reductions_db.', [10 0]);
        end

        function zero_alone_is_part2s_list(tc)
            % M1: reductions of 0 only give Part 2's list, tower for tower,
            % at several distances, with one antenna and with two
            for p = 1:2
                [S, R] = tc.random_site(80, p, 30 + p, 12);
                for zone = [15 30 60]
                    T = aggregate_turnoff_list_rev1(1, S, tc.Key(1), R, zone);
                    L = aggregate_mitigation_list_rev1(1, S, tc.Key(1), R, zone, 0, 0);
                    tc.verifyEqual(isinf(L.reduction_db), T.off);
                    tc.verifyEqual(L.reduction_db(~T.off), zeros(nnz(~T.off), 1));
                    tc.verifyGreaterThan(nnz(T.off), 0);
                end
            end
        end

        function fewer_towers_off_and_in_order(tc)
            % M7: with a reduction to share the work, no more towers go off
            % than in Part 2, for the same draws and margin.
            % M8: for one antenna, a stronger tower inside the zone never
            % has a smaller reduction than a weaker one
            [S, R] = tc.random_site(120, 1, 41, 15);
            zone = 45;
            part2 = aggregate_turnoff_list_rev1(1, S, tc.Key(1), R, zone);
            L = aggregate_mitigation_list_rev1(1, S, tc.Key(1), R, zone, [0 10 20 30], 0);
            tc.verifyLessThanOrEqual(nnz(isinf(L.reduction_db)), part2.n_off);
            tc.verifyGreaterThanOrEqual(nnz(L.reduction_db > 0), part2.n_off);     % a reduction does less than off, so no fewer towers change
            order = mc_turnoff_order_rev1(1, S);
            inside = order(S.dist_km(order) <= zone);
            tc.verifyTrue(issorted(L.reduction_db(inside), "descend"));
            tc.verifyEqual(L.reduction_db(S.dist_km > zone), zeros(nnz(S.dist_km > zone), 1));
            tc.verifyTrue(all(ismember(L.reduction_db, [0 10 20 30 Inf])));
            tc.verifyEqual(squeeze(sum(L.tier_n, 3)), nnz(L.reduction_db > 0));
        end

        function margins_in_one_pass_equal_one_at_a_time(tc)
            % Step 6 counts several margins in one pass over the draws
            [S, R] = tc.random_site(90, 2, 52, 15);
            all_at_once = aggregate_mitigation_list_rev1(1, S, tc.Key, R, 40, [0 10 20], [0 0.1 0.5]);
            tc.verifySize(all_at_once.reduction_db, [90 3]);
            extra = [0 0.1 0.5];
            for g = 1:3
                one = aggregate_mitigation_list_rev1(1, S, tc.Key, R, 40, [0 10 20], extra(g));
                tc.verifyEqual(all_at_once.reduction_db(:, g), one.reduction_db);
                tc.verifyEqual(all_at_once.tier_n(g, :, :), one.tier_n);
            end
            % More margin never turns fewer towers off. It can change
            % fewer towers in all: see more_margin_until_the_check_passes
            tc.verifyGreaterThanOrEqual(sum(isinf(all_at_once.reduction_db(:, 3))), sum(isinf(all_at_once.reduction_db(:, 1))));
        end

        function several_sets_share_one_list(tc)
            % The list is the longest that any set asks for, tier by tier.
            % Over a range of distances, each set is the longer one somewhere
            [S, R] = tc.random_site(90, 1, 61, 15);
            longer = [false false];
            for zone = 10:5:60
                both = aggregate_mitigation_list_rev1(1, S, tc.Key, R, zone, [0 10], 0);
                a = aggregate_mitigation_list_rev1(1, S, tc.Key(1), R, zone, [0 10], 0);
                b = aggregate_mitigation_list_rev1(1, S, tc.Key(2), R, zone, [0 10], 0);
                tc.verifyEqual(both.tier_n(1, 1, 1), max(a.tier_n(1, 1, 1), b.tier_n(1, 1, 1)), "zone " + zone);
                longer = longer | [a.tier_n(1, 1, 1) > b.tier_n(1, 1, 1), b.tier_n(1, 1, 1) > a.tier_n(1, 1, 1)];
            end
            tc.assertTrue(all(longer), "the two sets never differ both ways: choose another made-up site");
        end

        function count_is_rounded_up(tc)
            % From count to list, as in Part 2: the percentile over the
            % iterations, rounded up, and one more tower. Here the count of
            % each iteration comes straight from the statistic, and the
            % distances are those where its 95th percentile isn't whole
            [S, R] = tc.random_site(90, 1, 61, 15);
            order = mc_turnoff_order_rev1(1, S);
            state = struct(tier_n=zeros(1, 1, 0), tier_factor=zeros(1, 0), a=0, b=0.1);
            fractions = 0;
            for zone = 10:5:60
                need = mc_run_step_rev1(1, S, tc.Key(1), 1, R.mc_size, @mc_tier_count_rev1, {order, zone, R.limit_dbm - R.move_list_margin, state});
                p = prctile(need, 95);
                L = aggregate_mitigation_list_rev1(1, S, tc.Key(1), R, zone, [0 10], 0);
                tc.verifyEqual(L.tier_n(1, 1, 1), min(ceil(p) + (p > 0), nnz(S.dist_km <= zone)), "zone " + zone);
                fractions = fractions + (p ~= round(p));
            end
            tc.assertGreaterThan(fractions, 0, "every percentile is whole: choose another made-up site");
        end

        function bad_reductions_stop(tc)
            S = tc.four();
            R = tc.settings(5);
            for bad = {[10 20], [0 -3], [0 NaN], [0 10 10], zeros(1, 0)}
                tc.verifyError(@() aggregate_mitigation_list_rev1(1, S, tc.Key(1), R, 50, bad{1}, 0), "agg:Part3Inputs");
            end
            tc.verifyError(@() aggregate_mitigation_list_rev1(1, S, tc.Key(1), R, 50, [0 10], -0.1), "agg:Part3Inputs");
        end

        % ---- Check and margin rule (M4, M5, M6, M13)
        function old_count_fails_and_the_new_list_passes(tc)
            % M5 (OLD-1). Limit 12 mW, reductions 0 and 10.
            % The old count treats a tower that it gives 10 dB as off:
            %   off tier: 0.01 to 11.11 mW, none over 12
            %   10 dB tier: 0.1, 1.1, 11.1, 111.1: one over 12, and one
            %   more, so the 2 strongest get 10 dB
            %   in truth: 10 + 1 + 1 + 0.1 = 12.1 mW, over the limit
            % The corrected count: 11.2, 12.1, 21.1, 111.1: three over 12,
            % and one more: all four get 10 dB, 11.11 mW, under the limit
            S = tc.four();
            R = tc.settings(12);
            mw = 10.^(S.fixed_dbm/10);
            old = old_tiers(mw, 12, [10 0]);
            tc.verifyEqual(old.', [10 10 0 0]);
            tc.verifyGreaterThan(sum(mw.*10.^(-old/10)), 12);
            C = aggregate_mitigation_check_rev1(1, S, tc.Key, R, 50, [0 10], false(4, 1));
            tc.verifyEqual(C.status, "mitigated");
            tc.verifyEqual(C.reduction_db.', [10 10 10 10]);
            tc.verifyEqual(C.margin_used_db, 0);
            tc.verifyTrue(all(C.pass));
            tc.verifySize(C.level_dbm, [1 1 2]);                           % antennas, criteria, sets
            tc.verifyEqual(C.level_dbm(:).', 10*log10([11.11 11.11]), AbsTol=1e-9);
            tc.verifyEqual(C.over_limit_db, 10*log10(11.11/12), AbsTol=1e-9);
        end

        function more_margin_until_the_check_passes(tc)
            % M6. Limit 12 mW, and a tower of 1 mW outside the zone, which
            % the list doesn't count and the check does.
            %   margin +0 to +0.2 dB: all four at 10 dB (as above; the list's
            %     limit is 12, 11.73, and 11.46 mW, each under 12.1 and over
            %     11.2). Check: 11.11 + 1 = 12.11 mW. Fails
            %   +0.3 dB: the limit is 11.199 mW, under 11.2, so the count is
            %     4. The same list, and it fails
            %   +0.4 dB: the limit is 10.944 mW, under 11.11: the off tier
            %     now counts 1, and one more, so the 2 strongest go off. The
            %     rest: 0.2 and 1.1 mW, no change. Check: 1 + 0.1 + 1 =
            %     2.1 mW. Passes
            S = tc.four(1, 60);
            R = tc.settings(12);
            C = aggregate_mitigation_check_rev1(1, S, tc.Key, R, 50, [0 10], [true; true; true; false; false]);
            tc.verifyEqual(C.status, "mitigated");
            tc.verifyEqual(C.margin_used_db, 0.4, AbsTol=1e-12);
            tc.verifyEqual(C.reduction_db.', [Inf Inf 0 0 0]);
            tc.verifyEqual(C.level_dbm(:).', 10*log10([2.1 2.1]), AbsTol=1e-9);
            tc.verifyTrue(all(C.pass));
            t = C.tried;
            tc.verifyEqual(t.extra_db(1:5).', [0 0.1 0.2 0.3 0.4], AbsTol=1e-12);
            tc.verifyEqual(all(t.pass(1:5, :), 2).', [false false false false true]);      % 0.1 dB less fails
            tc.verifyEqual(t.over_limit_db(1:4).', repmat(10*log10(12.11/12), 1, 4), AbsTol=1e-9);
            tc.verifyEqual(t.n_off(1:5).', [0 0 0 0 2]);
            tc.verifyEqual(t.n_changed(1:5).', [4 4 4 4 2]);
        end

        function no_margin_is_enough(tc)
            % M6. The outside tower alone is over the limit: 20 mW against
            % 12. No list passes, with any margin up to 2 dB, so the answer
            % is Part 2's list, and the status says so
            S = tc.four(20, 60);
            R = tc.settings(12);
            part2_off = [true; true; true; false; false];
            C = aggregate_mitigation_check_rev1(1, S, tc.Key, R, 50, [0 10], part2_off);
            tc.verifyEqual(C.status, "no_mitigation_found");
            tc.verifyEqual(isinf(C.reduction_db), part2_off);
            tc.verifyEqual(C.reduction_db(~part2_off).', [0 0]);
            tc.verifyTrue(isnan(C.margin_used_db));
            tc.verifyEqual(C.tried.extra_db.', 0:0.1:2, AbsTol=1e-12);
            tc.verifyFalse(any(C.tried.pass, "all"));
            tc.verifyEqual(C.level_dbm(:).', 10*log10([20.1 20.1]), AbsTol=1e-9);          % 0.1 + 20 mW, with Part 2's list
            % A shorter limit on the margin
            C = aggregate_mitigation_check_rev1(1, tc.four(1, 60), tc.Key, R, 50, [0 10], part2_off, {}, max_extra_db=0.3);
            tc.verifyEqual(C.status, "no_mitigation_found");
            tc.verifyEqual(height(C.tried), 4);
        end

        function every_set_has_to_pass(tc)
            % A list that the first set passes with and the second doesn't
            % isn't used: the margin goes on up. Made-up sites are tried
            % until one has such a list
            found = false;
            for seed = 1:40
                [S, R] = tc.random_site(60, 1, 200 + seed, 15);
                part2 = aggregate_turnoff_list_rev1(1, S, tc.Key(1), R, 61);
                C = aggregate_mitigation_check_rev1(1, S, tc.Key, R, 61, [0 10 20], part2.off);
                row = find(C.tried.pass(:, 1) & ~C.tried.pass(:, 2), 1);
                if ~isempty(row) && C.status == "mitigated"
                    tc.verifyGreaterThan(C.margin_used_db, C.tried.extra_db(row));
                    tc.verifyTrue(all(C.pass));
                    found = true;
                    break
                end
            end
            tc.assertTrue(found, "no made-up site has a list that only the first set passes with");
        end

        function part2_list_is_checked_too(tc)
            % The check of Part 2's own list comes back, so the caller can
            % compare it with Part 2's level: 0.1 mW with the 3 strongest off
            S = tc.four();
            C = aggregate_mitigation_check_rev1(1, S, tc.Key, tc.settings(12), 50, [0 10], [true; true; true; false]);
            tc.verifyEqual(C.part2_level_dbm(:).', 10*log10([0.1 0.1]), AbsTol=1e-9);
        end

        function random_draws_pass_and_match_a_separate_sum(tc)
            % M4 and M14, with path loss drawn at random, two antennas, two
            % criteria, and two sets of draws: 0:10:30, 0:3:30, and an
            % uneven list. Every set passes with the final list, and the
            % levels equal a plain sum over the towers. The zone holds every
            % tower (they are within 61 km), as Part 2's zone does when the
            % towers outside it are under the limit
            [S, R] = tc.random_site(150, 2, 71, 18);
            R.percentile = [95 50];
            R.limit_dbm = [R.limit_dbm, R.limit_dbm - 4];
            part2 = aggregate_turnoff_list_rev1(1, S, tc.Key(1), R, 61);
            for m = {0:10:30, 0:3:30, [0 3 10 25]}
                C = aggregate_mitigation_check_rev1(1, S, tc.Key, R, 61, m{1}, part2.off);
                tc.verifyEqual(C.status, "mitigated");
                tc.verifyTrue(all(C.pass));
                tc.verifyTrue(all(ismember(C.reduction_db, [m{1}, Inf])));
                tc.verifySize(C.level_dbm, [2 2 2]);
                factor = 10.^(-C.reduction_db/10);
                for set = 1:2
                    P = mc_received_power_rev1(1, S, tc.Key(set), 2, 1:R.mc_size);
                    agg = 10*log10(squeeze(sum(P.*factor, 1)));            % iterations by antennas
                    P = mc_received_power_rev1(1, S, tc.Key(set), 3, 1:R.mc_size);
                    fresh = 10*log10(squeeze(sum(P.*factor, 1)));          % step 3's own draws (RT-216)
                    for q = 1:2
                        tc.verifyEqual(C.fresh_level_dbm(:, q, set).', prctile(fresh, R.percentile(q), 1), AbsTol=1e-9);
                        tc.verifyEqual(C.level_dbm(:, q, set).', prctile(agg, R.percentile(q), 1), AbsTol=1e-9);
                    end
                end
                tc.verifyLessThanOrEqual(C.level_dbm - reshape(R.limit_dbm, 1, 2), 0);
                tc.verifyEqual(C.over_limit_db, max(C.level_dbm - reshape(R.limit_dbm, 1, 2), [], "all"), AbsTol=1e-12);
                tc.verifySize(C.fresh_level_dbm, [2 2 2]);                 % draws that nothing was chosen on
                tc.verifyTrue(all(isfinite(C.fresh_level_dbm), "all"));
            end
        end

        function margin_is_part_of_the_check(tc)
            % RT-216. The first list gives 11.2 mW against 15 mW
            % (tiers_by_hand): 10*log10(11.2/15) = -1.27 dB. It passes with
            % a margin of 0 and fails with -2
            for margin = [0 -2]
                S = tc.four();
                R = tc.settings(15);
                R.margin = margin;
                C = aggregate_mitigation_check_rev1(1, S, tc.Key, R, 50, [0 10], false(4, 1));
                tc.verifyEqual(C.tried.over_limit_db(1), 10*log10(11.2/15), AbsTol=1e-9);
                tc.verifyEqual(all(C.tried.pass(1, :)), margin == 0);
            end
        end

        function lists_with_other_reductions_never_share_a_chunk(tc)
            % M13 (RT-112). Limit 15 mW. Reductions 0 and 10: the 3
            % strongest at 10 dB, 11.2 mW (tiers_by_hand). Reductions 0 and
            % 20: off tier, none. 20 dB tier:
            %   total(k) = 0.01*111.1 + 0.99*[0.1 1.1 11.1 111.1] = 1.21, 2.2, 12.1, 111.1
            % one over 15, and one more: the 2 strongest at 20 dB, which is
            % 1 + 0.1 + 1 + 0.1 = 2.2 mW. No tower is off in either list, so
            % a chunk named by the towers that are off would be shared, and
            % the second answer would be 11.2 mW
            S = tc.four();
            R = tc.settings(15);
            opts = {{"folder", tc.Tmp, "file_key", "k"}, {"folder", tc.Tmp, "file_key", "k"}};
            a = aggregate_mitigation_check_rev1(1, S, tc.Key, R, 50, [0 10], false(4, 1), opts);
            files_a = string({dir(fullfile(tc.Tmp, "*.mat")).name});
            b = aggregate_mitigation_check_rev1(1, S, tc.Key, R, 50, [0 20], false(4, 1), opts);
            files_b = setdiff(string({dir(fullfile(tc.Tmp, "*.mat")).name}), files_a);
            tc.verifyEqual(a.level_dbm(1), 10*log10(11.2), AbsTol=1e-9);
            tc.verifyEqual(b.level_dbm(1), 10*log10(2.2), AbsTol=1e-9);
            tc.verifyEqual(b.reduction_db.', [20 20 0 0]);
            tc.verifyNotEmpty(files_a);
            tc.verifyNotEmpty(files_b);
            % A second call reads its own chunks, and gives the same answer
            stamp = dir(fullfile(tc.Tmp, files_a(1))).datenum;
            pause(1.1);
            again = aggregate_mitigation_check_rev1(1, S, tc.Key, R, 50, [0 10], false(4, 1), opts);
            tc.verifyEqual(again, a);
            tc.verifyEqual(dir(fullfile(tc.Tmp, files_a(1))).datenum, stamp);
        end
    end
end

% ------------------------------------------------------------------------
function need = every_k(P, S, order, zone, limit_dbm, state)
% The count, by trying every k: the k weakest towers left at factor b, the
% other towers left at factor a, and the towers already in a tier at theirs
[~, j, p] = size(P);
[g, q] = size(limit_dbm);
need = zeros(j, g, p, q);
for a = 1:p
    strongest_first = order(S.dist_km(order(:, a), a) <= zone, a);
    for m = 1:g
        done = reshape(state.tier_n(m, a, :), 1, []);
        factor = repelem(state.tier_factor, done).';
        tiered = strongest_first(1:sum(done));
        left = strongest_first(sum(done) + 1:end);
        for it = 1:j
            fixed = sum(factor.*P(tiered, it, a));
            for k = 1:numel(left)
                total = fixed + state.a*sum(P(left(1:end - k), it, a)) + state.b*sum(P(left(end - k + 1:end), it, a));
                for c = 1:q
                    need(it, m, a, c) = need(it, m, a, c) + (total > 10^(limit_dbm(m, c)/10));
                end
            end
        end
    end
end
end

function red = old_tiers(mw, limit_mw, m)
% The old count (pre_sort_movelist_rev22_miti_clutter_mc_chunks_app), for
% towers strongest first with no randomness: at each reduction, the number
% of the strongest towers to remove so that the rest is under the limit.
% The towers it adds get the previous reduction, but were counted as off
n = numel(mw);
red = zeros(n, 1);
low = 0;
previous = Inf;
for t = 1:numel(m)
    q = mw*10^(-m(t)/10);
    q(1:low) = mw(1:low).*10.^(-red(1:low)/10);
    s = nnz(cumsum(flip(q)) > limit_mw);
    if s > 0
        high = min(s + 1, n);
        if high > low
            red(low + 1:high) = previous;
            low = high;
        end
    end
    previous = m(t);
end
end
