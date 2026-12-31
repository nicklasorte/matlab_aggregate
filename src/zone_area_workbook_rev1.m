function out = zone_area_workbook_rev1(app, zones, file, opts)
%ZONE_AREA_WORKBOOK_REV1 Excel workbook of the zones over each PEA, urban area, and census tract.
%   out = ZONE_AREA_WORKBOOK_REV1(app, zones, file) writes one workbook with one
%   row for each area, and the names of the zones that encumber it. It has
%   the layout of part 7's links_by_area.xlsx in matlab_single_entry.
%     zones   one row for each zone (location_zones_rev1): zone_id, the name;
%             polygon, a cell of [lat lon]; and, when they are there, services,
%             distance_km, aggregate_km, and single_km. An empty polygon is a
%             zone that encumbers nothing
%
%   Rule: a zone encumbers a PEA, an urban area, or a census
%   tract when it overlaps the area's boundary at all. A tract also counts when
%   the zone holds its center, because a tract of only water has no boundary.
%
%   Sheets
%     Read me
%     PEAs, Urban areas     one row for each, the most people first: number,
%                           name, latitude, longitude, population, land
%                           encumbered, people encumbered, Zones (how many),
%                           and Zone names
%     Census tracts         one row for each, with its PEA and urban area
%     Multi-overlap zones   how many areas are under two zones or more, and
%                           each zone over two areas or more, with the numbers of
%                           its PEAs, urban areas, and tracts
%   Land encumbered is the share of the area inside any zone. People encumbered is
%   the share of its people, counted at the centers of the tracts for a PEA, and
%   at the centers of the block groups for an urban area.
%   Maps of the zone over the most PEAs are beside the workbook
%   (zone_area_maps_rev1).
%
%   Name-value options
%     census     struct with tracts, ua, pea, ua_boundary, and tract_boundary.
%                Empty reads the files of census_2020_dataset
%     about      text for the Read me: what the zones are
%     tf_maps    true (the default) draws the maps
%
%   Output struct: file, peas, urban_areas, tracts, summary, multi, maps, and
%   hits (sparse matrices, areas by zones).
%
%   Errors: agg:Areas (two zones with one name, a name with "; ", or a zone that
%   crosses 180 degrees).
%   Library (matlab_single_entry p2p/src): p4_load_census_rev1,
%   p7_boundaries_rev1, p4_zone_overlap_rev1, p7_touch_rev1, p7_share_rev1,
%   s5_tract_zone_rev1, p4_join_by_rev1.
%   Built-ins: sortrows, accumarray, writetable (PreserveFormat).
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app
    zones table {must_have_columns_rev1(zones, ["zone_id", "polygon"])}
    file (1, 1) string {mustBeNonzeroLengthText}
    opts.census struct = struct([])
    opts.about (1, 1) string = ""
    opts.tf_maps (1, 1) logical = true
end
name = string(zones.zone_id);
if numel(unique(name)) < numel(name) || any(contains(name, "; "))
    error("agg:Areas", "Every zone needs its own name, without ""; "", which separates the names in the lists.");
end
c = opts.census;
if isempty(c)
    c = p4_load_census_rev1();
end
c = p7_boundaries_rev1(c, true);
polygon = zones.polygon;

% ---- Which zones encumber which areas, by boundary
% OUTPUT: areas by zones, true when the zone overlaps any part of the area
pea_hit = p4_zone_overlap_rev1(polygon, c.pea(:, 3)) > 0;
ua_hit = p4_zone_overlap_rev1(polygon, c.ua_boundary(:, 3)) > 0;
center = s5_tract_zone_rev1(polygon, c.tracts(:, 2), c.tracts(:, 3));
tract_hit = p7_touch_rev1(polygon, c.tract_boundary, center);

% ---- One row for each area
in_zone = any(center, 2);
pea_number = double(cell2mat(c.pea(:, 2)));
% ASSUMPTION: people are at the center of their tract for a PEA, and of their block group for an urban area
pea_people = share_of(c.tracts(:, 6), c.tracts(:, 4), in_zone, pea_number);
points = vertcat(c.ua_boundary{:, 6});
ua_number = double(cell2mat(c.ua_boundary(:, 2)));
owner = repelem(ua_number, cellfun(@numel, c.ua_boundary(:, 7)));
in_points = any(s5_tract_zone_rev1(polygon, points(:, 1), points(:, 2)), 2);
ua_people = share_of(owner, vertcat(c.ua_boundary{:, 7}), in_points, ua_number);

