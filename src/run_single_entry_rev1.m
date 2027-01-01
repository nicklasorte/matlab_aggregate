function result = run_single_entry_rev1(app, s, in)
%RUN_SINGLE_ENTRY_REV1 The single-entry run of run_aggregate_rev1: zones around each site where one tower alone exceeds the limit.
%   result = RUN_SINGLE_ENTRY_REV1(app, s, in) takes the runner's settings s
%   and the workbook in (read_aggregate_workbook_rev1). It goes through the
%   shared parts of matlab_single_entry:
%     init   the Rev folder (init_aggregate_rev_folder_rev1, pipeline
%            single_entry): <parent of rev_folder>/single_entry/Rev<number>.
%            Both runs have files with the same names, so each has a folder
%     part0  a grid of possible towers around each site
%            (part0_sim_points_rev15), on land in the United States only
%            (single_entry_land_points_rev1). It needs the terrain tiles
%     part1  path loss and clutter, for every percentage in single_reliability
%     part2  a zone and its population for each percentage and each EIRP
%            reduction in array_mitigation
%            (part2_bugsplat_maps_azimuth_radial_multi_pop2023_geoplot_rev16)
%   With tx_source ue_grid the transmitter is one handset, not one tower
%   (single_entry_cell_sim_data_rev1).
%   s.stop_after "part3" and "part4" end after part2. s.tf_recalculate and
%   s.check_only work as in run_aggregate_rev1.
%
%   result: stopped_after, rev_folder, cell_sim_data, summary (one row for each
%   site), and after part2 zones, one row for each site, reduction, and
%   percentage: n_points (grid points over the limit), farthest_km (the
%   farthest edge of the radial zone), population (inside it), nearest_km (the grid
%   point closest to the site), and boundary: "insufficient" when the zone reaches
%   the search radius, and "under_nearest" when no grid point is over the limit.
%   Then the zone is smaller than nearest_km, not proven to be zero. It is also written to
%   single_entry_zones.csv in the Rev folder.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app
    s (1, 1) struct {must_have_fields_rev1(s, ["workbook", "rev_folder", "terrain_folder", "workers", "check_only", "stop_after", "tf_recalculate"])}
    in (1, 1) struct {must_have_fields_rev1(in, ["Run", "Locations", "Points", "Satellites", "Selectivity"])}
end
steps = ["read", "init", "part0", "part1", "part2"];
last = min([find(steps == s.stop_after), numel(steps)]);
if s.check_only
    last = 1;
end
redo = @(part) double(ismember(part, s.tf_recalculate));
[parent, leaf] = fileparts(strip(s.rev_folder, "right", filesep));
rev = fullfile(parent, "single_entry", leaf);

[cell_sim_data, ~, fdr] = single_entry_cell_sim_data_rev1(app, in);
header = string(cell_sim_data(1, :));
column = @(name) cell_sim_data(2:end, header == name);
rel = in.Run.single_reliability;
name = "tower";
unit = "dBm/MHz";
if in.Run.tx_source == "ue_grid"
    rel = in.Run.ue_single_reliability;
    name = "handset";
    unit = sprintf("dBm in %g MHz", in.Run.carrier_bw_mhz);
end
one = @(c) cell_sim_data{2, header == c};
t = table(string(column("data_label1")), cell2mat(column("tx_height_m")), fdr.limit_dbm, cell2mat(column("required_pathloss")), ...
    cellfun(@(m) string(strjoin(compose("%g", m), " ")), column("mitigation_dB")), VariableNames=["data_label1", "tx_height_m", "limit_dbm", "required_pathloss_db", "reductions_db"]);
result = struct(stopped_after="read", rev_folder=rev, cell_sim_data={cell_sim_data}, summary=t);
fprintf("\nSingle entry: one possible %s at each grid point, up to %g km apart, within %g km. EIRP %g %s\n", ...
    name, one("grid_spacing"), one("sim_radius_km"), one("bs_eirp_reductions"), unit);
