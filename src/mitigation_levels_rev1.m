function out = mitigation_levels_rev1(app, rev_folder, cell_sim_data, levels_db, out_folder, opts)
%MITIGATION_LEVELS_REV1 What each amount of mitigation buys: base stations off, distance, and people, one level at a time.
%   out = MITIGATION_LEVELS_REV1(app, rev_folder, cell_sim_data, levels_db,
%       out_folder) answers one question for each level, such as 0:10:30:
%   when every tower inside Part 2's distance can lower its EIRP by that
%   much, and by no other amount, which ones still have to turn off?
%     0 dB       Part 2's turnoff list
%     M dB       Part 3 with the reductions [0 M] (part3_mitigation_site_rev1).
%                Its off tier is the answer. The aggregate check includes the
%                towers that stay on with M dB less, so each level protects
%                the site
%   This is the layout of the mitigation tables in NTIA Report 24-01. Part
%   3's own tiers are another thing: one plan that mixes the levels.
%
%   A site that Part 3 can't protect with [0 M] keeps Part 2's list, and
%   note says so. Sites need a protected Part 2 result, or it is computed.
%
%   Output struct
%     sites       one row for each site and level: data_label1,
%                 mitigation_db, n_off, n_reduced (towers that stay on with
%                 the reduction), max_km (the farthest tower off),
%                 population (inside the outline of the towers off), note
%     nationwide  mitigation_db, population inside any outline, and
%                 availability, the share of people outside
%     pea         each PEA with people inside an outline at any level, the
%                 largest first: name, number, population, and the
%                 availability at each level
%     files
%   Files in out_folder: mitigation_levels.xlsx (sheets Sites, Nationwide,
%   and PEA), mitigation_levels_map.png, and part4_mitigation_levels, with
%   everything that part4_population_rev1 writes, for each level.
%
%   Name-value options: workers and census, as in Parts 3 and 4, and
%   basemap, as in aggregate_example_rev1.
%
%   Errors: agg:Levels (levels without 0, or twice the same), and Part 3's.
%
%   Library: part2_aggregate_site_rev1, part3_mitigation_site_rev1,
%   mitigation_zone_rev1, part4_population_rev1.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app
    rev_folder (1, 1) string {mustBeFolder}
    cell_sim_data cell {must_be_cell_sim_data_rev1(cell_sim_data, "base_protection_pts")}
    levels_db (1, :) double {mustBeNonnegative, mustBeFinite}
    out_folder (1, 1) string
    opts.workers (1, 1) double {mustBeInteger, mustBeNonnegative} = 0
    opts.census struct = struct([])
    opts.basemap (1, 1) string = "streets-light"
end
levels = unique(levels_db);
if numel(levels) < numel(levels_db) || levels(1) ~= 0
    error("agg:Levels", "The levels must hold 0 dB, and none of them twice.");
end
header = string(cell_sim_data(1, :));
label = string(cell_sim_data(2:end, 1));
col = find(header == "array_mitigation", 1);
if isempty(col)                                    % a Rev folder from before the column
    col = numel(header) + 1;
    cell_sim_data(:, col) = [{'array_mitigation'}; repmat({0}, numel(label), 1)];
end
if ~isfolder(out_folder)
    mkdir(out_folder);
end

rows = cell(0, 8);
for k = 1:numel(label)
    part2 = part2_aggregate_site_rev1(app, rev_folder, cell_sim_data, label(k), workers=opts.workers);
    if part2.status ~= "protected"
        rows(end + 1, :) = {label(k), 0, 0, 0, NaN, zeros(0, 2), part2.status, false}; %#ok<AGROW> a few sites
        continue
    end
    pts = double(cell_sim_data{k + 1, header == "base_protection_pts"});
    z = mitigation_zone_rev1(app, pts, part2.turnoff_list_bs(:, 1:2));
    rows(end + 1, :) = {label(k), 0, z.n_towers, 0, z.max_km, z.hull, "", true}; %#ok<AGROW>
    for m = levels(2:end)
        cell_sim_data{k + 1, col} = [0 m];
        r = part3_mitigation_site_rev1(app, rev_folder, cell_sim_data, label(k), workers=opts.workers, save_result=false);
        if r.status == "mitigated"
            off = r.zones(r.zones.name == "off", :);
            rows(end + 1, :) = {label(k), m, r.n_off, r.n_changed - r.n_off, off.max_km, off.hull{1}, "", true}; %#ok<AGROW>
        else
            rows(end + 1, :) = {label(k), m, z.n_towers, 0, z.max_km, z.hull, r.status + ": Part 2's list", true}; %#ok<AGROW>
        end
        fprintf("%s, %g dB: %d off, %.0f km\n", label(k), m, rows{end, 3}, rows{end, 5});
    end
