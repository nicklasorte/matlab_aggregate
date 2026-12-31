function out = aggregate_example_rev1(app, rev_folder, cell_sim_data, label, opts)
%AGGREGATE_EXAMPLE_REV1 An example calculation of the zone search, for one site: table, maps, and CDFs.
%   out = AGGREGATE_EXAMPLE_REV1(app, rev_folder, cell_sim_data, label)
%   shows how the binary search found the site's zone. It reads the site's
%   Part 2 result and writes, in <rev_folder>/<label>/example/,
%     <label>_example_table.xlsx     one row for each distance that the
%                                    search tried: the turnoff list size and
%                                    the I/N at the percentile
%     <label>_example_map_<km>km.png the towers: red is off, green is inside
%                                    the distance and on, blue is outside it.
%                                    The magenta circle is the distance, and
%                                    the dashed circle is the search radius
%     <label>_example_cdf_<km>km.png the aggregate I/N of every iteration
%   The maps and CDFs are at the longest distance, 0 km, the middle of the
%   first search step, and the zone.
%
%   Part 2 searches once for each set of draws. This shows the first set
%   whose own zone is the site's zone. Part 2 doesn't keep each iteration,
%   so this runs that set's draws again at the plotted distances, and stops
%   when a list size or level differs from the saved result.
%   Several antennas: the I/N is the highest of them, and the CDF is that
%   antenna's. With a second criterion, this shows the first one.
%
%   Output struct: draw_set, table (distance_km, turnoff_list_size, in_db,
%   meets_limit, is_zone), plots (distance_km, off, draws_in_db), and files.
%
%   Name-value options
%     folder    where the files go
%     basemap   "streets-light" (from the internet), or "darkwater", which
%               ships with MATLAB
%     workers   parfor workers (0). It changes no result
%
%   Errors: agg:Example (no protected Part 2 result, or draws that don't
%   give the saved result).
%
%   Library: mc_site_tables_rev1, mc_draw_key_rev1,
%   aggregate_turnoff_list_rev1, aggregate_check_rev1. Built-ins: scircle1,
%   geoplot, geobasemap, ecdf, exportgraphics, writetable.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app
    rev_folder (1, 1) string {mustBeFolder}
    cell_sim_data cell {must_be_cell_sim_data_rev1(cell_sim_data, "base_protection_pts")}
    label (1, 1) string {mustBeNonzeroLengthText}
    opts.folder (1, 1) string = ""
    opts.basemap (1, 1) string = "streets-light"
    opts.workers (1, 1) double {mustBeInteger, mustBeNonnegative} = 0
end
file = fullfile(rev_folder, label, label + "_part2_result.mat");
if ~isfile(file)
    error("agg:Example", "%s has no Part 2 result: run Part 2 first.", label);
end
r = load(file, "part2_result").part2_result;
if r.status ~= "protected"
    error("agg:Example", "%s has no zone to show: its status is %s.", label, r.status);
end
own = [r.sets.zone_km];
m = find(own == max(own), 1);                      % the site's zone, unless Part 2 moved it out
s = r.sets(m);

% ---- The table: the search's own distances
tried = ismember(s.distance_km, s.visited_km);
[in_db, antenna] = max(s.in_db(:, :, 1), [], 2);
t = table(s.distance_km(tried), s.n_off(tried), in_db(tried), s.pass(tried), s.distance_km(tried) == s.zone_km, ...
    VariableNames=["distance_km", "turnoff_list_size", "in_db", "meets_limit", "is_zone"]);

