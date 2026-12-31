function out = part4_population_rev1(app, rev_folder, cell_sim_data, opts)
%PART4_POPULATION_REV1 Part 4: the people who live inside the zones of a run.
%   out = PART4_POPULATION_REV1(app, rev_folder, cell_sim_data) takes every
%   zone of the Rev folder (aggregate_zone_table_rev1) and counts the census
%   tracts whose center is inside, for each mitigation and zone shape:
%   by tract, urban area, and PEA (s5_population_rev1, used as it is).
%   "Inside" follows the old step: a tract counts when
%   its center is inside a zone or on its edge. It doesn't mean that nobody
%   can deploy there.
%
%   It works on Part 2's results alone. Part 3's zones are added when Part 3
%   has run.
%
%   Files, in <rev_folder>/part4_population/. They are results: keep
%   them out of Git
%     zones.csv      one row for each site, mitigation, and shape: the
%                    columns of aggregate_zone_table_rev1 without the
%                    polygon, and tracts and population, the zone's own
%                    count. NaN people means that the site has no result,
%                    not that nobody lives there
%     summary.csv    one row for each mitigation and shape:
%                      mitigation, shape, source, in_total, folder
%                      zones (places with a zone), sites (receivers)
%                      total_population, encumbered_population (inside one
%                      zone or more), exclusive_population (one zone),
%                      overlap_population (two or more), uncovered_population,
%                      encumbered_fraction
%                      sites_left_out: the sites with no zone to count, each
%                      with its status, and note. In a Part 3 row it also
%                      names each site that has a Part 2 distance and no
%                      Part 3 zones: its people are missing from that row.
%                      A site with mitigation off, by input, isn't named.
%                      note gives the number of them
%                    Part 2's distance comes first: it is the coordination
%                    distance. Never add up rows: zones of different
%                    mitigations are nested, so the same people are in
%                    several rows
%     <mitigation>_<shape>/   the five CSV files of s5_population_rev1, and
%                    the old code's Excel tables by PEA and urban area, such
%                    as PEA_2Col (part4_area_tables_rev1)
%     convex_*.xlsx, concave_*.xlsx   the old code's Excel tables of
%                    distance and population for each site
%                    (part4_site_tables_rev1)
%     <mitigation>_<shape>.kml   the zones
%     zone_map.png, pea_map.png  (aggregate_zone_maps_rev1)
%     part4_record.mat   part4_record (key, census, code_sha256, finished,
%                    files) and part4_result (zones and summary)
%
%   Sites that aren't protected. Part 2 found no distance for them, so they
%   have no zone. Their whole search circle is counted in a row of its own,
%   "not_protected", as a lower bound, and they are left out of the other
%   rows, which name them in sites_left_out. The same holds for a site that
%   failed or has no result, which has no circle either.
%
%   Receivers at one place. Each has its own zone and its own row in
%   zones.csv. For the "one zone" and "two or more" numbers, the zones of
%   one site_id are merged first, so a place counts once.
%
%   Name-value options
%     census     the struct that s5_population_rev1 takes. By default the
%                pinned tiger2023 files of census_2020_dataset
%                (part4_census_rev1)
%     site_id    table of data_label1 and site_id: the place of each
%                receiver. By default each receiver is its own place
%     zones      a table of aggregate_zone_table_rev1, to count in place of
%                the Rev folder's sites. cell_sim_data and site_id aren't
%                read then. part4_phases_rev1 uses it for part of the sites,
%                or for sites of several Rev folders
%     name       the results folder ("part4_population"). It has to start
%                with "part4_"
%     tag        the end of the Excel file names. By default the Rev number
%     tf_recalc  true counts again even when nothing changed
%     tf_maps    false writes no maps (default true)
%
%   Stale results. part4_record.mat holds a hash of every zone, the census,
%   the places, and this code. A call with the same hash returns the saved
%   tables (out.reused is true). Anything else counts again, and the old
%   folder is replaced whole, so no file of an earlier count stays.
%   Several servers can call this at once: each writes its own temporary
%   folder, and one of them goes into place.
%
%   Output struct: zones, summary, folder, reused, record.
%
%   Errors: agg:Part4, agg:Part4Census, and those of s5_population_rev1.
%
%   Library: aggregate_zone_table_rev1, part4_census_rev1,
%   part4_area_tables_rev1, part4_site_tables_rev1,
%   aggregate_zone_kml_rev1, aggregate_zone_maps_rev1,
%   part0_code_sha256_rev1, save_atomic_rev1, and s5_population_rev1,
%   s5_tract_zone_rev1, and stable_hash_rev1 (matlab_single_entry).
%   Built-ins: polyshape, union, boundary, writetable.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app
    rev_folder (1, 1) string {mustBeFolder}
    cell_sim_data cell
    opts.census struct = struct([])
    opts.site_id table = table()
    opts.zones table = table()
    opts.name (1, 1) string {mustBeNonzeroLengthText} = "part4_population"
    opts.tag (1, 1) string = ""
    opts.tf_recalc (1, 1) logical = false
    opts.tf_maps (1, 1) logical = true