fprintf("%-28s %15s %15s %28s   %s\n", "site", name + " (m)", "limit (dBm)", "path loss at the peak (dB)", "reductions (dB)");
row = table2cell(t).';
fprintf("%-28s %15g %15.2f %28g   %s\n", row{:});
fprintf("ITM time percentages: %d, from %g%% to %g%%. P.2108 clutter, where it applies, is at the same percentage. The limit has the units of the EIRP. A flat receive gain is already taken out of it.\n", numel(rel), min(rel), max(rel));
if last == 1
    return
end

% init
built = init_aggregate_rev_folder_rev1(app, s.workbook, rev, tf_update=~isempty(s.tf_recalculate), pipeline="single_entry");
words = ["Built", "Reusing"];
if ~isempty(built.updated)
    fprintf("Updated %s: %s changed\n", rev, strjoin(built.updated, ", "));
else
    fprintf("%s %s\n", words(1 + built.reused), rev);
end
for f = built.set_aside.'
    fprintf("A site isn't in the run any more. Its folder, with its results, was moved to %s\n", f);
end
file = fullfile(rev, "single_entry_zones.csv");    % the table of an earlier run goes first: it may not hold for the new inputs
if isfile(file)
    delete(file);
end
result.stopped_after = "init";
if last == 2
    return
end

% part0
[~, boundary] = part0_us_boundary_rev1();
land = "land " + boundary + " " + part0_code_sha256_rev1(fileparts(mfilename("fullpath")), ["single_entry_land_points_rev1"; "part0_on_the_sea_rev1"; "part0_us_boundary_rev1"; "must_be_lat_lon_rev1"; "must_have_fields_rev1"]);
p = part0_sim_points_rev15(app, rev, built.cell_sim_data, table(), rev_inputs=part0_rev_inputs_rev1(app, rev), tf_recalc=redo("part0"), ...
    point_filter_fn=@single_entry_land_points_rev1, point_filter_sha=land);
[~, k] = ismember(t.data_label1, p.data_label1);
result.summary.grid_points = p.n_tx(k);
for label = p.data_label1(p.status == "computed").'          % Part 2's files of the old grid
    old = [fullfile(rev, label, label + "_ITM_" + extractAfter(leaf, "Rev") + ["_contour_pop_status.mat", "_zones.mat"]), ...
        fullfile(rev, label, "cell_bound_ITM_" + extractAfter(leaf, "Rev") + "_" + label + ".mat")];
    for f = old(isfile(old))
        delete(f);
    end
end
result.stopped_after = "part0";
fprintf("Part 0: %s\n", strjoin(p.data_label1 + " " + p.n_tx + " grid points (" + p.status + ")", ", "));
if last == 3
    return
end

% part1. It skips a site whose inputs haven't changed
pool = gcp("nocreate");
if ~isempty(pool) && ~isa(pool, "parallel.ThreadPool")
    wait(parfevalOnAll(pool, @setenv, 0, "MATLAB_ITM_TERRAIN_DIR", s.terrain_folder));
end
library = "";
if isfield(s, "pathloss_library")
    library = s.pathloss_library;
end
if library ~= "" && ~redo("part1")
    disp(pathloss_library_copy_rev1(app, library, rev, built.cell_sim_data, "get"))
end
part1_calc_pathloss_clutter2108_dist_max64_rev18(app, char(rev), double(s.workers > 0), max(s.workers, 1), built.cell_sim_data, 0, redo("part1"), 0);
if library ~= ""
    disp(pathloss_library_copy_rev1(app, library, rev, built.cell_sim_data, "put"))
end
result.stopped_after = "part1";
if last == 4
    return
end

