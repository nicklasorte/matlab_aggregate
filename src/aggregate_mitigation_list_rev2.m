function L = aggregate_mitigation_list_rev2(app, S, key, R, zone_km, reductions_db, extra_db, run_options)
%AGGREGATE_MITIGATION_LIST_REV2 The mitigation tier of each tower inside Part 2's zone.
%   L = AGGREGATE_MITIGATION_LIST_REV2(app, S, key, R, zone_km,
%       reductions_db, extra_db) runs steps 1 to 4 of Part 3's method
%   with Monte Carlo step 1's draws, the
%   ones Part 2 builds its turnoff list with.
%     S, R           from mc_site_tables_rev1
%     key            1-by-M, from mc_draw_key_rev2: the sets of draws
%     zone_km        Part 2's distance. Only towers inside it change
%     reductions_db  the EIRP reductions to use, in dB, in any order. They
%                    must hold 0, with no value twice. Any values work:
%                    0:10:30, 0:3:30, or an uneven list
%     extra_db       1-by-G: margins added to R.move_list_margin. Each one
%                    gets its own list, and they are counted in one pass
%                    over the draws (default 0)
%     run_options    1-by-M cell: for each set, name-value options for
%                    mc_run_step_rev2 (folder, file_key, workers,
%                    num_chunks). They change no result
%   L is a struct:
%     reductions_db  the reductions, largest first (T-by-1, ending in 0)
%     tier_db        1-by-T: the reduction of each tier that towers are
%                    counted into: Inf (off), then every reduction above 0
%     extra_db       as given
%     tier_n         G by A antennas by T: towers that each antenna puts in
%                    each tier
%     reduction_db   N towers by G: Inf for off, 0 for no change
%
%   Rule, for each antenna
%     1. Off tier. Every tower inside gets the largest reduction. Count the
%        towers that still have to go off.
%     2. Each next tier. Towers in a tier keep it. Every other tower gets
%        the next smaller reduction. Count how many of them need the
%        previous one. The count uses their reduced power, not zero
%        (mc_tier_count_rev2).
%     3. From count to list, as in Part 2: the percentile over the
%        iterations, rounded up, the largest over the criteria and over
%        the sets of draws, and one more tower when the count is above 0
%        and there is one. All sets share one list, and it is fixed before
%        the next tier is counted.
%   A tower keeps the largest reduction that any antenna gives it.
%   With reductions of 0 only, this is Part 2's turnoff list.
%
%   Errors: agg:Part3Inputs (the reductions, or a margin under 0).
%
%   Library: mc_turnoff_order_rev2, mc_run_step_rev2, mc_tier_count_rev2,
%   stable_hash_rev1 (matlab_single_entry). Built-ins: prctile, repelem.
%
%   Rev2 checks its inputs and gives the same results as
%   aggregate_mitigation_list_rev1. With a zone_km that isn't a number,
%   rev1 gives a list with no towers.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app
    S (1, 1) struct {must_be_site_tables_rev1}
    key (1, :) struct {must_be_draw_key_rev1}
    R (1, 1) struct {must_be_run_values_rev1(R, ["mc_size", "limit_dbm", "percentile", "move_list_margin"])}
    zone_km (1, 1) double {mustBeNonNan, mustBeNonnegative}            % km
    reductions_db (1, :) double
    extra_db (1, :) double = 0
    run_options (1, :) cell {mustMatchSets(run_options, key)} = {}
end
m = sort(reductions_db, "descend");
if isempty(m) || any(~isfinite(m)) || any(m < 0) || m(end) ~= 0 || numel(unique(m)) < numel(m)
    error("agg:Part3Inputs", "The reductions (mitigation_dB) must be numbers of 0 dB or more that hold 0, each once. They are: %s.", strjoin(compose("%g", reductions_db), " "));
elseif isempty(extra_db) || any(~isfinite(extra_db)) || any(extra_db < 0)
    error("agg:Part3Inputs", "A margin to add must be a number, 0 or more.");
end
if isempty(run_options)
    run_options = repmat({{}}, 1, numel(key));
end
[n, p] = size(S.dist_km);
num_t = numel(m);
num_g = numel(extra_db);
num_q = numel(R.limit_dbm);
order = mc_turnoff_order_rev2(app, S);
inside = S.dist_km <= zone_km;
% EQ: limit of the list (dBm) = limit - move_list_margin - added margin (dB)
limit = reshape(R.limit_dbm, 1, num_q) - R.move_list_margin - extra_db(:);      % G by Q
tier_db = [Inf, m(1:end - 1)];
% EQ: power factor = 10^(-reduction/10)
factor = 10.^(-tier_db/10);                        % 0 for off
tier_n = zeros(num_g, p, 0);
for t = 1:num_t
    left = sum(inside, 1) - sum(tier_n, 3);        % G by A: towers not in a tier yet
    k = zeros(num_g, p);
    if any(left > 0, "all")
        state = struct(tier_n=tier_n, tier_factor=factor(1:t - 1), a=factor(t), b=10^(-m(t)/10));
        name = "tier" + t + "_" + stable_hash_rev1({zone_km, limit, state});
        for s = 1:numel(key)
            need = mc_run_step_rev2(app, S, key(s), 1, R.mc_size, @mc_tier_count_rev2, {order, zone_km, limit, state}, ...
                run_options{s}{:}, name=name);
            for q = 1:num_q
                % OUTPUT: the largest percentile of the count over the criteria and the sets of draws, rounded up
                k = max(k, reshape(ceil(prctile(need(:, :, :, q), R.percentile(q), 1)), num_g, p));
            end
        end
    end
    tier_n(:, :, t) = min(k + (k > 0), left);      % one more tower when the count is above 0 and there is one
end

reduction = zeros(n, num_g);
for a = 1:p
    rows = order(inside(order(:, a), a), a);       % inside this antenna's distance, strongest first
    for g = 1:num_g
        count = reshape(tier_n(g, a, :), 1, []);
        own = [repelem(tier_db, count).'; zeros(numel(rows) - sum(count), 1)];
        reduction(rows, g) = max(reduction(rows, g), own);
    end
end
L = struct(reductions_db=m(:), tier_db=tier_db, extra_db=extra_db, tier_n=tier_n, reduction_db=reduction);
end

% ------------------------------------------------------------------------
function mustMatchSets(run_options, key)
if ~isempty(run_options) && numel(run_options) ~= numel(key)
    error("agg:Part3Inputs", "There are %d run_options and %d sets of draws.", numel(run_options), numel(key));
end
end