end
rev_folder = strip(rev_folder, "right", filesep);
if ~startsWith(opts.name, "part4_")
    error("agg:Part4", "The results folder's name has to start with part4_, not ""%s"".", opts.name);
end
final = fullfile(rev_folder, opts.name);
tag = opts.tag;
if tag == ""
    [~, leaf] = fileparts(rev_folder);
    tag = erase(leaf, "Rev");
end
T = opts.zones;
if isempty(T)
    T = aggregate_zone_table_rev1(app, rev_folder, cell_sim_data, site_id=opts.site_id);
end
must_have_columns_rev1(T, ["data_label1", "site_id", "source", "mitigation", "mitigation_db", "shape", "status", "in_total", "distance_km", "n_towers", "polygon", "note"]);

census = opts.census;
if isempty(census)
    [census, census_info] = part4_census_rev1(app);
else
    census_info = struct(release="given", id=string(stable_hash_rev1(census)));
end
[code, code_files] = part0_code_sha256_rev1(fileparts(mfilename("fullpath")), ["aggregate_zone_kml_rev1"; "aggregate_zone_maps_rev1"; ...
    "aggregate_zone_table_rev1"; "file_sha256_rev1"; "mitigation_zone_rev1"; "part0_code_sha256_rev1"; "part4_area_tables_rev1"; ...
    "part4_census_rev1"; "part4_population_rev1"; "part4_site_tables_rev1"; "site_reductions_rev1"; "save_atomic_rev1"; ...
    "must_be_cell_sim_data_rev1"; "must_be_lat_lon_rev1"; "must_have_columns_rev1"; "must_have_fields_rev1"]);
census_key = census_info;
if isfield(census_key, "files")
    census_key.files = cellstr(census_key.files.sha256);
end
% CACHE: the results folder carries this hash of the zones, the census, the tag, and the code
key = string(stable_hash_rev1({cellstr(T.data_label1), cellstr(T.site_id), cellstr(T.mitigation), cellstr(T.shape), cellstr(T.status), ...
    double(T.in_total), T.distance_km, T.n_towers, cellstr(T.note), T.polygon, census_key, char(tag), char(code)}));
from = intersect(["aggregate_km", "single_km", "set_by"], string(T.Properties.VariableNames));
if ~isempty(from)                                  % merged zones: which method set them is part of the result (RT-317)
    key = string(stable_hash_rev1({char(key), cellstr(from), cellstr(T.set_by), T.aggregate_km, T.single_km}));
end
if ~opts.tf_recalc
    out = finished(final, key, opts.tf_maps);
    if ~isempty(out)
        return
    end
end