[out.peas, p] = area_rows(c.pea, "PEA number", "PEA", p7_share_rev1(polygon, c.pea(:, 3), pea_hit), pea_people, pea_hit, name);
[out.urban_areas, u] = area_rows(c.ua_boundary, "Urban area number", "Urban area", p7_share_rev1(polygon, c.ua_boundary(:, 3), ua_hit), ua_people, ua_hit, name);
pea_hit = pea_hit(p, :);
ua_hit = ua_hit(u, :);
[~, t] = sort(c.tracts(:, 1));
tract_land = p7_share_rev1(polygon, c.tract_boundary, tract_hit);
tract_hit = tract_hit(t, :);
C = c.tracts(t, :);
out.tracts = [table(compose("%011d", C(:, 1)), C(:, 6), name_of(C(:, 6), out.peas.("PEA number"), out.peas.PEA), C(:, 5), ...
    name_of(C(:, 5), out.urban_areas.("Urban area number"), out.urban_areas.("Urban area")), C(:, 2), C(:, 3), C(:, 4), tract_land(t), ...
    VariableNames=["Census tract", "PEA number", "PEA", "Urban area number", "Urban area", "Latitude", "Longitude", "Population", "Land encumbered"]), lists(tract_hit, name)];
out.hits = struct(peas=pea_hit, urban_areas=ua_hit, tracts=tract_hit);