% ---- The same draws again, at the plotted distances
[S, R, info] = mc_site_tables_rev1(app, rev_folder, cell_sim_data, label);
key = mc_draw_key_rev1(app, R.base_seed, R.draw_rev, label, m);
top = max(t.distance_km);
middle = t.distance_km(find(t.distance_km <= top/2, 1, "last"));
km = unique([top; 0; middle; s.zone_km], "stable");
T = aggregate_turnoff_list_rev1(app, S, key, R, km, workers=opts.workers);
[~, at] = ismember(km, T.distance_km);
off = T.off(:, at);
C = aggregate_check_rev1(app, S, key, R, off, workers=opts.workers);
[~, k] = ismember(km, s.distance_km);
if ~isequal(sum(off, 1).', s.n_off(k)) || any(abs(C.level_dbm(:) - reshape(s.level_dbm(k, :, :), [], 1)) > 1e-9)
    error("agg:Example", "%s: the draws don't give the saved Part 2 result. The inputs or the code changed: run Part 2 again.", label);
end
% EQ: I/N (dB) = aggregate (dBm) - limit (dBm) + I/N limit (dB)
draws = arrayfun(@(j) C.agg_dbm(:, j, antenna(k(j))) - R.limit_dbm(1) + R.in_ratio_db(1), 1:numel(km), UniformOutput=false).';

% ---- Files
folder = opts.folder;
if folder == ""
    folder = fullfile(rev_folder, label, "example");
end
if ~isfolder(folder)
    mkdir(folder);
end
what = "tower";
header = string(cell_sim_data(1, :));
row = cell_sim_data([false; string(cell_sim_data(2:end, 1)) == label], :);
if any(header == "tx_source") && startsWith(string(row{header == "tx_source"}), "ue_")
    what = "handset";
end
files = fullfile(folder, label + ["_example_table.xlsx"; compose("_example_map_%gkm.png", km); compose("_example_cdf_%gkm.png", km)]);
if isfile(files(1))
    delete(files(1));
end
words = ["no"; "yes"];
writetable(table(t.distance_km, t.turnoff_list_size, round(t.in_db, 2), words(1 + t.meets_limit), words(1 + t.is_zone), ...
    VariableNames=["Distance (km)", "Turnoff List Size", "I/N (dB)", "Meets the limit", "Zone"]), files(1));       % 2 decimals for the reader. out.table keeps them all

pts = double(row{header == "base_protection_pts"});
place = regexprep(replace(label, "_", " "), "([a-z])([A-Z])", "$1 $2");       % BigTown_1: Big Town 1
fig = figure(Visible="off", Theme="light", Position=[100 100 1100 850]);
done = onCleanup(@() close(fig));
for j = 1:numel(km)
    clf(fig);
    draw_map(fig, info.sim_array_list_bs(:, 1:2), S.dist_km, off(:, j), pts, km(j), R.sim_radius_km, opts.basemap, what);
    title(gca, sprintf("%s, %g km: I/N %.2f dB, %d of %d %ss off", place, km(j), in_db(k(j)), nnz(off(:, j)), height(off), what));
    exportgraphics(fig, files(1 + j), Resolution=200);
end
fig.Position(3:4) = [800 600];
for j = 1:numel(km)
    clf(fig);
    draw_cdf(fig, draws{j}, in_db(k(j)), R.in_ratio_db(1), R.percentile(1));
    title(gca, sprintf("%s, %g km: aggregate CDF, %d iterations", place, km(j), R.mc_size));
    exportgraphics(fig, files(1 + numel(km) + j), Resolution=200);
end
out = struct(draw_set=m, table=t, plots=struct(distance_km=km, off={num2cell(off, 1).'}, draws_in_db={draws}), files=files);
end

% ------------------------------------------------------------------------
function draw_map(fig, tower, dist_km, off, pts, km, radius_km, basemap, what)
% One map: each tower by its state, the distance, and the search radius
gx = geoaxes(fig);
geobasemap(gx, basemap);
hold(gx, "on");
inside = any(dist_km <= km, 2);
kinds = {~inside & ~off, [0 0 1], "Outside the distance: on"; inside & ~off, [0 0.75 0], "Inside: on"; off, [0.9 0 0], "Inside: off"};
h = gobjects(1, 0);
for g = 1:3
    z = kinds{g, 1};
    geoplot(gx, tower(z, 1), tower(z, 2), ".", Color=kinds{g, 2}, MarkerSize=5);
    h(end + 1) = geoplot(gx, NaN, NaN, ".", Color=kinds{g, 2}, MarkerSize=18, ...      % a dot that shows in the legend
        DisplayName=sprintf("%s (%d %ss)", kinds{g, 3}, nnz(z), what)); %#ok<AGROW> five entries
end
[lat, lon] = scircle1(pts(:, 1), pts(:, 2), repmat(radius_km, height(pts), 1), [], wgs84Ellipsoid("km"), "degrees", 361);
c = geoplot(gx, lat, lon, "--", Color=[0 0 0.8], LineWidth=1.5, DisplayName=sprintf("Search radius, %g km", radius_km));
h(end + 1) = c(1);
if km > 0
    [lat, lon] = scircle1(pts(:, 1), pts(:, 2), repmat(km, height(pts), 1), [], wgs84Ellipsoid("km"), "degrees", 361);
    c = geoplot(gx, lat, lon, "-", Color=[1 0 1], LineWidth=2, DisplayName=sprintf("Distance, %g km", km));
    h(end + 1) = c(1);
end
h(end + 1) = geoplot(gx, pts(:, 1), pts(:, 2), "kx", MarkerSize=9, LineWidth=2, DisplayName="Receiver");
legend(gx, h, Location="southoutside", NumColumns=3);
end

function draw_cdf(fig, x, value, limit, percentile)
% One CDF of the aggregate I/N (dB), with the limit and the percentile
ax = axes(fig);
hold(ax, "on");
x = x(isfinite(x));                                % -Inf: every transmitter is off
if ~isempty(x)
    [f, v] = ecdf(x);
    stairs(ax, v, f, "-", Color=[0 0 0.8], LineWidth=2, DisplayName="Aggregate I/N");
end
xline(ax, limit, "-", Color=[0.9 0 0], LineWidth=2, DisplayName=sprintf("Limit, %g dB", limit));
if isfinite(value)
    xline(ax, value, ":", Color=[0.9 0 0], LineWidth=2, DisplayName=sprintf("%g%% value, %.2f dB", percentile, value));
end
yline(ax, percentile/100, "--", Color=[0.25 0.25 0.25], LineWidth=1.5, DisplayName=sprintf("%g%%", percentile));
edge = [x; limit];
room = max(0.05*range(edge), 0.5);
xlim(ax, [min(edge) - room, max(edge) + room]);
ylim(ax, [0 1]);
grid(ax, "on");
xlabel(ax, "I/N (dB)");
ylabel(ax, "Cumulative probability");
legend(ax, Location="southoutside", Orientation="horizontal");
end