% part2
part2_bugsplat_maps_azimuth_radial_multi_pop2023_geoplot_rev16(app, rev, built.cell_sim_data, redo("part2"), 0);
single_entry_record_rev1(app, rev, built.cell_sim_data);           % ties the zones to these inputs, for merge_zones_rev1
% OUTPUT: the radial zone of Part 2. The union uses the convex one (zone_table_single_rev1)
result.zones = zone_table(rev, extractAfter(leaf, "Rev"), t.data_label1);
part = fullfile(rev, "single_entry_zones_" + feature("getpid") + ".part.csv");
writetable(result.zones, part);
opt = javaArray("java.nio.file.CopyOption", 1);
opt(1) = java.nio.file.StandardCopyOption.REPLACE_EXISTING;
java.nio.file.Files.move(java.io.File(char(part)).toPath(), java.io.File(char(file)).toPath(), opt);    % another server may be writing it too
result.stopped_after = "part2";
print_zones(result.zones, file);
end

% ------------------------------------------------------------------------
function z = zone_table(rev, sim_number, labels)
% One row for each site, reduction, and percentage
z = cell(numel(labels), 1);
wgs84 = wgs84Ellipsoid("km");
for k = 1:numel(labels)
    folder = fullfile(rev, labels(k));
    q = load(fullfile(folder, labels(k) + "_ITM_" + sim_number + "_zones.mat"), "zones").zones;
    L = load(fullfile(folder, labels(k) + "_base_protection_pts.mat"), "base_protection_pts").base_protection_pts;
    bs = load(fullfile(folder, labels(k) + "_sim_array_list_bs.mat"), "sim_array_list_bs").sim_array_list_bs;
    near = Inf;
    for p = 1:size(L, 1)
        near = min(near, min(distance(L(p, 1), L(p, 2), bs(:, 1), bs(:, 2), wgs84)));
    end
    far = zeros(height(q), 1);                     % no grid point over the limit: 0 km
    for j = find(q.n_kept > 0).'
        c = q.radial{j};
        d = zeros(size(c, 1), size(L, 1));
        for p = 1:size(L, 1)
            d(:, p) = distance(L(p, 1), L(p, 2), c(:, 1), c(:, 2), wgs84);
        end
        far(j) = max(min(d, [], 2));               % several antennas: from the nearest one
    end
    q.boundary_status(q.n_kept == 0) = "under_nearest";
    z{k} = table(repmat(labels(k), height(q), 1), q.mitigation_dB, q.reliability, q.n_kept, far, q.pop_radial, repmat(near, height(q), 1), q.boundary_status, ...
        VariableNames=["data_label1", "mitigation_dB", "reliability", "n_points", "farthest_km", "population", "nearest_km", "boundary"]);
end
z = vertcat(z{:});
end

function print_zones(z, file)
% The first and last percentage of each site and reduction: the smallest and largest zones
fprintf("\nSingle entry is done. DRAFT//PRE-DECISIONAL\n%-28s %15s %12s %14s %12s %12s\n", "site", "reduction (dB)", "ITM time (%)", "farthest (km)", "people", "boundary");
ends = z(z.reliability == max(z.reliability) | z.reliability == min(z.reliability), :);
row = table2cell(ends(:, ["data_label1", "mitigation_dB", "reliability", "farthest_km", "population", "boundary"])).';
fprintf("%-28s %15g %12g %14.1f %12d %12s\n", row{:});
bad = unique(z.data_label1(z.boundary == "insufficient"));
if ~isempty(bad)
    fprintf("WARNING: a zone reaches the search radius, so it can be larger: %s. Run again with twice the search radius.\n", strjoin(bad, ", "));
end
small = z(z.boundary == "under_nearest", :);
if height(small) > 0
    fprintf("NOTE: %d zone(s) have no grid point over the limit. Each is smaller than the closest grid point (%.1f km at most), not proven to be zero. A smaller spacing can show it.\n", ...
        height(small), max(small.nearest_km));
end
fprintf("Every percentage: %s\n", file);
end
