function files = zone_area_maps_rev1(app, zones, areas, c, folder, stem)
%ZONE_AREA_MAPS_REV1 Maps of the zones that overlap the most PEAs.
%   files = ZONE_AREA_MAPS_REV1(app, zones, areas, c, folder, stem) draws, from
%   the tables of zone_area_workbook_rev1 (areas, before its lists are cut):
%     <stem>_most_PEAs.png               the zone over the most PEAs, with the
%                                        PEAs that it overlaps
%     <stem>_most_PEAs_urban_areas.png   the same zone, with its urban areas
%     <stem>_top_zones.png               the 10 zones over the most PEAs
%   Ties go to the zone with more urban areas, then more tracts, then the first
%   one. A map shows the overlap dark and the rest of each area light. The table
%   beside it has the areas with the most people, 40 at most. A PEA has its PEA
%   number on the map and in the table, and every PEA of the zone has one. An
%   urban area has its row in the table, because its number has five digits.
%   With no zone over a PEA, there is no map. The figures have no marking in
%   the picture.
%
%   Built-ins: polyshape, reducem, geopolyshape, geoaxes, geoplot, exportgraphics.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app %#ok<INUSA> app keeps the shared call signature
    zones table {must_have_columns_rev1(zones, ["zone_id", "polygon"])}
    areas (1, 1) struct {must_have_fields_rev1(areas, ["peas", "urban_areas", "hits"])}
    c (1, 1) struct {must_have_fields_rev1(c, ["pea", "ua_boundary"])}
    folder (1, 1) string
    stem (1, 1) string {mustBeNonzeroLengthText}
end
files = strings(0, 1);
n = [full(sum(areas.hits.peas, 1)); full(sum(areas.hits.urban_areas, 1)); full(sum(areas.hits.tracts, 1))].';
[~, order] = sortrows(n, "descend");               % stable: ties keep the order of the zones
if isempty(order) || n(order(1), 1) == 0
    return
end
w = warning("off", "MATLAB:polyshape:repairedBySimplify");
restore = onCleanup(@() warning(w));
k = order(1);
Z = shape_of(zones.polygon{k});
name = string(zones.zone_id(k));
kinds = {areas.peas(areas.hits.peas(:, k), :), "PEA number", "PEA", c.pea, "PEAs", "_most_PEAs"
    areas.urban_areas(areas.hits.urban_areas(:, k), :), "Urban area number", "Urban area", c.ua_boundary, "urban areas", "_most_PEAs_urban_areas"};
for j = 1:2
    [T, id, label, cells, plural, ending] = kinds{j, :};
    if height(T) == 0
        continue
    end
    [~, at] = ismember(T.(id), double(cell2mat(cells(:, 2))));
    S = cellfun(@shape_of, cells(at, 3));
    files(end + 1, 1) = draw_one(S(:), T, id, label, Z, c, sprintf("%s: the zone over the most PEAs overlaps %d %s", name, height(T), plural), fullfile(folder, stem + ending + ".png")); %#ok<AGROW> two maps
end
files(end + 1, 1) = draw_top(zones(order, :), n(order, :), c, fullfile(folder, stem + "_top_zones.png"));
end

% ------------------------------------------------------------------------
function file = draw_one(S, T, id, label, Z, c, words, file)
% One map of the zone Z (polyshape) over the areas S, with a table of T. id and label are its columns
fig = figure(Visible="off", Theme="light", Color="w", Position=[50 50 1500 900]);
done = onCleanup(@() close(fig));
gx = base_map(fig, [0.02 0.05 0.60 0.86], c);
over = intersect(S, Z);
D = arrayfun(@simple, S);                          % for drawing only. The shares use the full detail
b = findobj(gx, Tag="pea");
fill_all(gx, D, [0.78 0.83 0.93], "Rest of the area");
fill_all(gx, intersect(D, Z), [0.34 0.45 0.77], "Overlap with the zone");
uistack(b, "top");
if id == "PEA number"                              % white between the PEAs
    for k = 1:numel(S)
        [x, y] = boundary(D(k));
        geoplot(gx, y, x, "-", Color="w", LineWidth=1.3, HandleVisibility="off");
    end
