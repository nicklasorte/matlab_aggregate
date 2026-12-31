function t = aggregate_zone_table_rev1(app, rev_folder, cell_sim_data, opts)
%AGGREGATE_ZONE_TABLE_REV1 Every zone of a Rev folder in one table, for the population count.
%   t = AGGREGATE_ZONE_TABLE_REV1(app, rev_folder, cell_sim_data) reads
%   each site's Part 2 result, and its Part 3 result when there is one, and
%   returns one row for each site, mitigation, and zone shape:
%     data_label1, site_id
%     source        "part2" or "part3"
%     mitigation    "part2_distance" (Part 2's distance), "part2_turnoff"
%                   (the towers on Part 2's turnoff list), "off" and
%                   "30dB", "20dB", and so on (Part 3: the towers that get
%                   that much or more), "not_protected", or "none"
%     mitigation_db the reduction: Inf for off, NaN for the Part 2 rows
%     shape         "circle", "hull", "azimuth", or "none"
%     status        the site's Part 2 status, or "failed" (Part 2 left an
%                   error file) or "no_result"
%     in_total      true when the zone counts in the run's total
%     distance_km   the circle's radius, or the distance of the farthest
%                   tower of a hull or azimuth zone
%     n_towers      towers in the hull or azimuth zone; NaN for a circle
%     polygon       cell: [lat lon], closed. Empty when the site has no
%                   zone of this kind
%     note
%
%   What each site gives
%     protected       the circle of zone_km around the site: the hull of
%                     the antennas' circles when there are several. Each
%                     circle is on the WGS84 ellipsoid, as Part 0 measures
%                     distance. Then the hull and the azimuth zone of the
%                     towers on the turnoff list (mitigation_zone_rev2), and
%                     Part 3's zones
%     no_zone_needed  the same Part 2 rows, with no polygon: 0 people
%     not_protected   no zone exists. One row, "not_protected": the whole
%                     search circle, as a lower bound, with in_total false.
%                     These sites have the most interference, so a total
%                     without them is too low, and each one is named
%     failed, or no result   one row with no polygon and in_total false
%   A Part 3 result that was made from another Part 2 result isn't used:
%   the note says to run Part 3 again. The same holds for one made with
%   another list of reductions than the run file's, and a site whose Part 3
%   stopped is noted too.
%   A circle that crosses 180 degrees of longitude stops the call: the count
%   would take the wrong side of the earth (RT-215).
%
%   Name-value option
%     site_id   a table of data_label1 and site_id: the place of each
%               receiver. Receivers at one place count as one zone in the
%               "two or more zones" numbers. Without it, each receiver is
%               its own place. A blank site_id is the receiver's own label
%
%   Errors: agg:Part4 (a receiver that site_id doesn't list, a protected
%   site with no distance, or a status that isn't known).
%
%   Library: mitigation_zone_rev2. Built-ins: scircle1 with wgs84Ellipsoid,
%   convhull.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app
    rev_folder (1, 1) string {mustBeFolder}
    cell_sim_data cell {must_be_cell_sim_data_rev1(cell_sim_data, ["base_protection_pts", "sim_radius_km"])}
    opts.site_id table = table()
end
rev_folder = strip(rev_folder, "right", filesep);
header = string(cell_sim_data(1, :));
label = string(cell_sim_data(2:end, 1));
place = label;
if ~isempty(opts.site_id)
    if ~all(ismember(["data_label1", "site_id"], string(opts.site_id.Properties.VariableNames)))
        error("agg:Part4", "site_id needs the columns data_label1 and site_id.");
    end
    [found, k] = ismember(label, string(opts.site_id.data_label1));
    if ~all(found)
        error("agg:Part4", "site_id doesn't list %s.", strjoin(label(~found), ", "));
    end
    place = string(opts.site_id.site_id(k));
    place(ismissing(place) | place == "") = label(ismissing(place) | place == "");
end
rows = cell(0, 12);
for k = 1:numel(label)
    pts = double(cell_sim_data{k + 1, header == "base_protection_pts"});
    radius = double(cell_sim_data{k + 1, header == "sim_radius_km"});
    folder = fullfile(rev_folder, label(k));
    add = @(source, mitigation, db, shape, status, in_total, km, n, polygon, note) ...
        {label(k), place(k), source, mitigation, db, shape, status, in_total, km, n, polygon, note};
    r = saved(fullfile(folder, label(k) + "_part2_result.mat"), "part2_result");
    if isempty(r)
        status = "no_result";
        note = "no Part 2 result";
        message = saved(fullfile(folder, label(k) + "_part2_error.mat"), "part2_error");
        if ~isempty(message)
            status = "failed";
            note = "Part 2 stopped: " + string(message);
        end
        rows(end + 1, :) = add("part2", "none", NaN, "none", status, false, NaN, NaN, zeros(0, 2), note); %#ok<AGROW> a few rows for each site
        continue
    end
    switch string(r.status)
        case "not_protected"
            rows(end + 1, :) = add("part2", "not_protected", NaN, "circle", "not_protected", false, radius, NaN, circle(pts, radius), ...
                "not protected at the longest distance: the people inside the search circle are a lower bound"); %#ok<AGROW>
        case "no_zone_needed"
            rows(end + 1, :) = add("part2", "part2_distance", NaN, "circle", "no_zone_needed", true, 0, NaN, zeros(0, 2), ""); %#ok<AGROW>
            rows(end + 1, :) = add("part2", "part2_turnoff", NaN, "hull", "no_zone_needed", true, 0, 0, zeros(0, 2), ""); %#ok<AGROW>
            rows(end + 1, :) = add("part2", "part2_turnoff", NaN, "azimuth", "no_zone_needed", true, 0, 0, zeros(0, 2), ""); %#ok<AGROW>
        case "protected"
            if ~(isscalar(r.zone_km) && isfinite(r.zone_km) && r.zone_km > 0)
                error("agg:Part4", "%s: Part 2's result is protected, and its distance isn't a number above 0.", label(k));
            end
            [p3, note] = part3_of(folder, label(k), r, site_reductions_rev1(app, rev_folder, cell_sim_data, label(k)));
            rows(end + 1, :) = add("part2", "part2_distance", NaN, "circle", "protected", true, r.zone_km, NaN, circle(pts, r.zone_km), note); %#ok<AGROW>
            % OUTPUT: the outline of the towers that turn off, with the antennas inside. It isn't the zone distance
            z = mitigation_zone_rev2(app, pts, r.turnoff_list_bs(:, 1:2));
            rows(end + 1, :) = add("part2", "part2_turnoff", NaN, "hull", "protected", true, z.max_km, z.n_towers, z.hull, ""); %#ok<AGROW>
            rows(end + 1, :) = add("part2", "part2_turnoff", NaN, "azimuth", "protected", true, z.max_km, z.n_towers, z.azimuth, ""); %#ok<AGROW>
            for j = 1:height(p3)
                rows(end + 1, :) = add("part3", p3.name(j), p3.mitigation_db(j), "hull", "protected", true, p3.max_km(j), p3.n_towers(j), p3.hull{j}, ""); %#ok<AGROW>
                rows(end + 1, :) = add("part3", p3.name(j), p3.mitigation_db(j), "azimuth", "protected", true, p3.max_km(j), p3.n_towers(j), p3.azimuth{j}, ""); %#ok<AGROW>
            end
        otherwise
            error("agg:Part4", "%s: Part 2's status ""%s"" isn't one that Part 4 knows.", label(k), string(r.status));
    end
end
text = @(c) reshape(string(rows(:, c)), [], 1);
number = @(c) reshape(double([rows{:, c}]), [], 1);
t = table(text(1), text(2), text(3), text(4), number(5), text(6), text(7), number(8) == 1, number(9), number(10), rows(:, 11), text(12), ...
    VariableNames=["data_label1", "site_id", "source", "mitigation", "mitigation_db", "shape", "status", "in_total", "distance_km", "n_towers", "polygon", "note"]);
end

% ------------------------------------------------------------------------
function [zones, note] = part3_of(folder, label, part2_result, listed_db)
% Part 3's zones for the site, when its result was made from this Part 2
% result and the run's list of reductions. Otherwise none, and a note
zones = table();
note = "";
r = saved(fullfile(folder, label + "_part3_result.mat"), "part3_result");
message = saved(fullfile(folder, label + "_part3_error.mat"), "part3_error");
if ~isempty(message)
    note = "Part 3 stopped, so it has no zones: " + string(message);
elseif isequal(listed_db, 0)
    note = "Part 3 is off";                        % by input. part4_population_rev1 looks for these words
elseif isempty(r) || r.status == "skipped"               % only 0 dB in the list: Part 3 has no zones
    return
elseif string(r.record.part2_key) ~= string(part2_result.record.key)
    note = "Part 3's result was made from another Part 2 result, so its zones are left out: run Part 3 again";
elseif ~isempty(listed_db) && isfield(r, "reductions_db") && ~isequal(sort(double(r.reductions_db(:))), sort(double(listed_db(:))))
    note = "Part 3's result was made with another list of reductions, so its zones are left out: run Part 3 again";
elseif ismember(r.status, ["mitigated", "no_mitigation_found"])
    zones = r.zones;
end
end

function v = saved(file, variable)
% The variable of a result file, or [] when the file is missing, won't
% load, or doesn't hold it
v = [];
if isfile(file)
    try
        v = load(file, variable).(variable);
    catch
        v = [];
    end
end
end

function p = circle(pts, km)
% Closed [lat lon] polygon km from the antennas, a point for each degree.
% Several antennas: the hull of their circles, as the old calc_sim_bound
[lat, lon] = scircle1(pts(:, 1), pts(:, 2), repmat(km, height(pts), 1), [], wgs84Ellipsoid("km"), "degrees", 361);
p = [lat(:), lon(:)];
if range(p(:, 2)) > 180
    error("agg:Part4", "The %g km circle around %.2f, %.2f crosses 180 degrees of longitude, which Part 4 can't count.", km, pts(1, 1), pts(1, 2));
end
if height(pts) > 1
    h = convhull(p(:, 2), p(:, 1));
    p = p(h, :);
end
p(end, :) = p(1, :);
end
