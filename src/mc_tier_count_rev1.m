function need = mc_tier_count_rev1(app, P, S, order, zone_km, limit_dbm, state)
%MC_TIER_COUNT_REV1 How many more towers each iteration needs in the previous mitigation tier.
%   need = MC_TIER_COUNT_REV1(app, P, S, order, zone_km, limit_dbm, state)
%   is Part 3's count for one tier. It returns J iterations by G margins by
%   A antennas by Q criteria. P is from mc_received_power_rev1 and order
%   from mc_turnoff_order_rev1. limit_dbm is G-by-Q: the limit of each
%   margin and criterion.
%
%   For one antenna and one margin, with only the towers inside zone_km:
%     - the towers already in a tier keep their reduction. state.tier_n
%       (G by A by B) says how many are in each of the B tiers decided so
%       far, strongest first, and state.tier_factor (1-by-B) is each tier's
%       power factor: 0 for off, 10^(-dB/10) for a reduction
%     - every other tower gets the current reduction, factor state.b
%     - need is how many of those, strongest first, have to get the
%       previous, larger reduction, factor state.a, to meet the limit
%   With the towers that are left sorted weakest first, p their power with
%   no reduction, and fixed the power of the towers already in a tier:
%     total(k) = fixed + a*sum(p) + (b - a)*(sum of p over the k weakest)
%     need     = number of k with total(k) > limit
%   The total is the aggregate when the k weakest get the current reduction
%   and the others the previous one. It rises with k, so it is over the
%   limit exactly as many times as there are towers that need the previous
%   reduction. A tower that is only reduced still adds its power: the old
%   count treated it as off.
%   For the off tier, a is 0 and nothing is fixed, and with b = 1 this is
%   mc_turnoff_count_rev1, to the last bit.
%
%   One cumsum for each antenna serves every margin: the towers left are
%   always the weakest ones, so their running sum is the start of the
%   running sum over all towers inside, and fixed is a difference of two of
%   its rows for each tier.
%
%   Built-ins: cumsum. See mc_turnoff_count_rev1 for why sum isn't used on
%   the powers.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app %#ok<INUSA> app keeps the shared call signature
    P (:, :, :) double
    S (1, 1) struct {must_have_fields_rev1(S, "dist_km")}
    order (:, :) double {must_match_rows_rev1(order, P)}
    zone_km (1, 1) double {mustBeNonnegative}
    limit_dbm (:, :) double {mustBeNonNan}
    state (1, 1) struct {must_have_fields_rev1(state, ["tier_n", "tier_factor", "a", "b"])}
end
limit_mw = 10.^(limit_dbm/10);
[num_g, num_q] = size(limit_mw);
num_j = size(P, 2);
need = zeros(num_j, num_g, size(order, 2), num_q);
for a = 1:size(order, 2)
    weakest_first = flip(order(:, a));
    weakest_first = weakest_first(S.dist_km(weakest_first, a) <= zone_km);
    n = numel(weakest_first);
    if n == 0
        continue
    end
    total_from_weakest = cumsum(P(weakest_first, :, a), 1);          % n by J
    for g = 1:num_g
        done = reshape(state.tier_n(g, a, :), 1, []);               % towers in each tier so far, strongest tier first
        left = n - sum(done);
        if left == 0
            continue
        end
        fixed = zeros(1, num_j);
        top = n - [0, cumsum(done(1:end - 1))];                     % each tier's rows are bottom + 1 to top
        bottom = n - cumsum(done);
        for b = find(done > 0 & state.tier_factor > 0)
            fixed = fixed + state.tier_factor(b)*(total_from_weakest(top(b), :) - total_from_weakest(bottom(b), :));
        end
        % EQ: total(k) = fixed + a*sum(p) + (b - a)*(sum of p over the k weakest), all in mW
        base = fixed + state.a*total_from_weakest(left, :);
        total = base + (state.b - state.a)*total_from_weakest(1:left, :);
        for q = 1:num_q
            need(:, g, a, q) = sum(total > limit_mw(g, q), 1);       % whole numbers: sum is exact
        end
    end
end
end