end
states(gx);
[x, y] = boundary(Z);
geoplot(gx, y, x, "-", Color=[0.85 0.33 0.05], LineWidth=2.2, DisplayName="Zone");
[~, order] = sort(T.Population, "descend");
most = min(40, numel(order));
is_pea = id == "PEA number";
tag = string((1:numel(order)).');                  % the row in the table
if is_pea                                          % by number, to look up a number from the map
    [~, i] = sort(T.(id)(order(1:most)));
    order(1:most) = order(i);
    tag = string(T.(id)(order));
end
label_n = most;
if is_pea
    label_n = numel(order);                        % every PEA, in the table or not
end
for j = 1:label_n
    k = order(j);
    s = regions(over(k));                          % the number goes in the biggest part inside the zone
    if isempty(s)
        s = S(k);
    end
    [~, big] = max(area(s));
    [px, py] = centroid(s(big));
    text(gx, py, px, tag(j), FontSize=10, FontWeight="bold", HorizontalAlignment="center", BackgroundColor=[1 1 1 0.75], Margin=1);
end
[bx, by] = boundingbox(Z);
geolimits(gx, by + [-0.06 0.06]*diff(by), bx + [-0.06 0.06]*diff(bx));
legend(gx, Location="southoutside", Orientation="horizontal", Box="off", FontSize=11);
annotation(fig, "textbox", [0.02 0.93 0.96 0.06], String=words, EdgeColor="none", FontSize=20, FontWeight="bold", Interpreter="none", VerticalAlignment="middle");

rows = max(most, 25);
size_pt = min(11, 11*27/(rows + 2));
ax = axes(fig, Position=[0.65 0.05 0.33 0.86], XLim=[0 1], YLim=[0 rows + 2], YDir="reverse", Visible="off");
put = @(x, y, s, side, weight) text(ax, x, y, s, HorizontalAlignment=side, FontSize=size_pt, FontWeight=weight, Interpreter="none");
heads = ["Map", label];
if is_pea
    heads = ["PEA", "Name"];
end
put(0.06, 0.6, heads(1), "right", "bold");
put(0.10, 0.6, heads(2), "left", "bold");
put(0.83, 0.6, "People", "right", "bold");
put(1.00, 0.6, "Land*", "right", "bold");
hold(ax, "on")
plot(ax, [0 1], [1.1 1.1], "k-")
for j = 1:most
    k = order(j);
    put(0.06, j + 0.6, tag(j), "right", "normal");
    name = string(T.(label)(k));
    if strlength(name) > 34
        name = extractBefore(name, 33) + "...";
    end
    put(0.10, j + 0.6, name, "left", "normal");
    put(0.83, j + 0.6, string(regexprep(sprintf("%d", T.Population(k)), "(\d)(?=(\d{3})+$)", "$1,")), "right", "normal");
    land = 100*area(equal_area(over(k)))/area(equal_area(S(k)));
    if land < 1
        put(1.00, j + 0.6, "<1%", "right", "normal");
    else
        put(1.00, j + 0.6, sprintf("%.0f%%", land), "right", "normal");
    end
end
note = "* Share of the area inside this zone.";
if most < numel(order)
    note = sprintf("The %d with the most people, of %d. ", most, numel(order)) + note;
end
put(0, rows + 1.7, note, "left", "normal");
exportgraphics(fig, file, Resolution=130);
end

function file = draw_top(zones, n, c, file)
% The outlines of the 10 zones over the most PEAs, numbered, and their counts
most = min(10, nnz(n(:, 1) > 0));
fig = figure(Visible="off", Theme="light", Color="w", Position=[50 50 1500 820]);
done = onCleanup(@() close(fig));
gx = base_map(fig, [0.02 0.04 0.60 0.86], c);
states(gx);
color = lines(7);
color = [color; 0.2 0.2 0.2; 0.5 0.35 0.1; 0.1 0.5 0.5];
box = zeros(most, 4);
spot = inf(most, 2);
for k = most:-1:1
    Z = shape_of(zones.polygon{k});
    geoplot(gx, geo(Z), FaceColor=color(k, :), FaceAlpha=0.12, EdgeColor=color(k, :), LineWidth=2);
    [px, py] = centroid(Z);
    while any(abs(spot(:, 1) - py) < 0.6 & abs(spot(:, 2) - px) < 0.8)
        py = py - 0.7;                             % two zones with one middle: the numbers go one under the other
    end
    spot(k, :) = [py, px];
    text(gx, py, px, string(k), FontSize=14, FontWeight="bold", Color=color(k, :), HorizontalAlignment="center", BackgroundColor=[1 1 1 0.8], Margin=1);
    [bx, by] = boundingbox(Z);
    box(k, :) = [by, bx];
end
lat = [min(box(:, 1)), max(box(:, 2))];
lon = [min(box(:, 3)), max(box(:, 4))];
geolimits(gx, lat + [-0.05 0.05]*diff(lat), lon + [-0.05 0.05]*diff(lon));
annotation(fig, "textbox", [0.02 0.92 0.96 0.07], String=sprintf("The %d zones that overlap the most PEAs", most), EdgeColor="none", FontSize=20, FontWeight="bold", VerticalAlignment="middle");
ax = axes(fig, Position=[0.65 0.30 0.33 0.60], XLim=[0 1], YLim=[0 12], YDir="reverse", Visible="off");
put = @(x, y, s, side, weight, col) text(ax, x, y, s, HorizontalAlignment=side, FontSize=12, FontWeight=weight, Color=col, Interpreter="none");
at = [0.05 0.09 0.62 0.80 1];
side = ["right", "left", "right", "right", "right"];
heads = ["#", "Zone", "PEAs", "Urban", "Tracts"];
for j = 1:5
    put(at(j), 0.6, heads(j), side(j), "bold", [0 0 0]);
end
hold(ax, "on")
plot(ax, [0 1], [1.1 1.1], "k-")
for k = 1:most
    cells = [string(k), string(zones.zone_id(k)), string(n(k, 1)), string(n(k, 2)), string(regexprep(sprintf("%d", n(k, 3)), "(\d)(?=(\d{3})+$)", "$1,"))];
    for j = 1:5
        put(at(j), k + 0.6, cells(j), side(j), "normal", color(k, :));
    end
end
exportgraphics(fig, file, Resolution=130);
end

% ------------------------------------------------------------------------
function gx = base_map(fig, position, c)
% Map axes with the PEA boundaries, tagged pea
gx = geoaxes(fig, Position=position);
geobasemap(gx, "none");                            % the lines give the setting, with no network
hold(gx, "on")
gx.Grid = "off";
gx.LatitudeAxis.Visible = "off";
gx.LongitudeAxis.Visible = "off";
b = cellfun(@(p) [p; NaN NaN], c.pea(:, 3), UniformOutput=false);
b = vertcat(b{:});
geoplot(gx, b(:, 1), b(:, 2), "-", Color=[0.78 0.80 0.82], LineWidth=0.6, DisplayName="PEA boundary", Tag="pea");
end

function states(gx)
% Add the state lines
s = shaperead("usastatehi.shp", UseGeoCoords=true);
geoplot(gx, [s.Lat], [s.Lon], "--", Color=[0.29 0.31 0.33], LineWidth=0.9, DisplayName="State line");
end

function p = shape_of(b)
% polyshape, x longitude and y latitude, of a [lat lon] boundary
if isempty(b)
    p = polyshape;
else
    p = polyshape(b(:, 2), b(:, 1));
end
end

function q = equal_area(p)
% Longitude and the sine of latitude: areas compare
q = p;
if q.NumRegions > 0
    q.Vertices = [p.Vertices(:, 1), rad2deg(sind(p.Vertices(:, 2)))];
end
end

function q = simple(p)
% Fewer points: an urban area can have 100,000 with its holes, which take minutes to draw
q = rmholes(p);
if size(q.Vertices, 1) > 1000
    [lon, lat] = boundary(q);
    [lat, lon] = reducem(lat, lon, 0.004);         % degrees, about 0.4 km
    q = polyshape(lon, lat);
end
end

function fill_all(gx, p, color, name)
% Fill the shapes that have an area in one color, with one legend entry
p = p(area(p) > 0);
if ~isempty(p)
    geoplot(gx, arrayfun(@geo, p(:)), FaceColor=color, FaceAlpha=1, EdgeColor="none", HandleVisibility="off");
    geoplot(gx, NaN, NaN, "s", MarkerSize=12, MarkerFaceColor=color, MarkerEdgeColor="none", DisplayName=name);
end
end

function g = geo(p)
% boundary gives outlines clockwise and holes counterclockwise, as geopolyshape reads them
g = geopolyshape;
if p.NumRegions > 0
    [lon, lat] = boundary(p);
    g = geopolyshape(lat, lon);
end
end
