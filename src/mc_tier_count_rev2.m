function need = mc_tier_count_rev2(app, P, S, order, zone_km, limit_dbm, state)
%MC_TIER_COUNT_REV2 How many more towers each iteration needs in the previous mitigation tier.
%   need = MC_TIER_COUNT_REV2(app, P, S, order, zone_km, limit_dbm, state)
%   is Part 3's count for one tier. It returns J iterations by G margins by
%   A antennas by Q criteria. P is from mc_received_power_rev2 and order
%   from mc_turnoff_order_rev2. limit_dbm is G-by-Q: the limit of each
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
%   mc_turnoff_count_rev2, to the last bit.
%
%   One cumsum for each antenna serves every margin: the towers left are
%   always the weakest ones, so their running sum is the start of the
%   running sum over all towers inside, and fixed is a difference of two of
%   its rows for each tier.
%
%   Built-ins: cumsum. See mc_turnoff_count_rev2 for why sum isn't used on
%   the powers.
%
%   Rev2 checks its inputs and gives the same results as
%   mc_tier_count_rev1. With a power, distance, or limit
%   that isn't a number, rev1 counts too few towers and gives no error.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app %#ok<INUSA> app keeps the shared call signature
    P (:, :, :) double {mustBeNonNan}                                  % mW
    S (1, 1) struct
    order (:, :) double {mustOrderTowers(order, S, P)}
    zone_km (1, 1) double {mustBeNonNan, mustBeNonnegative}            % km
    limit_dbm (:, :) double {mustBeNonNan}                             % dBm
    state (1, 1) struct {mustBeTierState(state, order, limit_dbm)}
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

% ------------------------------------------------------------------------
function mustOrderTowers(order, S, P)
n = size(P, 1);
if ~isfield(S, "dist_km") || size(S.dist_km, 1) ~= n || size(S.dist_km, 2) < size(order, 2) || size(P, 3) < size(order, 2)
    error("agg:Towers", "P, order, and S.dist_km don't have the same towers and antennas.");
elseif any(isnan(S.dist_km), "all")
    error("agg:Towers", "A distance in S.dist_km isn't a number.");
elseif ~isequal(sort(order, 1), repmat((1:n).', 1, size(order, 2)))
    error("agg:Towers", "Each column of order must hold every tower, 1 to %d, once.", n);
end
end

function mustBeTierState(state, order, limit_dbm)
if ~all(isfield(state, ["tier_n", "tier_factor", "a", "b"]))
    error("agg:TierState", "state needs tier_n, tier_factor, a, and b.");
end
n = state.tier_n;
f = [state.tier_factor(:); state.a(:); state.b(:)];
if ~isequal(size(n, 1:3), [size(limit_dbm, 1), size(order, 2), numel(state.tier_factor)]) || any(n < 0 | n ~= round(n), "all")
    error("agg:TierState", "tier_n must hold a whole number for each margin, antenna, and tier.");
elseif ~isscalar(state.a) || ~isscalar(state.b) || ~all(f >= 0 & f <= 1)
    error("agg:TierState", "a, b, and each tier_factor must be a power factor from 0 to 1.");
end
end
