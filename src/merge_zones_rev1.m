function t = merge_zones_rev1(app, aggregate, single)
%MERGE_ZONES_REV1 The union of the aggregate and single-entry zones of each site.
%   t = MERGE_ZONES_REV1(app, aggregate, single) takes the tables of
%   aggregate_zone_table_rev1 and zone_table_single_rev1, and returns the
%   first one with each zone replaced by the union (2026-12-29). So
%   part4_population_rev1 counts it as it counts any zone table.
%   What the union protects. For the towers in the aggregate's file, turning
%   off more of them can only lower the total, so the receiver stays
%   protected. A tower that isn't in the file is another thing: single entry
%   is at one ITM time percentage, on a grid. At 50%, a tower just outside
%   the zone can exceed the limit up to about half of the time (RT-311).
%
%   Which single-entry zone goes with which aggregate zone. A single-entry
%   zone at M dB holds the places that still exceed the limit AFTER M dB:
%     part2 rows           0 dB
%     "levels" rows, M dB  M dB. The row holds the towers that have to turn
%                          off when M dB is all they can do
%                          (mitigation_levels_rev1)
%     part3 rows, M dB     the next smaller reduction. The row holds the
%                          towers that get M dB or more, so a place that
%                          still exceeds after the step below is in it
%     part3 rows, off      the largest reduction
%
%   A site whose aggregate needs no zone has no part3 rows. When other sites
%   have them, it gets its own, with single entry's zones alone.
%
%   Status, first rule that applies:
%     a site with no result in one of the two, or with single-entry zones
%       that are older than their inputs: one row, "incomplete", not in
%       the totals. note names which one
%     not protected at the longest distance, or either zone past 90% of its
%       search radius: "radius_too_short", the union as a lower bound, not
%       in the totals
%     either one has a zone: "protected"
%     neither has one: "no_zone_needed"
%
%   The aggregate table can have a radius_km column, its own search radius.
%   Without it, the aggregate's radius is taken to be single entry's.
%
%   Added columns
%     aggregate_km, single_km   the two distances. distance_km is the larger
%     set_by      "aggregate" (single entry adds no area), "single_entry"
%                 (the aggregate adds none), "both", or "" without a zone
%   n_towers is still the aggregate's count: the real towers in the part that
%   only single entry adds aren't counted.
%
%   A zone's edges are straight in latitude and longitude, as in the
%   population count. Errors: agg:Merge (a site that one table doesn't have,
%   lists of reductions that differ, or a zone that crosses 180 degrees).
%
%   Built-ins: polyshape, union, subtract, area, boundary.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app %#ok<INUSA> app keeps the shared call signature
    aggregate table {must_have_columns_rev1(aggregate, ["data_label1", "source", "mitigation", "mitigation_db", "shape", "status", "in_total", "distance_km", "n_towers", "polygon", "note"])}
    single table {must_have_columns_rev1(single, ["data_label1", "mitigation_db", "status", "distance_km", "radius_km", "polygon"])}
end
lost = setdiff(unique(aggregate.data_label1), unique(single.data_label1));
if ~isempty(lost)
    error("agg:Merge", "Single entry doesn't have %s.", strjoin(lost, ", "));
