function part3_result = part3_mitigation_site_rev1(app, rev_folder, cell_sim_data, label, opts)
%PART3_MITIGATION_SITE_REV1 Part 3 for one site: mitigation tiers inside Part 2's zone, the check, and a zone for each tier.
%   part3_result = PART3_MITIGATION_SITE_REV1(app, rev_folder,
%       cell_sim_data, label) reads the site's Part 2 result and the run's
%   reductions (mitigation_dB.mat in the Rev folder, from the workbook). A
%   site with an array_mitigation of its own uses that (site_reductions_rev1).
%   Part 2 turns off the towers on its list. Part 3 finds, inside Part 2's
%   distance, a set of smaller changes that also protects the site: each
%   tower is off, or gets one of the reductions, or doesn't change
%   (aggregate_mitigation_list_rev1). It checks the aggregate of every
%   tower at its new EIRP with every set of draws, and adds list margin
%   0.1 dB at a time until every set passes
%   (aggregate_mitigation_check_rev1). Then it draws a zone around the
%   towers of each tier (mitigation_zone_rev1).
%
%   A tier isn't what a tower "needs". It is one way to share the work,
%   and it depends on the list of reductions. Far fewer towers go off than
%   in Part 2, and many more get a reduction, because a tower that is only
%   reduced still adds power, and other towers make up for it.
%
%   It saves <rev_folder>/<label>/<label>_part3_result.mat, which Part 0
%   deletes when it recomputes the site. The struct holds
%     site_label, status
%       "mitigated"            the tiers below protect the site
%       "no_mitigation_found"  2 dB more list margin wasn't enough: the
%                              list is Part 2's own, which passes
%       "no_zone_needed"       Part 2's zone is 0 km
%       "not_protected"        Part 2 found no distance
%       "skipped"              nothing to share out: the list of reductions
%                              holds only 0 dB, the run is for handsets, or
%                              Part 2 turned off everything inside its
%                              distance (tf_full_turnoff). notes says which
%     part2_zone_km
%     reductions_db   the reductions, largest first, ending in 0
%     tier_names      "off", then "30dB" and so on, then "none"
%     tier_towers     towers in each of those tiers, among the towers
%                     inside the zone. A tower counts once, at its largest
%                     reduction
%     n_inside, n_off, n_changed
%     margin_used_db  list margin added to move_list_margin. 0 as a rule.
%                     NaN with Part 2's list
%     move_list_margin_db   the list margin in all
%     reduction       table, one row for each tower that changes: id,
%                     latitude, longitude, dist_km (to its nearest
%                     antenna), and reduction_db (Inf for off)
%     tier_n          antennas by tiers: the towers that each antenna's own
%                     count puts in each tier
%     level_dbm       antennas by criteria by sets: the percentile of the
%                     aggregate with the list. pass: 1 by sets.
%                     over_limit_db: the worst level less its limit
%     fresh_level_dbm, fresh_over_limit_db   the same with Monte Carlo step
%                     3's draws, which nothing was chosen on. Information
%                     only
%     tried           table: each list margin tried, with towers off,
%                     towers changed, pass for each set, and over_limit_db
%     zones           table, one row for off and for each reduction above
%                     0: name, mitigation_db, n_towers (towers with that
%                     reduction or more), n_tier, max_km, hull, azimuth,
%                     and the validity columns of mitigation_zone_rev1. A
%                     zone holds every tower that gets that much or more,
%                     and the antennas, so the zones are nested, inside
%                     Part 2's distance
%     limit_dbm, percentile, margin, notes
%     record          key, part2_key (Part 2's result that this was made
%                     from), the reductions, the code's hash, and more
%   For viewing, it writes <label>_part3_zones.kml and, with tf_maps,
%   <label>_part3_map.png, marked DRAFT//PRE-DECISIONAL. They are made from
%   the saved result, and made again when they are missing. A new result
%   first deletes the old ones, so they never show another result (RT-211).
%
%   The size of a middle tier isn't a firm number (RT-212). Once the site is
%   near its limit, the count is 0 in some iterations and "all that are left"
%   in the rest, and prctile takes the middle of the two values at the
%   percentile. So a tier can take about half of what is left. The off tier,
%   the largest reduction, and the total that change are stable, and every
%   list is checked. Other draws change the middle tiers.
%
%   Same draws as Part 2. The list uses step 1's draws and the check step
%   2's, with Part 2's keys. So reductions of 0 only give Part 2's own
%   list, and the check of Part 2's list here must give Part 2's level, or
%   the run stops.
%
%   Part 2 first. This calls part2_aggregate_site_rev1, which returns the
%   saved result when it is current, and computes the site when it isn't.
%
%   Name-value options. None changes a result
%     workers      parfor workers (0)
%     num_chunks   mc_chunk_ranges_rev1's rule by default
%     tf_recalc    true deletes the saved result and chunks, and starts
%                  over. Use it only when no other server is in the folder
%     save_result  false neither reads nor writes the result file, and
%                  writes no KML or map
%     tf_maps      true also writes the map (default false)
%
%   Files. Chunks go in <rev_folder>/<label>/part3_<key>/, one folder for
%   each set of draws. The key covers Part 2's key for the set and Part 3's
%   code, and each file name holds a hash of what the chunk was computed
%   for. Several servers can run one site, and a killed run goes on from
%   its finished chunks, as in Part 2.
%
%   Errors: agg:Part3Inputs, agg:Part3, and Part 2's.
%
%   Library: part2_aggregate_site_rev1, mc_site_tables_rev1,
%   mc_draw_key_rev1, aggregate_mitigation_check_rev1,
%   mitigation_zone_rev1, aggregate_zone_kml_rev1, part0_code_sha256_rev1,
%   part0_site_folder_rev1, save_atomic_rev1, stable_hash_rev1
%   (matlab_single_entry). Built-ins: scircle1, geoscatter, geoplot,
%   exportgraphics.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app
    rev_folder (1, 1) string {mustBeFolder}
    cell_sim_data cell {must_be_cell_sim_data_rev1(cell_sim_data, "base_protection_pts")}
    label (1, 1) string {mustBeNonzeroLengthText}
    opts.workers (1, 1) double {mustBeInteger, mustBeNonnegative} = 0
    opts.num_chunks (1, :) double {mustBeInteger, mustBePositive} = []
    opts.save_result (1, 1) logical = true
    opts.tf_recalc (1, 1) logical = false
    opts.tf_maps (1, 1) logical = false
