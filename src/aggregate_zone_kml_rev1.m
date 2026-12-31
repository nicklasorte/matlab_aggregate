function file = aggregate_zone_kml_rev1(app, zones, file)
%AGGREGATE_ZONE_KML_REV1 Write the zones of one mitigation and shape to a KML file.
%   file = AGGREGATE_ZONE_KML_REV1(app, zones, file) writes one polygon for
%   each row of zones that has one. zones is a table with zone_id and
%   polygon ([lat lon], closed; parts separated by a NaN row), and
%   optionally description. With no polygon at all, no file is written and
%   file comes back as "".
%   The file is written in a temporary folder beside it and moved into place, so
%   nobody reads half of it. kmlwrite names the document after the file, so the
%   temporary file has the final name.
%
%   Direction. geopolyshape reads a clockwise ring as an outline and a
%   counterclockwise one as a hole, so a counterclockwise outline would
%   cover the whole earth but the zone (RT-210). So each ring is turned
%   here: a ring inside an odd number of the larger ones is a hole. The test
%   point is inside the ring, not on its edge, because rings can touch (RT-318).
%
%   Built-ins: geopolyshape, polysplit, poly2cw, poly2ccw,
%   polyshape, triangulation, incenter, inpolygon, and
%   kmlwrite with a geospatial table.
%   p2p_zone_kml_rev1 (matlab_single_entry) wasn't used: it needs a table of
%   links.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app %#ok<INUSA> app keeps the shared call signature
    zones table {must_have_columns_rev1(zones, ["zone_id", "polygon"])}
    file (1, 1) string {mustBeNonzeroLengthText}
end
has = ~cellfun(@isempty, zones.polygon);
if ~any(has)
    file = "";
    return
end
zones = zones(has, :);
n = height(zones);
shape = repmat(geopolyshape, n, 1);
for k = 1:n
    [lat, lon] = turned(zones.polygon{k});
    shape(k) = geopolyshape(lat, lon);
end
description = repmat("DRAFT//PRE-DECISIONAL", n, 1);
if ismember("description", string(zones.Properties.VariableNames))
    description = description + ". " + string(zones.description);
end
gt = table(shape, string(zones.zone_id), VariableNames=["Shape", "Name"]);
[folder, name] = fileparts(file);
work = fullfile(folder, "part_" + string(java.util.UUID.randomUUID));
mkdir(work);
remove = onCleanup(@() rmdir(work, "s"));
part = fullfile(work, name + ".kml");
kmlwrite(part, gt, Name=cellstr(gt.Name), Description=cellstr(description), FaceAlpha=0.2, LineWidth=2);
movefile(part, file, "f");
end

% ------------------------------------------------------------------------
function [lat, lon] = turned(polygon)
% Outlines clockwise, holes counterclockwise
[lat, lon] = polysplit(polygon(:, 1), polygon(:, 2));
w = warning("off", "MATLAB:polyshape:repairedBySimplify");
restore = onCleanup(@() warning(w));
size_of = cellfun(@(x, y) polyarea(x, y), lon, lat);
for j = 1:numel(lat)
    c = [lon{j}(1), lat{j}(1)];
    s = polyshape(lon{j}, lat{j});
    if s.NumRegions > 0
        c = incenter(triangulation(s), 1);
    end
    depth = 0;
    for q = reshape(find(size_of > size_of(j)), 1, [])
        depth = depth + inpolygon(c(1), c(2), lon{q}, lat{q});
    end
    if mod(depth, 2) == 0
        [lon{j}, lat{j}] = poly2cw(lon{j}, lat{j});
    else
        [lon{j}, lat{j}] = poly2ccw(lon{j}, lat{j});
    end
end
[lat, lon] = polyjoin(lat, lon);
end
