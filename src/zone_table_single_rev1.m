function t = zone_table_single_rev1(app, rev_folder, cell_sim_data, reliability)
%ZONE_TABLE_SINGLE_REV1 The single-entry zones of a Rev folder at one ITM time percentage, for merge_zones_rev1.
%   t = ZONE_TABLE_SINGLE_REV1(app, rev_folder, cell_sim_data, reliability)
%   returns one row for each site and EIRP reduction:
%     data_label1
%     mitigation_db  the reduction. The zone holds the places where one tower
%                    still exceeds the limit after that reduction. NaN for a
%                    site with no result
%     status         "protected", "no_zone_needed" (no grid point over the
%                    limit), "radius_too_short" (the zone reaches 90% of the
%                    search radius), "no_result",
%                    or "out_of_date" (the zones have no record, or their
%                    record doesn't match cell_sim_data. Run single entry
%                    again: single_entry_record_rev1)
%     distance_km    the farthest corner of the zone, from the nearest antenna
%     radius_km      the search radius
%     polygon        cell: [lat lon], closed, the convex outline of the grid
%                    points over the limit. Empty without a zone. Part 2
%                    writes a 1 km circle for an empty zone: it isn't used
%   The radial outline isn't used: it is too small where Part 0 thins the
%   radials.
%
%   Errors: agg:Merge (a site whose zones don't have the percentage).
%
%   Built-in: distance with wgs84Ellipsoid.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app %#ok<INUSA> app keeps the shared call signature
    rev_folder (1, 1) string {mustBeFolder}
    cell_sim_data cell {must_be_cell_sim_data_rev1(cell_sim_data, ["base_protection_pts", "sim_radius_km"])}
    reliability (1, 1) double {mustBePositive, mustBeLessThan(reliability, 100)}
end
rev_folder = strip(rev_folder, "right", filesep);
[~, leaf] = fileparts(rev_folder);
header = string(cell_sim_data(1, :));
label = string(cell_sim_data(2:end, 1));
rows = cell(0, 6);
wgs84 = wgs84Ellipsoid("km");
for k = 1:numel(label)
    pts = double(cell_sim_data{k + 1, header == "base_protection_pts"});
    radius = double(cell_sim_data{k + 1, header == "sim_radius_km"});
    file = fullfile(rev_folder, label(k), label(k) + "_ITM_" + erase(leaf, "Rev") + "_zones.mat");
    if ~isfile(file)
        rows(end + 1, :) = {label(k), NaN, "no_result", NaN, radius, zeros(0, 2)}; %#ok<AGROW> a few rows for each site
        continue
    end
    if ~current(rev_folder, label(k), file, cell_sim_data([1, k + 1], :))
        rows(end + 1, :) = {label(k), NaN, "out_of_date", NaN, radius, zeros(0, 2)}; %#ok<AGROW>
        continue
    end
    z = load(file, "zones").zones;
    z = sortrows(z(abs(z.reliability - reliability) < 1e-9, :), "mitigation_dB");
    if isempty(z)
        error("agg:Merge", "%s: single entry has no zone at %g%% of the time. Add it to single_reliability, and run single entry again.", label(k), reliability);
    end
    for j = 1:height(z)
        if z.n_kept(j) == 0
            rows(end + 1, :) = {label(k), z.mitigation_dB(j), "no_zone_needed", 0, radius, zeros(0, 2)}; %#ok<AGROW>
            continue
        end
        p = z.convex{j}(:, 1:2);
        p(end + 1, :) = p(1, :); %#ok<AGROW> closed. A second closing point does no harm
        d = zeros(height(p), height(pts));
        for a = 1:height(pts)
            d(:, a) = distance(pts(a, 1), pts(a, 2), p(:, 1), p(:, 2), wgs84);
        end
        % OUTPUT: from the farthest corner of the outline to its nearest antenna, on the WGS84 ellipsoid (km)
        far = max(min(d, [], 2));
        status = "protected";
        % ASSUMPTION: as in merge_zones_rev1, a zone past 90% of the search radius might be cut short by it
        if far > 0.9*radius
            status = "radius_too_short";
        end
        rows(end + 1, :) = {label(k), z.mitigation_dB(j), status, far, radius, p}; %#ok<AGROW>
    end
end
number = @(c) reshape(double([rows{:, c}]), [], 1);
t = table(reshape(string(rows(:, 1)), [], 1), number(2), reshape(string(rows(:, 3)), [], 1), number(4), number(5), rows(:, 6), ...
    VariableNames=["data_label1", "mitigation_db", "status", "distance_km", "radius_km", "polygon"]);
end

% ------------------------------------------------------------------------
function yes = current(rev_folder, label, zones_file, row)
% The zones are the ones in the record, and the record is for this row
file = fullfile(rev_folder, label, label + "_single_entry_record.mat");
yes = false;
if isfile(file)
    r = load(file);
    yes = r.row_hash == string(stable_hash_rev1(row)) && r.part2_digest == string(load(zones_file, "part2_digest").part2_digest);
end
end
