function z = aggregate_zone_sets_rev2(app, zone_km, step_km, top_km, lists_at, check)
%AGGREGATE_ZONE_SETS_REV2 One zone and one turnoff list from the zones of several sets of draws.
%   z = AGGREGATE_ZONE_SETS_REV2(app, zone_km, step_km, top_km, lists_at, check)
%   zone_km holds the zone that each of M sets found by itself
%   (aggregate_zone_search_rev2), NaN where the set isn't protected at the
%   longest distance, top_km.
%     1. Start at the largest zone. Any NaN: the site isn't protected.
%     2. The list is every tower that any set asks for at that distance.
%        For one antenna, every set's list is the start of the same order,
%        so this is the longest list. Several antennas: the longest list of
%        each, joined.
%     3. Every set has to pass with that one list. When one fails, because
%        its curve goes up and down, try step_km farther out, as far as
%        top_km.
%   off = lists_at(d) returns N towers by any number of lists at distance d.
%   [pass, level] = check(off, d) returns 1-by-M, true where the set passes
%   with the towers in off (N-by-1) turned off, and the levels to keep.
%
%   z is a struct:
%     status      "protected", "no_zone_needed" (0 km), or "not_protected"
%     zone_km     NaN when not protected
%     moved_km    how far step 3 moved the zone out, 0 as a rule
%     off         N-by-1: the list at zone_km. Empty when not protected
%     level       level from check at zone_km
%     tried_km, tried_pass   the distances checked, in order, and T-by-M
%                 whether each set passed
%     tried_level the level at each, as a cell
%
%   Rev2 checks its inputs and gives the same results as
%   aggregate_zone_sets_rev1. With a zone past top_km, rev1
%   returns top_km, which is closer in than the set's own zone.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app %#ok<INUSA> app keeps the shared call signature
    zone_km (1, :) double {mustBeNonempty, mustBeNonnegativeOrNan}     % km. NaN: the set isn't protected
    step_km (1, 1) double {mustBePositive, mustBeFinite}               % km
    top_km (1, 1) double {mustBeFinite, mustReach(top_km, zone_km)}    % km
    lists_at (1, 1) function_handle
    check (1, 1) function_handle
end
z = struct(status="not_protected", zone_km=NaN, moved_km=0, off=false(0, 1), level=[], ...
    tried_km=zeros(0, 1), tried_pass=false(0, numel(zone_km)));
z.tried_level = cell(0, 1);
if any(isnan(zone_km))
    return
end
% ASSUMPTION: the largest zone of the sets of draws is a cautious choice. It isn't a confidence bound
first = max(zone_km);
for d = unique([first:step_km:top_km, top_km])
    off = any(lists_at(d), 2);
    [pass, level] = check(off, d);
    z.tried_km(end + 1, 1) = d;
    z.tried_pass(end + 1, :) = pass;
    z.tried_level{end + 1, 1} = level;
    if all(pass)
        z.status = "protected";
        if d == 0
            z.status = "no_zone_needed";
        end
        z.zone_km = d;
        z.moved_km = d - first;
        z.off = off;
        z.level = level;
        return
    end
end
end

% ------------------------------------------------------------------------
function mustBeNonnegativeOrNan(x)
mustBeNonnegative(x(~isnan(x)))
end

function mustReach(top_km, zone_km)
if any(zone_km > top_km)
    error("agg:ZoneSets", "A set's zone, %g km, is past the longest distance, %g km.", max(zone_km), top_km);
end
end
