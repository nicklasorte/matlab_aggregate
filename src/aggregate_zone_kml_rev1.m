function file = aggregate_zone_kml_rev1(app, zones, file)
%AGGREGATE_ZONE_KML_REV1 Write the zones of one mitigation and shape to a KML file.
%   file = AGGREGATE_ZONE_KML_REV1(app, zones, file) writes one polygon for
%   each row of zones that has one. zones is a table with zone_id and
%   polygon ([lat lon], closed; parts separated by a NaN row), and
%   optionally description. With no polygon at all, no file is written and
%   file comes back as "".
%   The file is written under a temporary name and renamed, so nobody reads
%   half of it.
%
%   Direction. geopolyshape reads a clockwise ring as an outline and a
%   counterclockwise one as a hole, so a counterclockwise outline would
%   cover the whole earth but the zone (RT-210). So each ring is turned
%   here: a ring inside an odd number of the others is a hole.
%
%   Built-ins: geopolyshape, polysplit, poly2cw, poly2ccw, inpolygon, and
%   kmlwrite with a geospatial table.
%   p2p_zone_kml_rev1 (matlab_single_entry) wasn't used: it needs a table of
%   links.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app %#ok<INUSA> app keeps the shared call signature
    zones table
    file (1, 1) string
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
part = fullfile(folder, name + "_" + char(java.util.UUID.randomUUID) + ".part.kml");
kmlwrite(part, gt, Name=cellstr(gt.Name), Description=cellstr(description), FaceAlpha=0.2, LineWidth=2);
movefile(part, file, "f");
end

% ------------------------------------------------------------------------
function [lat, lon] = turned(polygon)
% Outlines clockwise, holes counterclockwise
[lat, lon] = polysplit(polygon(:, 1), polygon(:, 2));
for j = 1:numel(lat)
    depth = 0;
    for q = [1:j - 1, j + 1:numel(lat)]
        depth = depth + inpolygon(lon{j}(1), lat{j}(1), lon{q}, lat{q});
    end
    if mod(depth, 2) == 0
        [lon{j}, lat{j}] = poly2cw(lon{j}, lat{j});
    else
        [lon{j}, lat{j}] = poly2ccw(lon{j}, lat{j});
    end
end
[lat, lon] = polyjoin(lat, lon);
end
