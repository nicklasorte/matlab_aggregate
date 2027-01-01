function tests = test_draw_percent_rev1
% move_list_reliability and agg_check_reliability: the percentages that the
% turnoff list and the aggregate check draw. Made-up sites (mc_test_site_rev1).
tests = functiontests(localfunctions);
end

function setupOnce(t)
t.applyFixture(matlab.unittest.fixtures.PathFixture(fileparts(mfilename("fullpath"))));
p = agg_test_case_rev1("paths");
t.assumeNotEmpty(p, "matlab_single_entry not found");
for f = p
    t.applyFixture(matlab.unittest.fixtures.PathFixture(f));
end
t.TestData.S = mc_test_site_rev1(40, 2, 7);        % reliability is 1, 10, 50, 90, 99
t.TestData.key = struct(site_label="K1", seed=12345, stream_base=16);
end

function test_whole_list_changes_nothing(t)
S = t.TestData.S;
W = S;
W.draw_percent = [1 99; 1 99];
for step = 1:3
    t.verifyEqual(mc_received_power_rev2(1, W, t.TestData.key, step, 1:50), mc_received_power_rev1(1, S, t.TestData.key, step, 1:50));
end
t.verifyEqual(mc_turnoff_order_rev2(1, W), mc_turnoff_order_rev1(1, S));
end

function test_fifty_reads_the_50_row(t)
% By hand: power (mW) = 10^((fixed - loss at 50% - clutter at 50%)/10), the same in every iteration
S = t.TestData.S;
S.draw_percent = [50 50; 50 50];
want = 10.^((S.fixed_dbm - squeeze(S.loss_db(3, :, :)) - squeeze(S.clutter_db(3, :, :)))/10);
for step = 1:3
    P = mc_received_power_rev2(1, S, t.TestData.key, step, 1:4);
    for j = 1:4
        t.verifyEqual(squeeze(P(:, j, :)), want, RelTol=1e-12);
    end
end
end

function test_each_step_has_its_own_list(t)
% The list at 50% and the check over the whole list
S = t.TestData.S;
W = S;
W.draw_percent = [50 50; 1 99];
a = mc_received_power_rev2(1, W, t.TestData.key, 1, 1:20);
t.verifyEqual(max(range(a, 2), [], "all"), 0);
t.verifyEqual(mc_received_power_rev2(1, W, t.TestData.key, 2, 1:20), mc_received_power_rev1(1, S, t.TestData.key, 2, 1:20));
end

function test_rebuilt_draw_is_inside(t)
S = t.TestData.S;
S.draw_percent = [10 50; 90 90];
r = mc_rebuild_draw_rev1(1, S, t.TestData.key, 1, S.id(5), 3);
t.verifyGreaterThanOrEqual([r.loss_percent, r.clutter_percent], 10);
t.verifyLessThanOrEqual([r.loss_percent, r.clutter_percent], 50);
r = mc_rebuild_draw_rev1(1, S, t.TestData.key, 2, S.id(5), 3);
t.verifyEqual([r.loss_percent, r.clutter_percent], [90 90]);
end

function test_bad_ends_stop(t)
S = t.TestData.S;
for x = {[50 10; 1 99], [0.5 50; 1 99], [NaN 50; 1 99]}
    S.draw_percent = x{1};
    t.verifyError(@() draw_ends_rev1(S, 1), "agg:SiteTables");
end
end