end
rev_folder = strip(rev_folder, "right", filesep);
started = tic;
folder = part0_site_folder_rev1(rev_folder, label);
m = reductions_of(app, rev_folder, cell_sim_data, label);
[code, code_files] = part0_code_sha256_rev1(fileparts(mfilename("fullpath")), ["aggregate_mitigation_check_rev1"; ...
    "aggregate_mitigation_list_rev1"; "aggregate_zone_kml_rev1"; "mc_tier_count_rev1"; "mc_tier_power_rev1"; "mitigation_zone_rev1"; ...
    "must_be_lat_lon_rev1"; "must_have_columns_rev1"; "part3_mitigation_site_rev1"; "site_reductions_rev1"]);
file = fullfile(folder, label + "_part3_result.mat");
header = string(cell_sim_data(1, :));
row = find(string(cell_sim_data(2:end, 1)) == label) + 1;
if ~isscalar(row)
    error("agg:Part3Inputs", "%s: it has %d rows in cell_sim_data.", label, numel(row));
end
pts = double(cell_sim_data{row, header == "base_protection_pts"});
empty = struct(site_label=label, status="skipped", part2_zone_km=NaN, reductions_db=m(:), tier_names=tier_names_of(m), ...
    tier_towers=NaN(1, numel(m) + 1), n_inside=NaN, n_off=NaN, n_changed=NaN, margin_used_db=NaN, move_list_margin_db=NaN, ...
    reduction=table(Size=[0 5], VariableTypes=repmat("double", 1, 5), VariableNames=["id", "latitude", "longitude", "dist_km", "reduction_db"]), ...
    tier_n=[], level_dbm=[], pass=[], over_limit_db=NaN, fresh_level_dbm=[], fresh_over_limit_db=NaN, tried=table(), zones=table(), ...
    limit_dbm=[], percentile=[], margin=NaN, notes=strings(0, 1));
record = struct(key="", part2_key="", reductions_db=m(:), code_sha256=code, code_files=code_files, matlab=string(version), computer=string(computer));