end
w = warning("off", "MATLAB:polyshape:repairedBySimplify");
restore = onCleanup(@() warning(w));
part = cell(0, 1);
with_steps = any(aggregate.source == "part3");
for site = unique(aggregate.data_label1, "stable").'
    A = aggregate(aggregate.data_label1 == site, :);
    S = single(single.data_label1 == site, :);
    n = height(A);
    A.aggregate_km = A.distance_km;
    A.single_km = NaN(n, 1);
    A.set_by = strings(n, 1);
    no_a = any(A.shape == "none");
    no_s = any(ismember(S.status, ["no_result", "out_of_date"]));
    if no_a || no_s
        A = A(1, :);
        missing = ["the aggregate", "single entry"];
        if any(S.status == "out_of_date")
            missing(2) = "single entry (its zones are older than its inputs: run it again)";
        end
        A.note = "no result: " + strjoin(missing([no_a, no_s]), " and ");
        [A.mitigation, A.shape, A.status] = deal("none", "none", "incomplete");
        [A.in_total, A.mitigation_db, A.distance_km, A.aggregate_km, A.n_towers] = deal(false, NaN, NaN, NaN, NaN);
        A.polygon = {zeros(0, 2)};
        part{end + 1, 1} = A; %#ok<AGROW> one for each site
        continue
    end
    if with_steps && ~any(A.source == "part3") && all(A.status == "no_zone_needed")
        A = [A; steps(A(1, :), S.mitigation_db)]; %#ok<AGROW> one site at a time
    end
    tiers = unique(A.mitigation_db(A.source == "part3" & isfinite(A.mitigation_db)));
    have = S.mitigation_db(S.mitigation_db > 0);
    if any(A.source == "part3") && ~isempty(setxor(tiers, have))
        % A tier with no tower has a row too, so the lists have to be equal
        error("agg:Merge", "%s: the aggregate's reductions are %s dB, and single entry's are %s dB.", site, strjoin(compose("%g", tiers), " "), strjoin(compose("%g", have), " "));
    end
    radius = S.radius_km(1);
    if ismember("radius_km", string(A.Properties.VariableNames))
        radius = A.radius_km(1);                    % the two searches can have different radii
    end
    % ASSUMPTION: a zone past 90% of the search radius might be cut short by it, so it counts as a lower bound
    short = any(A.status == "not_protected") || max(A.distance_km) > 0.9*radius || any(S.status == "radius_too_short" & S.mitigation_db == 0);
    if short                                       % one lower bound for the site
        k = find(A.shape == "circle", 1);
        if isempty(k)                               % a "levels" table has only outlines: the one with the least mitigation
            [~, k] = min(A.mitigation_db);
        end
        A = A(k, :);
        A.in_total = false;
        A.note = "a zone reaches the search radius: the people inside are a lower bound";
    end
    for j = 1:height(A)
        % The single-entry zone that goes with this row: the reduction after which a place still exceeds the limit (dB)
        db = 0;
        if A.source(j) == "levels"
            db = A.mitigation_db(j);
        elseif A.source(j) == "part3"
            db = max(S.mitigation_db(S.mitigation_db < A.mitigation_db(j)));       % off is Inf
        end
        s = S(S.mitigation_db == db, :);
        if isempty(s)
            error("agg:Merge", "%s: single entry has no zone after %g dB.", site, db);
        end
        [A.polygon{j}, A.set_by(j)] = join(A.polygon{j}, s.polygon{1}, site);
        A.single_km(j) = s.distance_km;
        A.distance_km(j) = max(A.aggregate_km(j), s.distance_km);
        if short
            A.status(j) = "radius_too_short";
        elseif isempty(A.polygon{j})
            A.status(j) = "no_zone_needed";
        else
            A.status(j) = "protected";
        end
    end
    if short                                       % after the loop, which reads mitigation_db
        A.mitigation = "not_protected";
        A.mitigation_db = NaN;
    end
    part{end + 1, 1} = A; %#ok<AGROW>
end
t = vertcat(part{:});
end

% ------------------------------------------------------------------------
function r = steps(row, db)
% Empty part3 rows for a site where the aggregate needs no zone: off, then the largest reduction first
db = sort(db(db > 0), "descend").';
if isempty(db)
    r = row([], :);
    return
end
[level, shape] = ndgrid([Inf, db], ["hull", "azimuth"]);
r = repmat(row, numel(level), 1);
r.source(:) = "part3";
r.shape = shape(:);
r.mitigation_db = level(:);
r.mitigation = compose("%gdB", level(:));
r.mitigation(isinf(level(:))) = "off";
r.n_towers(:) = 0;
r.note(:) = "the aggregate needs no zone";
end

function [p, set_by] = join(a, s, site)
% The union of two closed [lat lon] polygons, and which one sets it
p = zeros(0, 2);
set_by = "";
if isempty(a) && isempty(s)
    return
end
all_lon = [a(:, 2); s(:, 2)];
if range(all_lon) > 180
    error("agg:Merge", "%s: the zone crosses 180 degrees of longitude, which the merge can't do.", site);
end
if isempty(a)
    p = s;
    set_by = "single_entry";
    return
elseif isempty(s)
    p = a;
    set_by = "aggregate";
    return
end
% ASSUMPTION: edges are straight in latitude and longitude. The areas are in square degrees, and only compared
pa = polyshape(a(:, 2), a(:, 1));
ps = polyshape(s(:, 2), s(:, 1));
small = 1e-9*min(area(pa), area(ps));              % square degrees: rounding, not a place
only_a = area(subtract(pa, ps)) > small;
only_s = area(subtract(ps, pa)) > small;
if ~only_s
    p = a;                                         % the aggregate's own zone, to the last digit
    set_by = "aggregate";
elseif ~only_a
    p = s;
    set_by = "single_entry";
else
    [lon, lat] = boundary(union(pa, ps));
    p = [lat, lon];
    set_by = "both";
end
end