% ---- Several zones over one area, and one zone over several areas
hits = {pea_hit, ua_hit, tract_hit};
under = cellfun(@(h) full(sum(h, 2)), hits, UniformOutput=false);
over = cell2mat(cellfun(@(h) full(sum(h, 1)).', hits, UniformOutput=false));
out.summary = table(["PEAs"; "Urban areas"; "Census tracts"], cellfun(@(n) nnz(n > 0), under).', cellfun(@(n) nnz(n > 1), under).', cellfun(@max, under).', ...
    sum(over > 1, 1).', max(over, [], 1).', VariableNames=["Area", "Under one zone or more", "Under two zones or more", "Most zones over one area", ...
    "Zones over two areas or more", "Most areas under one zone"]);
out.multi = multi_rows(zones, over, hits, {string(out.peas.("PEA number")), string(out.urban_areas.("Urban area number")), out.tracts.("Census tract")});

% ---- The workbook, under another name first
folder = fileparts(file);
if folder ~= "" && ~isfolder(folder)
    mkdir(folder);
end
part = fullfile(folder, "part_" + string(java.util.UUID.randomUUID) + ".xlsx");
copyfile(string(which("zones_by_area_template.xlsx")), part);
fileattrib(part, "+w");
put = @(T, sheet, corner) writetable(T, part, Sheet=sheet, Range=corner, PreserveFormat=true, AutoFitWidth=false);
put(out.peas, "PEAs", "A1");
put(out.urban_areas, "Urban areas", "A1");
put(out.tracts, "Census tracts", "A1");
put(out.summary, "Multi-overlap zones", "A1");
put(out.multi, "Multi-overlap zones", "A6");
writematrix(read_me(zones, polygon, opts.about), part, Sheet="Read me", Range="A1", PreserveFormat=true, AutoFitWidth=false);
movefile(part, file, "f");
out.file = file;
out.maps = strings(0, 1);
if opts.tf_maps
    [~, stem] = fileparts(file);
    out.maps = zone_area_maps_rev1(app, zones, out, c, folder, stem);
end
end

% ------------------------------------------------------------------------
function s = share_of(key, people, in, number)
% The share of the people of each area at a point inside a zone. NaN with no people
[found, at] = ismember(key, number);
all_people = accumarray(at(found), people(found), [numel(number), 1]);
s = accumarray(at(found), people(found).*in(found), [numel(number), 1]) ./ all_people;
end

function [T, i] = area_rows(cells, number, label, land, people, hit, name)
% One row for each area, the most people first
at = vertcat(cells{:, 5});
if ~isequal(size(at), [size(cells, 1), 2])
    error("agg:Areas", "The census file doesn't have one centroid for each area.");
end
T = table(double(cell2mat(cells(:, 2))), string(cells(:, 1)), at(:, 1), at(:, 2), double(cell2mat(cells(:, 4))), land, people, ...
    VariableNames=[number, label, "Latitude", "Longitude", "Population", "Land encumbered", "People encumbered"]);
[T, i] = sortrows(T, ["Population", number], ["descend", "ascend"]);
T = [T, lists(hit(i, :), name)];
end

function T = lists(hit, name)
% For each area: how many zones, and their names
[z, a] = find(hit.');
T = table(full(sum(hit, 2)), p4_join_by_rev1(name(z), a, size(hit, 1)), VariableNames=["Zones", "Zone names"]);
end

function s = name_of(number, all_numbers, names)
% The name of each number, blank when it has none
s = strings(size(number));                         % a tract outside every urban area stays blank
[found, at] = ismember(number, all_numbers);
s(found) = names(at(found));
end

function T = multi_rows(zones, over, hits, numbers)
% Each zone over two PEAs, urban areas, or tracts, or more of any of them
n = height(zones);
col = @(v) string(zones.Properties.VariableNames) == v;
T = table(string(zones.zone_id), VariableNames="Zone");
T.Receivers = strings(n, 1);
if any(col("services"))
    T.Receivers = string(zones.services);
end
for v = ["distance_km", "aggregate_km", "single_km"; "Farthest edge (km)", "Aggregate (km)", "Single entry (km)"]
    T.(v(2)) = NaN(n, 1);
    if any(col(v(1)))
        T.(v(2)) = round(double(zones.(v(1))));    % shown, not used in a calculation
    end
end
T = [T, array2table(over, VariableNames=["PEAs", "Urban areas", "Census tracts"])];
keep = any(over > 1, 2);
heads = ["PEA numbers", "Urban area numbers", "Census tract numbers"];
for k = 1:3
    T = [T, number_lists(hits{k}, numbers{k}, heads(k), keep)]; %#ok<AGROW> three kinds
end
T = sortrows(T(keep, :), ["PEAs", "Urban areas", "Census tracts", "Zone"], ["descend", "descend", "descend", "ascend"]);
end

function T = number_lists(hit, number, head, keep)
% An Excel cell holds 32,767 characters, so a list has a column for each 2,500 areas
[a, z] = find(hit);
a = a(:);
z = z(:);
first = cumsum([1; accumarray(z, 1, [size(hit, 2), 1])]);
part = ceil(((1:numel(a)).' - first(z) + 1)/2500);
most = max([1; part(keep(z))]);
s = strings(size(hit, 2), most);
for p = 1:most
    s(:, p) = p4_join_by_rev1(number(a(part == p)), z(part == p), size(hit, 2));
end
T = array2table(s, VariableNames=[head, head + ", continued " + (1:most - 1)]);
end

function R = read_me(zones, polygon, about)
% The text of the Read me sheet
none = string(zones.zone_id(cellfun(@isempty, polygon)));
if isempty(none)
    none = "None.";
else
    none = strjoin(none, "; ");
end
R = ["DRAFT//PRE-DECISIONAL", ""
    "What this is", "The coordination zones, and the PEAs, urban areas, and census tracts that each one encumbers. " + about
    "Zone", "The union of two areas around the receivers at one location. One encloses the transmitters that turn off so that their total stays under the limit. The other one encloses the places where one transmitter alone exceeds it."
    "When a zone counts", "It overlaps any part of the PEA, urban area, or census tract, by the boundary of the area. A tract also counts when the zone holds its center point."
    "Encumbered", "New transmitters in the overlap need coordination. It doesn't mean that none can operate there."
    "Zones", "How many zones encumber the area. 0 means none. A zone over several areas is in the row of each, so don't add up this column."
    "Zone names", "Those zones, by location. A semicolon separates them."
    "Land encumbered", "Share of the area inside at least one zone. 0.0% beside a zone means less than 0.05%. Blank for a tract that is all water."
    "People encumbered", "Share of the area's people inside at least one zone, from the 2020 Census. For a PEA, people are counted at the center of their census tract. For an urban area, they're counted at the center of their block group, a smaller area. Blank: the area has no people."
    "PEA", "Partial Economic Area. The FCC divides the country into 416 of them to sell licenses."
    "Multi-overlap zones", "The top table counts the areas under two zones or more, and the zones over two areas or more. The list below it has each of those zones, with the numbers of all its areas. More than 2,500 census tracts go on in the next column."
    "Population", "From the 2020 Census. PEA: the sum of its census tracts. Urban area: its published count."
    "Area numbers", "The FCC's number for the PEA, and the Census Bureau's numbers for the urban area (without leading zeros) and the tract."
    "Latitude, Longitude", "In degrees. PEA and urban area: the centroid of the boundary, which can fall outside an area with an odd shape. Census tract: the Census Bureau's center point."
    "Blank urban area", "The tract isn't in an urban area."
    "Why the sheets can differ", "Along the edge of a PEA, a tract can list a zone that the PEA doesn't, because the boundaries come from different maps."
    "Zones that encumber nothing", none
    "Zones in this file", string(height(zones))
    "Made", string(datetime("now", Format="MMMM d, yyyy"))];
end