end
number = @(c) reshape(double([rows{:, c}]), [], 1);
t = table(string(rows(:, 1)), number(2), number(3), number(4), number(5), rows(:, 6), string(rows(:, 7)), number(8) == 1, ...
    VariableNames=["data_label1", "mitigation_db", "n_off", "n_reduced", "max_km", "polygon", "note", "protected"]);
t.max_km(t.n_off == 0 & t.protected) = 0;

% ---- The people, with Part 4
n = height(t);
name = compose("%gdB", t.mitigation_db);
status = repmat("protected", n, 1);
status(~t.protected) = t.note(~t.protected);
zones = table(t.data_label1, t.data_label1, repmat("levels", n, 1), name, t.mitigation_db, repmat("hull", n, 1), status, t.protected, ...
    t.max_km, t.n_off, t.polygon, t.note, VariableNames=["data_label1", "site_id", "source", "mitigation", "mitigation_db", "shape", ...
    "status", "in_total", "distance_km", "n_towers", "polygon", "note"]);
zones = zones(t.protected, :);
if isempty(zones)
    error("agg:Levels", "No site has a zone.");
end
people = part4_population_rev1(app, out_folder, {}, zones=zones, name="part4_mitigation_levels", tag="levels", census=opts.census, tf_maps=false);
t.population = NaN(n, 1);
t.population(t.protected) = people.zones.population;
sites = t(:, ["data_label1", "mitigation_db", "n_off", "n_reduced", "max_km", "population", "note"]);

[~, k] = ismember(compose("%gdB", levels), people.summary.mitigation);
% EQ: availability = 1 - people inside any outline / all people. OUTPUT: a person inside two outlines counts once
nationwide = table(levels.', people.summary.encumbered_population(k), 1 - people.summary.encumbered_fraction(k), ...
    VariableNames=["mitigation_db", "population_inside", "availability"]);

free = [];
for j = 1:numel(levels)
    p = readtable(fullfile(people.folder, people.summary.folder(k(j)), "PEA_2Col_" + compose("%gdB_hull_levels", levels(j)) + ".xlsx"), TextType="string");
    free(:, j) = p.Unencumbered; %#ok<AGROW> a few levels
end
touched = any(free < 1, 2);
pea = [p(touched, ["PEA_Name", "PEA_Number", "PEA_Population"]), ...
    array2table(free(touched, :), VariableNames=compose("Available_%gdB", levels))];
pea = sortrows(pea, "PEA_Population", "descend");

% ---- Files
files = fullfile(out_folder, ["mitigation_levels.xlsx"; "mitigation_levels_map.png"]);
if isfile(files(1))
    delete(files(1));
end
writetable(sites, files(1), Sheet="Sites");
writetable(nationwide, files(1), Sheet="Nationwide");
writetable(pea, files(1), Sheet="PEA");
draw_map(t, levels, files(2), opts.basemap);
out = struct(sites=sites, nationwide=nationwide, pea=pea, files=files);
end

% ------------------------------------------------------------------------
function draw_map(t, levels, file, basemap)
% The outlines, the smallest level first, so the smaller ones are on top
fig = figure(Visible="off", Theme="light", Position=[100 100 1100 850]);
done = onCleanup(@() close(fig));
gx = geoaxes(fig);
geobasemap(gx, basemap);
hold(gx, "on");
color = plasma_like(numel(levels));
h = gobjects(1, 0);
for j = 1:numel(levels)
    for k = find(t.mitigation_db == levels(j) & t.protected & ~cellfun(@isempty, t.polygon)).'
        [lat, lon] = deal(t.polygon{k}(:, 1), t.polygon{k}(:, 2));
        [lon, lat] = poly2cw(lon, lat);
        geoplot(gx, geopolyshape(lat, lon), FaceColor=color(j, :), FaceAlpha=0.45, EdgeColor=0.6*color(j, :), LineWidth=1);
    end
    h(end + 1) = geoplot(gx, NaN, NaN, "s", MarkerSize=12, MarkerFaceColor=color(j, :), MarkerEdgeColor=0.6*color(j, :), ...
        DisplayName=sprintf("%g dB", levels(j))); %#ok<AGROW> a few levels
end
l = legend(gx, h, Location="southoutside", Orientation="horizontal");
title(l, "Mitigation");
title(gx, "Outline of the base stations that turn off, by mitigation");
exportgraphics(fig, file, Resolution=200);
end

function c = plasma_like(n)
% Dark blue to yellow, in the order of the levels. MATLAB has no plasma map
anchor = [0.05 0.03 0.53; 0.55 0.05 0.65; 0.86 0.35 0.41; 0.99 0.68 0.20; 0.94 0.98 0.13];
c = interp1(linspace(0, 1, 5), anchor, linspace(0, 0.9, n));
end
