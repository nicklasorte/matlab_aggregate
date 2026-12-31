function z = location_zones_rev1(app, T, receivers)
%LOCATION_ZONES_REV1 One named zone for each location: the union of the zones of its receivers.
%   z = LOCATION_ZONES_REV1(app, T, receivers) takes the rows of one
%   mitigation and shape of a merged zone table (merge_zones_rev1), one for
%   each receiver. receivers is the Locations sheet of the workbook, with
%   data_label1, site_id, location_name, and service. A blank site_id is the
%   receiver's own label, and a blank location_name is the site_id. Two
%   locations with the same name get their site_id behind it.
%   z has one row for each location, for aggregate_zone_kml_rev1:
%     zone_id       the name
%     site_id
%     polygon       cell: [lat lon], closed. Empty when no receiver needs a zone
%     services      the services of its receivers
%     distance_km, aggregate_km, single_km   the longest over its receivers
%     description   the services, and the farthest edge of the zone and of
%                   each method's part of it
%   Receivers with no finished result (status incomplete or radius_too_short)
%   are left out, and named in a warning.
%
%   Errors: agg:Merge (a receiver that receivers doesn't have, or has twice
%   in T). Built-ins: polyshape, union, boundary.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app %#ok<INUSA> app keeps the shared call signature
    T table {must_have_columns_rev1(T, ["data_label1", "status", "polygon", "distance_km", "aggregate_km", "single_km"])}
    receivers table {must_have_columns_rev1(receivers, "data_label1")}
end
if numel(unique(T.data_label1)) < height(T)
    error("agg:Merge", "A receiver has more than one row: give the rows of one mitigation and shape.");
end
bad = ismember(T.status, ["incomplete", "radius_too_short"]);
if any(bad)
    warning("agg:Merge", "Not in the zones by location, because the result isn't finished: %s.", strjoin(unique(T.data_label1(bad)), ", "));
    T = T(~bad, :);
end
label = string(receivers.data_label1);
[found, i] = ismember(T.data_label1, label);
if ~all(found)
    error("agg:Merge", "The workbook doesn't have %s.", strjoin(unique(T.data_label1(~found)), ", "));
end
site = filled(text_of(receivers, "site_id"), label);
name = filled(text_of(receivers, "location_name"), site);
service = text_of(receivers, "service");
[all_sites, first] = unique(site, "stable");
name = name(first);                                % one name for each location
for n = unique(name).'
    same = name == n;
    if nnz(same) > 1
        name(same) = n + " (" + all_sites(same) + ")";
    end
end

[id, ~, g] = unique(site(i), "stable");
[~, k] = ismember(id, all_sites);
z = table(name(k), id, cell(numel(id), 1), strings(numel(id), 1), strings(numel(id), 1), NaN(numel(id), 1), NaN(numel(id), 1), NaN(numel(id), 1), ...
    VariableNames=["zone_id", "site_id", "polygon", "description", "services", "distance_km", "aggregate_km", "single_km"]);
for j = 1:numel(id)
    q = T(g == j, :);
    % OUTPUT: the union of the receivers' zones. Edges are straight in latitude and longitude
    z.polygon{j} = together(q.polygon);
    s = unique(service(i(g == j)));
    s = s(s ~= "");
    if ~isempty(s)
        z.services(j) = strjoin(s, ", ");
        z.description(j) = "Receivers: " + strjoin(s, ", ") + ". ";
    end
    z(j, ["distance_km", "aggregate_km", "single_km"]) = {max(q.distance_km), max(q.aggregate_km), max(q.single_km)};
    z.description(j) = z.description(j) + sprintf("Farthest edge: %.0f km (aggregate %.0f km, single entry %.0f km)", ...
        z.distance_km(j), z.aggregate_km(j), z.single_km(j));
end
end

% ------------------------------------------------------------------------
function v = text_of(t, name)
% A text column, stripped. "" for a blank cell, and for a column that isn't there
v = strings(height(t), 1);
if ismember(name, string(t.Properties.VariableNames))
    v = strip(string(t.(name)));
    v(ismissing(v)) = "";
end
end

function v = filled(v, other)
% v with each blank taken from other
v(v == "") = other(v == "");
end

function p = together(polygons)
% The union of closed [lat lon] polygons. One polygon comes back as it is
polygons = polygons(~cellfun(@isempty, polygons));
if isempty(polygons)
    p = zeros(0, 2);
    return
end
p = polygons{1};
if isscalar(polygons)
    return
end
w = warning("off", "MATLAB:polyshape:repairedBySimplify");
restore = onCleanup(@() warning(w));
[lon, lat] = boundary(union(cellfun(@(q) polyshape(q(:, 2), q(:, 1)), polygons)));
p = [lat, lon];
end