% BRANCH: Part 3 runs for towers only, with a reduction above 0 dB, and when Part 2 made a turnoff list
skip = "";
if isequal(m, 0)                                   % nothing to do, as in the old wrapper. Part 2 isn't needed
    skip = "the site's only reduction is 0 dB (array_mitigation), so Part 3 is skipped";
elseif any(header == "tx_source") && startsWith(string(cell_sim_data{row, header == "tx_source"}), "ue_")
    skip = "Part 3 is for towers. This run is for handsets, so it is skipped";
elseif any(header == "tf_full_turnoff") && double(cell_sim_data{row, header == "tf_full_turnoff"}) == 1
    skip = "Part 2 turned off every tower inside its distance (tf_full_turnoff), so there is no list to share out, and Part 3 is skipped";
end
if skip ~= ""
    record.key = string(stable_hash_rev1({'skipped', char(skip), char(code)}));
    part3_result = empty;
    part3_result.record = record;
    part3_result.notes = skip;
    if opts.save_result && isempty(finished(file, record.key))
        drop_views(folder, label);
        save_atomic_rev1(file, struct(part3_result=part3_result, part3_run=struct(seconds=toc(started), finished=datetime("now", TimeZone="UTC"), workers=opts.workers)));
    end
    return
end

part2 = part2_aggregate_site_rev1(app, rev_folder, cell_sim_data, label, workers=opts.workers, num_chunks=opts.num_chunks);
settings = struct(step_db=0.1, max_extra_db=2);    % decision D3 of the plan
% CACHE: the result carries this hash of Part 2's result, the reductions, the settings, and the code
record.key = string(stable_hash_rev1({char(part2.record.key), m, settings, char(code)}));
record.part2_key = part2.record.key;
set_key = arrayfun(@(k) string(stable_hash_rev1({char(k), char(code)})), part2.record.set_key);
chunk_folder = fullfile(folder, "part3_" + set_key);
if opts.tf_recalc
    if isfile(file)
        delete(file);
    end
    for f = chunk_folder(isfolder(chunk_folder))
        rmdir(f, "s");
    end
end
if opts.save_result
    part3_result = finished(file, record.key);
    if ~isempty(part3_result)
        views(folder, label, part3_result, pts, opts.tf_maps);
        return
    end
end

part3_result = empty;
part3_result.status = part2.status;
part3_result.part2_zone_km = part2.zone_km;
part3_result.limit_dbm = part2.limit_dbm;
part3_result.percentile = part2.percentile;
part3_result.margin = part2.margin;
if part2.status == "no_zone_needed"
    part3_result.tier_towers(:) = 0;
    [part3_result.n_inside, part3_result.n_off, part3_result.n_changed] = deal(0);
