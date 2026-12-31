function n = aggregate_coordination_map_rev1(app, polygons, file, opts)
%AGGREGATE_COORDINATION_MAP_REV1 One map of the zones, with those that touch joined into one area.
%   n = AGGREGATE_COORDINATION_MAP_REV1(app, polygons, file) draws the
%   zones, a cell array of [lat lon], as filled areas in file (.png), and
%   returns the number of separate areas. Empty cells
%   are skipped. Joining is in plain latitude and longitude.
%
%   Name-value options: basemap, as in aggregate_example_rev1, and title.
%
%   Built-ins: polyshape, union, geopolyshape, geoplot.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app %#ok<INUSA> app keeps the shared call signature
    polygons (:, 1) cell
    file (1, 1) string {mustBeNonzeroLengthText}
    opts.basemap (1, 1) string = "streets-light"
    opts.title (1, 1) string = "Coordination zones"
end
polygons = polygons(~cellfun(@isempty, polygons));
if isempty(polygons)
    error("agg:Example", "There is no zone to draw.");
end
areas = regions(union(cellfun(@(p) polyshape(p(:, 2), p(:, 1), Simplify=true, KeepCollinearPoints=true), polygons)));
n = numel(areas);
fig = figure(Visible="off", Theme="light", Position=[100 100 1100 850]);
done = onCleanup(@() close(fig));
gx = geoaxes(fig);
geobasemap(gx, opts.basemap);
hold(gx, "on");
for k = 1:n
    [lon, lat] = boundary(areas(k), 1);            % the outline. geopolyshape wants it clockwise
    [lon, lat] = poly2cw(lon, lat);
    geoplot(gx, geopolyshape(lat, lon), FaceColor=[0 0 1], FaceAlpha=0.35, EdgeColor="k", LineWidth=1);
end
title(gx, opts.title);
exportgraphics(fig, file, Resolution=200);
end
