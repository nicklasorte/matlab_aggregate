function files = aggregate_zone_maps_rev1(app, zones, pea, folder, opts)
%AGGREGATE_ZONE_MAPS_REV1 Two maps of a run's zones: the zones, and the share of each PEA's people inside them.
%   files = AGGREGATE_ZONE_MAPS_REV1(app, zones, pea, folder) writes
%     zone_map.png   the outline of every zone, one color for each
%                    mitigation. zones is a table with mitigation, shape,
%                    and polygon ([lat lon]); every row with a polygon is
%                    drawn, so pass the rows of one shape for each mitigation
%     pea_map.png    each PEA that has people inside a zone, shaded by the
%                    share of its people there, with the zones of
%                    lead_mitigation on top. pea is a table with boundary
%                    (cell, [lat lon]) and encumbered_fraction
%   and returns the two paths.
%   The base map is "darkwater", which ships with MATLAB, so no map tiles
%   are downloaded.
%
%   Name-value options
%     lead_mitigation   the mitigation on the PEA map ("part2_distance")
%     title             text above each title ("")
%
%   Built-ins: geoaxes, geoplot (lines, and a geospatial table with
%   ColorVariable), geobasemap, exportgraphics.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app %#ok<INUSA> app keeps the shared call signature
    zones table {must_have_columns_rev1(zones, ["mitigation", "polygon"])}
    pea table {must_have_columns_rev1(pea, ["boundary", "encumbered_fraction"])}
    folder (1, 1) string {mustBeFolder}
    opts.lead_mitigation (1, 1) string = "part2_distance"
    opts.title (1, 1) string = ""
end
files = fullfile(folder, ["zone_map.png", "pea_map.png"]);
zones = zones(~cellfun(@isempty, zones.polygon), :);
extra = "";
if opts.title ~= ""
    extra = opts.title + newline;
end

% ---- The zones
fig = figure(Visible="off", Theme="light", Position=[100 100 1200 800]);
done = onCleanup(@() close(fig));
gx = geoaxes(fig);
geobasemap(gx, "darkwater");
hold(gx, "on");
names = unique(zones.mitigation, "stable");
colors = turbo(max(numel(names), 2));
lines = gobjects(0);
for k = 1:numel(names)
    rows = find(zones.mitigation == names(k)).';
    for j = rows
        h = geoplot(gx, zones.polygon{j}(:, 1), zones.polygon{j}(:, 2), "-", Color=colors(k, :), LineWidth=1.5);
    end
    if ~isempty(rows)
        h.DisplayName = replace(names(k), "_", " ");
        lines(end + 1) = h; %#ok<AGROW> a few mitigations
    end
end
if ~isempty(lines)
    legend(gx, lines, Location="southoutside", Orientation="horizontal");
end
title(gx, extra + "Zones by mitigation");
exportgraphics(fig, files(1), Resolution=150);
clf(fig);

% ---- The PEAs
gx = geoaxes(fig);
geobasemap(gx, "darkwater");
hold(gx, "on");
pea = pea(pea.encumbered_fraction > 0 & ~cellfun(@isempty, pea.boundary), :);
if height(pea) > 0
    shape = repmat(geopolyshape, height(pea), 1);
    for k = 1:height(pea)
        shape(k) = geopolyshape(pea.boundary{k}(:, 1), pea.boundary{k}(:, 2));
    end
    gt = table(shape, 100*pea.encumbered_fraction, VariableNames=["Shape", "percent"]);
    geoplot(gx, gt, ColorVariable="percent", FaceAlpha=0.7);
    c = colorbar(gx);
    c.Label.String = "People inside a zone (% of the PEA)";
    clim(gx, [0 100]);
end
for j = find(zones.mitigation == opts.lead_mitigation).'
    geoplot(gx, zones.polygon{j}(:, 1), zones.polygon{j}(:, 2), "k-", LineWidth=1.5);
end
title(gx, extra + "Share of each PEA's people inside a zone (" + replace(opts.lead_mitigation, "_", " ") + ")");
exportgraphics(fig, files(2), Resolution=150);
end