elseif part2.status == "protected"
    for f = chunk_folder(~isfolder(chunk_folder))
        [~, ~] = mkdir(f);                         % another server might make it first
    end
    [S, R, info] = mc_site_tables_rev1(app, rev_folder, cell_sim_data, label);
    key = mc_draw_key_rev1(app, R.base_seed, R.draw_rev, label, 1:info.mc_draw_sets);
    run_options = arrayfun(@(k) {"workers", opts.workers, "num_chunks", opts.num_chunks, "folder", chunk_folder(k), "file_key", set_key(k)}, ...
        1:info.mc_draw_sets, UniformOutput=false);
    C = aggregate_mitigation_check_rev1(app, S, key, R, part2.zone_km, m, ismember(S.id, part2.off_id), run_options, ...
        step_db=settings.step_db, max_extra_db=settings.max_extra_db);
    if ~same_level(C.part2_level_dbm, part2.zone_level_dbm)
        error("agg:Part3", "%s: Part 3's check of Part 2's list doesn't give Part 2's level. The Part 2 result isn't from these inputs: run Part 2 again with tf_recalculate.", label);
    end
    red = C.reduction_db;
    inside = any(S.dist_km <= part2.zone_km, 2);
    tiers = [Inf, m(1:end - 1), 0];
    part3_result.status = C.status;
    part3_result.tier_towers = arrayfun(@(v) nnz(inside & red == v), tiers);
    part3_result.n_inside = nnz(inside);
    part3_result.n_off = nnz(isinf(red));
    part3_result.n_changed = nnz(red > 0);
    part3_result.margin_used_db = C.margin_used_db;
    part3_result.move_list_margin_db = R.move_list_margin + C.margin_used_db;
    bs = info.sim_array_list_bs;                   % in S's order
    on_list = red > 0;
    part3_result.reduction = table(S.id(on_list), bs(on_list, 1), bs(on_list, 2), min(S.dist_km(on_list, :), [], 2), red(on_list), ...
        VariableNames=["id", "latitude", "longitude", "dist_km", "reduction_db"]);
    for f = ["tier_n", "level_dbm", "pass", "over_limit_db", "fresh_level_dbm", "fresh_over_limit_db", "tried"]
        part3_result.(f) = C.(f);
    end
    names = tier_names_of(m);
    z = cell(numel(m), 1);
    for t = 1:numel(m)                             % off, then each reduction above 0
        one = mitigation_zone_rev1(app, pts, bs(red >= tiers(t), 1:2));
        z{t} = table(names(t), tiers(t), one.n_towers, nnz(red == tiers(t)), one.max_km, {one.hull}, one.hull_from_azimuth, {one.azimuth}, ...
            one.hull_simple, one.hull_contains_rx, one.azimuth_simple, one.azimuth_contains_rx, VariableNames=["name", "mitigation_db", ...
            "n_towers", "n_tier", "max_km", "hull", "hull_from_azimuth", "azimuth", "hull_simple", "hull_contains_rx", "azimuth_simple", "azimuth_contains_rx"]);
    end
    part3_result.zones = vertcat(z{:});
    part3_result.notes = notes_of(C, part3_result.zones, settings);
    record.set_key = set_key;
    record.settings = settings;
    record.mc_size = R.mc_size;
    record.mc_draw_sets = info.mc_draw_sets;
    record.n_towers = numel(S.id);
elseif part2.status ~= "not_protected"
    error("agg:Part3", "%s: Part 2's status ""%s"" isn't one that Part 3 knows.", label, part2.status);
end
if ~isfield(record, "mc_size")
    record.mc_size = part2.record.mc_size;
end
part3_result.record = record;
if opts.save_result
    other = finished(file, record.key);            % another server might have finished: its file stays
    if ~isempty(other)
        part3_result = other;
    else
        part3_run = struct(seconds=toc(started), finished=datetime("now", TimeZone="UTC"), workers=opts.workers);
        drop_views(folder, label);
        save_atomic_rev1(file, struct(part3_result=part3_result, part3_run=part3_run));
    end
    views(folder, label, part3_result, pts, opts.tf_maps);
end
end

% ------------------------------------------------------------------------
function m = reductions_of(app, rev_folder, cell_sim_data, label)
% The site's reductions, largest first, from cell_sim_data, or from the run
% file in an older folder
file = fullfile(rev_folder, "mitigation_dB.mat");
m = site_reductions_rev1(app, rev_folder, cell_sim_data, label);
if isempty(m)
    error("agg:Part3Inputs", "%s: %s is missing or won't load. Build the Rev folder again (tf_recalculate).", label, file);
end
m = sort(reshape(m, 1, []), "descend");
if isempty(m) || any(~isfinite(m)) || any(m < 0) || m(end) ~= 0 || numel(unique(m)) < numel(m)
    error("agg:Part3Inputs", "%s: its reductions (array_mitigation, or mitigation_dB.mat) must hold reductions of 0 dB or more, with 0 among them and no value twice. They are: %s.", ...
        label, strjoin(compose("%g", m), " "));
end
end

function names = tier_names_of(m)
% "off", "30dB" and so on for the reductions above 0, then "none"
names = ["off", replace(compose("%gdB", m(1:end - 1)), ".", "p"), "none"];
end

function tf = same_level(a, b)
% True when two arrays of levels are the same to 1e-9 dB. -Inf equals -Inf
tf = isequal(size(a), size(b)) && all(a(:) == b(:) | abs(a(:) - b(:)) <= 1e-9);
end

function t = notes_of(C, zones, settings)
% What a reader has to know about the tiers, one string each
t = strings(0, 1);
if C.status == "no_mitigation_found"
    t(end + 1, 1) = sprintf("no list of reductions protects the site with up to %g dB more list margin, so the list is Part 2's own", settings.max_extra_db);
