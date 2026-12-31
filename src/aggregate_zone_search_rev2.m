function z = aggregate_zone_search_rev2(app, passes, sim_radius_km, step_km, look_ahead, early_km)
%AGGREGATE_ZONE_SEARCH_REV2 Binary search for the zone distance.
%   z = AGGREGATE_ZONE_SEARCH_REV2(app, passes, sim_radius_km, step_km)
%   calls passes(distances), which returns true or false for each, and
%   searches as the old Part 2 does (part2_neigh_calc_rev19_mc_chunk_pop and
%   calc_next_search_dist): the longest distance, then 0 km, then the middle
%   of the bracket, rounded to a whole kilometer, until the bracket is
%   step_km (min_binaray_spacing) wide or less. The longest distance is the
%   largest multiple of step_km up to sim_radius_km, a power of 2.
%   z is a struct:
%     zone_km      the shortest distance tried that passes; 0 when 0 km
%                  passes; NaN when the longest distance fails
%     status       "protected", "no_zone_needed", or "not_protected"
%     visited_km   the distances the search visits, in order
%     rounds       how many times it called passes
%   The old code gave a distance even when the longest one failed, and 1 km
%   when 0 km passed. This one doesn't.
%   If the result goes up and down near the limit, the search can stop at
%   any one of the crossings. The full curve shows them all
%   (tf_full_curve in part2_aggregate_site_rev1).
%
%   look_ahead (default 1) is how many levels of the search one call to
%   passes covers: 3 asks for the 7 distances the next three levels might
%   need. It changes the number of calls, and nothing else in z, as long as
%   the answer for a distance doesn't depend on the others in the call.
%
%   early_km (default none) lists distances to add to the first call: a
%   good guess of the ones the search needs saves calls. The same promise
%   holds. A distance above the longest one is left out.
%
%   Errors: agg:Search.
%
%   Rev2 checks its inputs and gives the same results as
%   aggregate_zone_search_rev1. With a sim_radius_km of Inf, the
%   search in rev1 doesn't end.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app %#ok<INUSA> app keeps the shared call signature
    passes (1, 1) function_handle
    sim_radius_km (1, 1) double {mustBePositive, mustBeFinite}         % km
    step_km (1, 1) double
    look_ahead (1, 1) double {mustBeInteger, mustBePositive} = 1
    early_km (:, 1) double {mustBeNonNan, mustBeNonnegative} = zeros(0, 1)      % km
end
top = floor(sim_radius_km/step_km)*step_km;
if log2(sim_radius_km) ~= round(log2(sim_radius_km)) || sim_radius_km < 1
    error("agg:Search", "sim_radius_km must be a power of 2 (it is %g).", sim_radius_km);
elseif ~(step_km >= 1 && step_km == round(step_km) && top > 0)
    error("agg:Search", "min_binaray_spacing must be a whole number of km from 1 to sim_radius_km (it is %g).", step_km);
end
known = zeros(0, 2);                           % distance, pass
z = struct(zone_km=NaN, status="not_protected", visited_km=[top; 0], rounds=0);
look_up([0; top; middles(0, top, step_km, look_ahead - 1); early_km(early_km <= top)]);
if ~result(top)
    return
elseif result(0)
    z.zone_km = 0;
    z.status = "no_zone_needed";
    return
end
low = 0;
high = top;
% ASSUMPTION: the distances have one crossing from fail to pass. low fails and high passes at every turn.
% With several crossings, the search ends at any one of them
while high - low > step_km
    middle = round((low + high)/2);
    if ~ismember(middle, known(:, 1))
        look_up(middles(low, high, step_km, look_ahead));
    end
    z.visited_km(end + 1, 1) = middle;
    if result(middle)
        high = middle;
    else
        low = middle;
    end
end
z.zone_km = high;
z.status = "protected";

    function look_up(d)
        % Ask passes about the distances that aren't known yet, in one call
        d = setdiff(d, known(:, 1));             % sorted, each once
        d = d(:);
        p = passes(d);
        if numel(p) ~= numel(d)
            error("agg:Search", "passes must return one value per distance.");
        end
        known = [known; d, double(p(:))];
        z.rounds = z.rounds + 1;
    end

    function tf = result(d)
        % The known answer for distance d (km)
        tf = known(known(:, 1) == d, 2) == 1;
    end
end

function d = middles(low, high, step_km, levels)
% Every distance the search might visit in its next levels
d = zeros(0, 1);
if levels > 0 && high - low > step_km
    m = round((low + high)/2);
    d = [m; middles(low, m, step_km, levels - 1); middles(m, high, step_km, levels - 1)];
end
end
