function C = aggregate_mitigation_check_rev2(app, S, key, R, zone_km, reductions_db, part2_off, run_options, opts)
%AGGREGATE_MITIGATION_CHECK_REV2 Check Part 3's list with every tower at its new EIRP, and add list margin until it passes.
%   C = AGGREGATE_MITIGATION_CHECK_REV2(app, S, key, R, zone_km,
%       reductions_db, part2_off) runs steps 5 and 6 of Part 3's method.
%     5. The aggregate of every tower, inside and outside the zone, at its
%        new EIRP, with Monte Carlo step 2's draws, the ones of Part 2's
%        check, for every set of draws (mc_tier_power_rev2).
%     6. When a set is over its limit, the tiers are built again with a
%        larger list margin, step_db at a time, and the first list that
%        every set passes with is used. When max_extra_db more isn't
%        enough, the answer is Part 2's own list.
%   The list and the check use different draws, and Part 2's distance is
%   the shortest that passes, so a first list that is a little over its
%   limit is normal.
%   Inputs are those of aggregate_mitigation_list_rev2, and
%     part2_off   N-by-1, true where Part 2 turns the tower off
%   C is a struct:
%     status          "mitigated", or "no_mitigation_found" (Part 2's list)
%     reduction_db    N-by-1: Inf for off, 0 for no change
%     margin_used_db  the margin added to R.move_list_margin. NaN with
%                     Part 2's list
%     tier_n          A antennas by T tiers, for the list used. Zeros with
%                     Part 2's list
%     tier_db, reductions_db   as in aggregate_mitigation_list_rev2
%     level_dbm       A by Q criteria by M sets: the percentile of the
%                     aggregate with the list used
%     pass            1-by-M: the set is at or under every limit plus margin
%     over_limit_db   the worst level less its limit. Under 0 is under the
%                     limit. It leaves R.margin out
%     tried           table, one row for each margin tried: extra_db,
%                     n_off, n_changed, pass (1-by-M), over_limit_db
%     part2_level_dbm the same check of Part 2's list, to compare with
%                     Part 2's own level
%     fresh_level_dbm, fresh_over_limit_db   the list used, with step 3's
%                     draws, which nothing was chosen on. For information:
%                     after step 6 the check's draws have been used to
%                     choose the list
%
%   Margins are counted a few at a time, so most sites need one pass: 0 dB
%   first, then per_round margins in each pass.
%
%   Name-value options
%     step_db       0.1 (decision D3 of the plan)
%     max_extra_db  2
%     per_round     5. It changes the run time, and no result
%
%   Errors: agg:Part3 (an aggregate that isn't a number), agg:Part3Inputs.
%
%   Library: aggregate_mitigation_list_rev2, mc_run_step_rev2,
%   mc_tier_power_rev2, stable_hash_rev1 (matlab_single_entry).
%   Built-ins: prctile, unique.
%
%   Rev2 checks its inputs and gives the same results as
%   aggregate_mitigation_check_rev1. With a zone_km that isn't a number,
%   rev1 gives a list with no towers.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app
    S (1, 1) struct {must_be_site_tables_rev1}
    key (1, :) struct {must_be_draw_key_rev1}
    R (1, 1) struct {must_be_run_values_rev1(R, ["mc_size", "limit_dbm", "percentile", "margin", "move_list_margin"])}
    zone_km (1, 1) double {mustBeNonNan, mustBeNonnegative}            % km
    reductions_db (1, :) double
    part2_off (:, 1) logical
    run_options (1, :) cell {mustMatchSets(run_options, key)} = {}
    opts.step_db (1, 1) double {mustBePositive, mustBeFinite} = 0.1
    opts.max_extra_db (1, 1) double {mustBeNonnegative, mustBeFinite} = 2
    opts.per_round (1, 1) double {mustBeInteger, mustBePositive} = 5
end
[n, p] = size(S.dist_km);
if numel(part2_off) ~= n
    error("agg:Part3Inputs", "Part 2's list has %d towers, and the site has %d.", numel(part2_off), n);
end
if isempty(run_options)
    run_options = repmat({{}}, 1, numel(key));
end
num_q = numel(R.limit_dbm);
num_m = numel(key);
% Margins to try: 0, step_db, 2*step_db, and so on, up to max_extra_db (dB). The 1e-9 keeps the last one
% when the division comes out just under a whole number
extra = (0:floor(opts.max_extra_db/opts.step_db + 1e-9))*opts.step_db;
rounds = [{1}, mat2cell(2:numel(extra), 1, diff(unique([0:opts.per_round:numel(extra) - 1, numel(extra) - 1])))];
part2_list = zeros(n, 1);
part2_list(part2_off) = Inf;

tried = table(Size=[0 5], VariableTypes=["double", "double", "double", "cell", "double"], ...
    VariableNames=["extra_db", "n_off", "n_changed", "pass", "over_limit_db"]);
chosen = [];
for r = 1:numel(rounds)
    if isempty(rounds{r})
        continue
    end
    L = aggregate_mitigation_list_rev2(app, S, key, R, zone_km, reductions_db, extra(rounds{r}), run_options);
    [lists, ~, list_of] = unique(L.reduction_db.', "rows", "stable");      % margins often give the same list
    lists = lists.';
    if r == 1
        lists = [lists, part2_list]; %#ok<AGROW> once
    end
    [level, pass] = check(lists, 2);
    if r == 1
        part2_level = reshape(level(end, :, :, :), p, num_q, num_m);
    end
    for g = 1:numel(rounds{r})
        d = list_of(g);
        tried(end + 1, :) = {L.extra_db(g), nnz(isinf(L.reduction_db(:, g))), nnz(L.reduction_db(:, g) > 0), {pass(d, :)}, over(level(d, :, :, :))}; %#ok<AGROW> at most 21 rows
        if isempty(chosen) && all(pass(d, :))
            chosen = struct(status="mitigated", reduction_db=L.reduction_db(:, g), margin_used_db=L.extra_db(g), ...
                tier_n=reshape(L.tier_n(g, :, :), p, []), level_dbm=reshape(level(d, :, :, :), p, num_q, num_m), pass=pass(d, :));
        end
    end
    if ~isempty(chosen)
        break
    end
end
tried.pass = vertcat(tried.pass{:});
if isempty(chosen)                                 % Part 2's own list
    [level, pass] = check(part2_list, 2);
    chosen = struct(status="no_mitigation_found", reduction_db=part2_list, margin_used_db=NaN, ...
        tier_n=zeros(p, numel(L.tier_db)), level_dbm=reshape(level, p, num_q, num_m), pass=pass);
end
C = chosen;
C.tier_db = L.tier_db;
C.reductions_db = L.reductions_db;
C.over_limit_db = over(reshape(C.level_dbm, 1, p, num_q, num_m));
C.tried = tried;
C.part2_level_dbm = part2_level;
% RANDOM: step 3's draws. Neither the list nor the check has used them
fresh = check(C.reduction_db, 3);
C.fresh_level_dbm = reshape(fresh, p, num_q, num_m);
C.fresh_over_limit_db = over(fresh);

    function [level, pass] = check(reduction, step)
        % Each list (a column of reductions) with every set of draws: level
        % is D lists by A by Q by M, and pass is D by M
        % EQ: power factor = 10^(-reduction/10)
        factor = 10.^(-reduction/10);              % 0 for off
        num_d = width(factor);
        level = zeros(num_d, p, num_q, num_m);
        for m = 1:num_m
            agg = mc_run_step_rev2(app, S, key(m), step, R.mc_size, @mc_tier_power_rev2, {factor}, run_options{m}{:}, ...
                name="tierpower" + step + "_" + stable_hash_rev1(factor));
            for q = 1:num_q
                level(:, :, q, m) = reshape(prctile(agg, R.percentile(q), 1), num_d, p);
            end
        end
        if any(isnan(level), "all")
            error("agg:Part3", "An aggregate isn't a number.");
        end
        pass = reshape(all(level <= reshape(R.limit_dbm, 1, 1, num_q) + R.margin, [2 3]), num_d, num_m);
    end

    function db = over(level)
        % level is lists by A by Q by M
        db = max(level - reshape(R.limit_dbm, 1, 1, num_q), [], "all");
    end
end

% ------------------------------------------------------------------------
function mustMatchSets(run_options, key)
if ~isempty(run_options) && numel(run_options) ~= numel(key)
    error("agg:Part3Inputs", "There are %d run_options and %d sets of draws.", numel(run_options), numel(key));
end
end