elseif C.margin_used_db > 0
    t(end + 1, 1) = sprintf("the first list was %.3f dB over the limit for a set of draws, so the list has %g dB more margin", C.tried.over_limit_db(1), C.margin_used_db);
end
bad = zones.n_towers > 0 & ~(zones.hull_simple & zones.hull_contains_rx);
if any(bad)
    t(end + 1, 1) = "a zone crosses itself or doesn't hold an antenna: " + strjoin(zones.name(bad), ", ");
end
end

function r = finished(file, key)
% The saved result, or [] when there is none for these inputs
r = [];
if isfile(file)
    try
        r = load(file, "part3_result").part3_result;
        if r.record.key ~= key
            r = [];
        end
    catch
        r = [];                                    % damaged: it is computed and saved again
    end
end
end

% ------------------------------------------------------------------------
function drop_views(folder, label)
% The KML and the map of an earlier result
for f = fullfile(folder, label + ["_part3_zones.kml", "_part3_map.png"])
    if isfile(f)
        delete(f);
    end
end
end

function views(folder, label, r, pts, tf_maps)
% The KML and the map of a saved result, when they aren't there yet. Each
% goes into place in one rename, so two servers can write the same file
z = r.zones;
if isempty(z) || ~any(z.n_towers > 0)
    return
end
kml = fullfile(folder, label + "_part3_zones.kml");
circle = circle_of(pts, r.part2_zone_km);
if ~isfile(kml)
    has = z.n_towers > 0;
    id = [z.name(has) + " hull"; z.name(has) + " azimuth"; "Part 2 distance"];
    text = [repmat(z.n_towers(has) + " towers get this much or more, farthest " + compose("%.1f", z.max_km(has)) + " km", 2, 1); r.part2_zone_km + " km"];
    aggregate_zone_kml_rev1(1, table(label + " " + id, [z.hull(has); z.azimuth(has); {circle}], text, VariableNames=["zone_id", "polygon", "description"]), kml);
end
png = fullfile(folder, label + "_part3_map.png");
if tf_maps && ~isfile(png)
    fig = figure(Visible="off", Theme="light", Position=[100 100 1100 800]);
    done = onCleanup(@() close(fig));
    gx = geoaxes(fig);
    geobasemap(gx, "darkwater");
    hold(gx, "on");
    colors = turbo(max(height(z), 2));
    geoplot(gx, circle(:, 1), circle(:, 2), "k--", LineWidth=1, DisplayName="Part 2 distance, " + r.part2_zone_km + " km");
    for k = height(z):-1:1                         % the off tier on top
        in = r.reduction.reduction_db == z.mitigation_db(k);
        if any(in)
            geoscatter(gx, r.reduction.latitude(in), r.reduction.longitude(in), 6, colors(k, :), "filled", DisplayName=z.name(k) + ": " + nnz(in) + " towers");
        end
        if z.n_towers(k) > 0
            geoplot(gx, z.hull{k}(:, 1), z.hull{k}(:, 2), "-", Color=colors(k, :), LineWidth=1.5, HandleVisibility="off");
        end
    end
    geoscatter(gx, pts(:, 1), pts(:, 2), 60, "k", "p", "filled", DisplayName="antenna");
    legend(gx, Location="southoutside", Orientation="horizontal", NumColumns=3);
    title(gx, replace(label, "_", " ") + ": Part 3 mitigation tiers and the hull of each");
    part = fullfile(folder, label + "_part3_map_" + char(java.util.UUID.randomUUID) + ".part.png");
    exportgraphics(fig, part, Resolution=150);
    movefile(part, png, "f");
end
end

function p = circle_of(pts, km)
% Closed [lat lon] polygon km from the antennas on the WGS84 ellipsoid: the
% hull of the circles when there are several, as in aggregate_zone_table_rev1
[lat, lon] = scircle1(pts(:, 1), pts(:, 2), repmat(km, height(pts), 1), [], wgs84Ellipsoid("km"), "degrees", 361);
p = [lat(:), lon(:)];
if height(pts) > 1
    p = p(convhull(p(:, 2), p(:, 1)), :);
end
p(end, :) = p(1, :);
end