% ---- Count in a folder of this call's own
for d = dir(final + "_tmp_*").'
    if d.isdir && now - d.datenum > 1 %#ok<TNOW1> datenum is what dir gives. A day old: a killed run left it (RT-217), and no count takes that long
        rmdir(fullfile(d.folder, d.name), "s");
    end
end
work = final + "_tmp_" + char(java.util.UUID.randomUUID);
mkdir(work);
remove = onCleanup(@() drop(work));
pop = census.tracts(:, 4);
tz = s5_tract_zone_rev1(T.polygon, census.tracts(:, 2), census.tracts(:, 3));
T.tracts = full(sum(tz, 1)).';
% ASSUMPTION: everyone in a census tract lives at its center
% OUTPUT: the people inside this zone. A person inside two zones is in both rows
T.population = full(tz.'*pop);
none = T.shape == "none";
T.tracts(none) = NaN;                              % no result: unknown, not 0 people
T.population(none) = NaN;

s5_app = app;
if isnumeric(app)
    s5_app = [];                                   % s5_population_rev1 prints with disp when there is no app
end
[~, first] = unique(T.mitigation + "_" + T.shape, "stable");
groups = T(first, ["mitigation", "shape", "source", "in_total"]);
groups = groups(groups.shape ~= "none", :);
groups = sortrows(groups, "in_total", "descend");  % the lower bound last. sortrows keeps the order of equal rows
left = T(~T.in_total, :);
[~, one] = unique(left.data_label1, "stable");
left_out = strjoin(left.data_label1(one) + " (" + left.status(one) + ")", "; ");
n = height(groups);
summary = [groups, table(strings(n, 1), zeros(n, 1), zeros(n, 1), VariableNames=["folder", "zones", "sites"]), ...
    array2table(NaN(n, 6), VariableNames=["total_population", "encumbered_population", "exclusive_population", ...
    "overlap_population", "uncovered_population", "encumbered_fraction"]), ...
    table(strings(n, 1), strings(n, 1), VariableNames=["sites_left_out", "note"])];
files = ["zones.csv"; "summary.csv"];
lead = table();
for g = 1:n
    rows = T(T.mitigation == groups.mitigation(g) & T.shape == groups.shape(g), :);
    name = groups.mitigation(g) + "_" + groups.shape(g);
    zones = merge_places(rows);
    r = s5_population_rev1(s5_app, zones, fullfile(work, name), census=census);
    summary.folder(g) = name;
    summary.zones(g) = nnz(~cellfun(@isempty, zones.polygon));
    summary.sites(g) = height(rows);
    summary{g, ["total_population", "encumbered_population", "exclusive_population", "overlap_population", "uncovered_population"]} = ...
        r.summary{1, ["total_population", "encumbered_population", "exclusive_population", "overlap_population", "uncovered_population"]};
    summary.encumbered_fraction(g) = r.summary.encumbered_population/r.summary.total_population;
    if groups.in_total(g)
        summary.sites_left_out(g) = left_out;
        if groups.source(g) == "part3"
            part2 = T(T.mitigation == "part2_distance" & T.status == "protected", :);
            off = part2.note == "Part 3 is off";
            if any(off)
                summary.note(g) = sprintf("only the %d site(s) with mitigation. %d more have a Part 2 distance and no mitigation, by input", nnz(~off), nnz(off));
            end
            lost = setdiff(part2.data_label1(~off), rows.data_label1, "stable");
            named = [left_out; lost + " (no Part 3 zones)"];
            summary.sites_left_out(g) = strjoin(named(named ~= ""), "; ");
        end
    else
        summary.note(g) = "lower bound: the whole search circle of each site that isn't protected at the longest distance. Not in the other rows";
    end
    old = part4_area_tables_rev1(app, r, fullfile(work, name), name + "_" + tag);
    files = [files; fullfile(name, [["zone_population"; "tract_encumbrance"; "urban_area_encumbrance"; "pea_encumbrance"; "encumbrance_summary"] + ".csv"; old])]; %#ok<AGROW> a few groups
    if aggregate_zone_kml_rev1(app, zones, fullfile(work, name + ".kml")) ~= ""
        files(end + 1, 1) = name + ".kml"; %#ok<AGROW>
    end
    if g == 1
        lead = table(census.pea(:, 3), r.pea.encumbered_fraction, VariableNames=["boundary", "encumbered_fraction"]);
    end
end
zones_out = removevars(T, "polygon");
writetable(zones_out, fullfile(work, "zones.csv"));
writetable(summary, fullfile(work, "summary.csv"));
files = [files; part4_site_tables_rev1(app, T, work, tag)];
if opts.tf_maps && n > 0
    drawn = T(ismember(T.shape, ["circle", "hull"]), :);
    aggregate_zone_maps_rev1(app, drawn, lead, work, lead_mitigation=groups.mitigation(1));
    files = [files; "zone_map.png"; "pea_map.png"];
end
record = struct(key=key, census=census_info, code_sha256=code, code_files=code_files, finished=datetime("now", TimeZone="UTC"), files=files);
out = struct(zones=zones_out, summary=summary, folder=final, reused=false, record=record);
save_atomic_rev1(fullfile(work, "part4_record.mat"), struct(part4_record=record, part4_result=rmfield(out, ["folder", "reused", "record"])));

% ---- Into place. Another server might be doing the same
for attempt = 1:3
    other = finished(final, key, opts.tf_maps);
    if ~isempty(other) && ~(opts.tf_recalc && attempt == 1)
        out = other;                               % the first one stays
        out.reused = false;
        return
    end
    try
        if isfolder(final)
            rmdir(final, "s");                     % an earlier count
        end
        option = javaArray("java.nio.file.CopyOption", 1);
        option(1) = java.nio.file.StandardCopyOption.ATOMIC_MOVE;
        java.nio.file.Files.move(java.io.File(char(work)).toPath(), java.io.File(char(final)).toPath(), option);     % one rename. It stops when the folder is there again
        return
    catch e
        last = e;
        pause(0.2*attempt);
    end
end
other = finished(final, key, opts.tf_maps);
if isempty(other)
    error("agg:Part4", "Can't put the results in %s: %s", final, last.message);
end
out = other;
out.reused = false;
end

% ------------------------------------------------------------------------
function zones = merge_places(rows)
% One zone for each place: the union of its receivers' zones. A place
% whose receivers have no polygon keeps an empty one, which covers nobody
[place, ~, j] = unique(rows.site_id, "stable");
polygon = cell(numel(place), 1);
w = warning("off", "all");                         % polyshape's repair messages
restore = onCleanup(@() warning(w));
for k = 1:numel(place)
    p = rows.polygon(j == k & ~cellfun(@isempty, rows.polygon));
    if isempty(p)
        polygon{k} = zeros(0, 2);
    elseif isscalar(p)
        polygon{k} = p{1};
    else
        shapes = cellfun(@(q) polyshape(q(:, 2), q(:, 1)), p);
        [lon, lat] = boundary(union(shapes));
        polygon{k} = [lat, lon];
    end
end
zones = table(place, polygon, VariableNames=["zone_id", "polygon"]);
end

function out = finished(final, key, tf_maps)
% The saved result when it is for this key and every file is there, or []
out = [];
file = fullfile(final, "part4_record.mat");
if ~isfile(file)
    return
end
try
    s = load(file);
    r = s.part4_record;
    ok = string(r.key) == key && all(isfile(fullfile(final, r.files))) && (~tf_maps || any(r.files == "zone_map.png"));
    if ok
        out = struct(zones=s.part4_result.zones, summary=s.part4_result.summary, folder=final, reused=true, record=r);
    end
catch
    out = [];                                      % damaged: it is counted again
end
end

function drop(folder)
% Delete a folder if it is there
if isfolder(folder)
    rmdir(folder, "s");
end
end
