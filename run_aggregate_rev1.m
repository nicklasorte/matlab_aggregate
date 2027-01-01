function result = run_aggregate_rev1(varargin)
%RUN_AGGREGATE_REV1 Aggregate interference run from an Excel workbook to the zone distances, the mitigation tiers, and the people inside.
%   Set the values under "Settings" below and press Run, or call
%   run_aggregate_rev1 with name-value pairs that override them. It:
%     1. read   Checks the settings, sets the path, and reads the workbook
%               and its tower file. Every problem is listed at once.
%     2. init   Builds the Rev folder (init_aggregate_rev_folder_rev1), or
%               reuses one built from the same workbook, tower file, and
%               settings.
%     3. part0  Runs Part 0 for every site with run = yes
%               (part0_sim_points_rev15), then checks that every file Part
%               1 needs is there and has the right shape
%               (check_rev_folder_ready_rev1).
%     4. part1  Path loss and clutter for every tower and site
%               (part1_calc_pathloss_clutter2108_dist_max64_rev18). It needs
%               the ITM terrain tiles.
%     5. part2  Monte Carlo: the turnoff list and the zone distance of each
%               site (part2_aggregate_rev1). The search runs once for each of
%               mc_draw_sets sets of draws (Run sheet, 5 by default). The
%               zone is the largest result, and the range is printed.
%               The range covers random-draw noise only: see
%               part2_aggregate_site_rev1.
%     6. part3  Mitigation: inside each zone, which towers go off and which
%               get one of the EIRP reductions of mitigation_dB (Run sheet,
%               for example 0:10:30), so that the site is still protected,
%               and a zone around the towers of each tier
%               (part3_mitigation_rev1). It is skipped with only 0 dB, for
%               handsets, and with tf_full_turnoff = 1.
%     7. part4  The people who live inside the zones, for each mitigation:
%               by census tract, urban area, and PEA
%               (part4_population_rev1). It reads the public census files of
%               census_2020_dataset, which the setup downloads.
%   stop_after is "part2" by default, so a run ends with the zone
%   distances. Set it to "part3" or "part4" to go on: the steps before it
%   are skipped when they are finished.
%   A second run on the same Rev folder skips what is finished. Anyone who
%   runs the same workbook, tower file, and Rev number gets the same draws.
%
%   Single entry. run_mode on the Run sheet is aggregate (the default),
%   single_entry, or both. Single entry asks where one tower by itself exceeds
%   the limit: Part 0 lays a grid of possible towers around each site, and
%   Part 2 makes a zone, with its population, for each ITM time percentage in
%   single_reliability and each reduction in array_mitigation. With tx_source
%   ue_grid, it takes one handset at a time in place of one tower
%   (run_single_entry_rev1). It uses the same sites, limit, gain, EIRP, and
%   clutter, from the same workbook. Its Rev folder is single_entry/Rev<number>
%   beside rev_folder, its steps are read to part2, and its results are in
%   result.single_entry. With both, it runs first.
%
%   Union. With run_mode both and stop_after part4, the last step joins the
%   two zones of each receiver (union_zones_rev1). The aggregate part is the
%   boundary of the towers that turn off. <rev_folder>/union has a KML file
%   with one named zone for each location, an Excel workbook of the zones over
%   each PEA, urban area, and census tract, and maps, for each protection
%   phase and mitigation. The result is in result.union.
%   union_reliability has to be one of the percentages in single_reliability.
%
%   Transmitters. tx_source on the Run sheet is base_stations, the towers of
%   the tower file, or ue_grid, a grid of handsets that Part 0 puts around
%   each site. "Towers" above then means handsets, there is no tower file, and
%   the limit is for the whole carrier (dBm), as the handset's EIRP is. Part 0
%   needs the terrain tiles, to leave out the sea, and leaves out Canada and
%   Mexico too. When a zone is more than 90% of ue_sim_radius_km, the summary
%   names the radius to run next: handsets past the radius aren't in the
%   aggregate. Towers and handsets are separate runs, never added together.
%
%   tf_recalculate redoes work in the same Rev folder, as in single entry:
%     false    (the default) skips what is finished, and refuses a folder that
%              was built from another workbook, tower file, or code. Part 1
%              is the exception: when its own code or the shared code changed,
%              it says so and computes path loss again
%     true     redoes Parts 0 to 4 from scratch
%     "part1"  redoes that part from scratch, or several: ["part1" "part2"]
%   example_sites (Run sheet) names the sites that also get an
%   example calculation after Part 2: a table of the search, maps
%   of the towers, and CDFs (aggregate_example_rev1). With Part 4, the run
%   also gets coordination_zones.png, a map of every site's zone.
%   A changed mitigation_dB or array_mitigation needs "part3": Parts 0 to 2 keep their results,
%   because they don't read it, and Parts 3 and 4 run again. After Part 2
%   changes, Parts 3 and 4 see it and run again without being named.
%   With true or a part, a changed workbook, tower file, or code updates the
%   folder. The parts you don't name still redo any site that the change
%   touches, so no old result is mixed in. The folder of a site that left the
%   run (run = no, or a new label) is moved to "set aside" in the Rev folder,
%   and nothing in it is deleted. After a stopped build, tf_recalculate also
%   takes up a Rev folder that has no record. The random draws stay the same,
%   because the Rev number does. Use it with one server at a time; the
%   others can join afterward with tf_recalculate = false.
%
%   check_only = true (the default) does step 1 and prints the size of the
%   job: the sites, the towers in range of each, and each limit. It writes
%   nothing.
%
%   Code. This file sits at the top of the aggregate repository and uses
%   the src folder beside it. It also needs matlab_single_entry: set
%   matlab_single_entry below, or the MATLAB_SINGLE_ENTRY environment
%   variable, to that folder. Its setup (setup_p2p_rev1) downloads the
%   repositories that Part 1 needs beside it when they aren't there yet.
%
%   The outputs are results: keep the Rev folder private.
%
%   Output: result, a struct with the settings, the workbook (in), the
%   summary table, and after step 2 the Rev folder's cell_sim_data and
%   cases. After part2 the summary holds each site's zone_km (NaN when the
%   site isn't protected at the longest distance), zone_min_km and
%   zone_max_km over the sets of draws, n_off, the towers to turn off, and
%   note, which has any warning, such as a zone too close to the radius.
%   result.part2 is the whole Part 2 table. After part3 the summary also
%   holds part3 (the status), part3_off and part3_changed (towers off, and
%   towers off or reduced), and margin_used_db. result.part3 is the whole
%   Part 3 table. After part4, result.part4 holds zones and summary
%   (part4_population_rev1), and the summary's population is each site's
%   people inside its Part 2 distance. When the sites have different values
%   of last_phase, result.part4_phases has the count for each protection
%   phase (part4_phases_rev1). phase_revs on the Run sheet adds the sites
%   of other finished Rev folders, for example ones with more iterations.
%
%   Errors: aggRun:Settings, and the pipeline's own errors (agg:*).
%
%   DRAFT//PRE-DECISIONAL.

% ---- Settings --------------------------------------------------------------
s.workbook            = "";       % the input workbook (.xlsx). Keep the tower file beside it
s.rev_folder          = "";       % an empty folder named Rev<number>, for example D:\agg\Rev1
s.terrain_folder      = "";       % ITM terrain tiles, for Part 1. "" uses the MATLAB_ITM_TERRAIN_DIR environment variable
s.terrain_download    = false;    % true: single entry and handsets download the terrain tiles that they need first. Part 1 always downloads its own
s.workers             = 2;        % parallel workers for Parts 1, 2, and 3; 0 for none. The results are the same
s.check_only          = true;     % true: check everything, print the job, and stop. false: run
s.stop_after          = "part2";  % "read", "init", "part0", "part1", "part2", "part3" (mitigation), or "part4" (population)
s.tf_recalculate      = false;    % true, or parts to redo in the same Rev folder: "part0" to "part4"
s.tf_full_curve       = false;    % true: Part 2 also computes every distance step, as a check. Slower
s.union_reliability   = 50;       % with run_mode "both" and stop_after "part4": the ITM time percentage of the single-entry zones in the union. NaN: no union
s.tf_union            = false;    % true: stop at once when the workbook or stop_after wouldn't give the union
s.pathloss_library    = "";       % a folder of finished path loss to share between runs: the same towers, site, and ITM settings are computed once. "" for none
s.matlab_single_entry = "";       % the matlab_single_entry folder; "" uses the MATLAB_SINGLE_ENTRY environment variable
% ----------------------------------------------------------------------------

s = apply_overrides(s, varargin);
s = check_settings(s);
add_code_paths(s);

% ---- Steps. To extend the run, add a name to step_names, and a block below
step_names = ["read", "init", "part0", "part1", "part2", "part3", "part4"];
last = find(step_names == s.stop_after);
result = struct(settings=s, stopped_after="read");

% 1. read
fprintf("DRAFT//PRE-DECISIONAL\nReading %s\n", s.workbook);
in = read_aggregate_workbook_rev1(1, s.workbook);
result.in = in;
if s.tf_union && (in.Run.run_mode ~= "both" || last < numel(step_names) || isnan(s.union_reliability))
    error("aggRun:Settings", "The union needs run_mode ""both"" on the Run sheet of the workbook (it is ""%s""), stop_after ""part4"", and a union_reliability.", in.Run.run_mode);
end
tf_union = in.Run.run_mode == "both" && last == numel(step_names) && ~isnan(s.union_reliability);
if tf_union
    have = in.Run.single_reliability;
    if in.Run.tx_source == "ue_grid"
        have = in.Run.ue_single_reliability;
    end
    if ~any(abs(have - s.union_reliability) < 1e-9)
        error("aggRun:Settings", "union_reliability is %g%%, and the workbook's single-entry percentages are %s. Set one of them.", s.union_reliability, strjoin(compose("%g", have), " "));
    end
end
if in.Run.run_mode ~= "aggregate" && ~s.check_only && ~ismember(s.stop_after, ["read", "init"]) && ~isfolder(s.terrain_folder)
    error("aggRun:Settings", "terrain_folder: set it, or the MATLAB_ITM_TERRAIN_DIR environment variable, to the folder of ITM terrain tiles. Single entry's Part 0 needs it, to leave out grid points in the sea.");
end
if s.terrain_download && ~s.check_only && ~ismember(s.stop_after, ["read", "init"])
    get_tiles(in, s.terrain_folder);
end
if in.Run.run_mode == "single_entry"
    result.single_entry = run_single_entry_rev1(1, s, in);
    result.summary = result.single_entry.summary;
    result.stopped_after = result.single_entry.stopped_after;
    if s.check_only
        fprintf("Checked only: nothing was written. Set check_only to false to run.\n");
    end
    return
end
if ~ismember(in.Run.tx_source, ["base_stations", "ue_grid"])
    error("aggRun:Settings", "tx_source %s isn't supported yet: Part 0 runs base_stations and ue_grid.", in.Run.tx_source);
end
handsets = in.Run.tx_source == "ue_grid";
other_revs = fullfile(fileparts(strip(s.rev_folder, "right", filesep)), "Rev" + reshape(in.Run.phase_revs, 1, []));      % they sit beside this run's folder
if last == numel(step_names) && ~s.check_only
    lost = other_revs(~isfile(fullfile(other_revs, "cell_sim_data.mat")));
    if ~isempty(lost)
        error("aggRun:Settings", "phase_revs in the workbook names a Rev folder that isn't there or isn't built: %s.", strjoin(lost, ", "));
    end
end
[cell_sim_data, ~, fdr, cases] = aggregate_cell_sim_data_rev3(1, in);
if handsets
    if ~s.check_only && last > 2 && ~isfolder(s.terrain_folder)
        error("aggRun:Settings", "terrain_folder: set it, or the MATLAB_ITM_TERRAIN_DIR environment variable, to the folder of ITM terrain tiles. Part 0 needs it, to leave out handsets on the sea.");
    end
    towers = table();
    in_range = "handsets_in_range";
    from = sprintf("handsets %g km apart, up to %g km from each antenna", in.Run.ue_grid_km, in.Run.ue_sim_radius_km);
else
    towers = read_base_stations_rev1(1, in.base_station_file);
    in_range = "towers_in_range";
    from = sprintf("%d towers in %s", height(towers), in.base_station_file);
end
result.summary = job_summary(cell_sim_data, cases, fdr, towers, in_range);
fprintf("%d site(s) with run = yes, %d case(s), %s\n", numel(unique(cases.site_label)), height(cases), from);
print_no_effect(in.Run);
lists = in.Locations.array_mitigation(in.Locations.run == 1);
lists = cellfun(@(m) strjoin(compose("%g", m), " "), lists);
if last < find(step_names == "part3")
    for list = reshape(unique(lists(lists ~= "0")), 1, [])
        fprintf("Note: the mitigation is %s dB at %d site(s). Part 3 uses it, and this run stops before Part 3: set stop_after to ""part3"" or ""part4"".\n", list, nnz(lists == list));
    end
end
if in.Run.run_mode == "both"                       % after every check of the aggregate, so a mistake there stops the run at once
    result.single_entry = run_single_entry_rev1(1, s, in);
end
if s.check_only || last == 1
    print_summary(result.summary, "Checked only: nothing was written. Set check_only to false to run.", in.Run, true);
    return
end

% 2. init
built = init_aggregate_rev_folder_rev1(1, s.workbook, s.rev_folder, tf_update=~isempty(s.tf_recalculate));
if ~isempty(built.updated)
    fprintf("Updated %s: %s changed\n", s.rev_folder, strjoin(built.updated, ", "));
else
    words = ["Built", "Reusing"];
    fprintf("%s %s\n", words(1 + built.reused), s.rev_folder);
end
for f = built.set_aside.'
    fprintf("A site isn't in the run any more. Its folder, with its results, was moved to %s\n", f);
end
redo = @(part) double(ismember(part, s.tf_recalculate));
result.cell_sim_data = built.cell_sim_data;
result.cases = built.cases;
result.stopped_after = "init";
if last == 2
    print_summary(result.summary, "Stopped after init.", in.Run, true);
    return
end

% 3. part0, then the check that Part 1 has everything it needs
part0 = part0_sim_points_rev15(1, s.rev_folder, built.cell_sim_data, built.towers, tf_recalc=redo("part0"));
check_rev_folder_ready_rev1(1, s.rev_folder, stage="part1");
[~, k] = ismember(result.summary.data_label1, part0.data_label1);
result.summary.part0 = part0.status(k);
result.summary.(in_range) = part0.n_tx(k);           % handsets: the kept ones now
result.summary.limit_dbm = part0.dpa_threshold(k);
result.stopped_after = "part0";
if last == 3
    print_summary(result.summary, "Part 0 is done, and " + s.rev_folder + " is ready for Part 1.", in.Run);
    return
end

% 4. part1. It skips a site whose inputs haven't changed, so it always runs:
%    Part 2 must not see path loss of older towers
pool = gcp("nocreate");
if ~isempty(pool) && ~isa(pool, "parallel.ThreadPool")      % with 0 workers a thread pool can be open. A pool opened earlier doesn't know the terrain folder
    wait(parfevalOnAll(pool, @setenv, 0, "MATLAB_ITM_TERRAIN_DIR", s.terrain_folder));
end
if s.pathloss_library ~= "" && ~redo("part1")
    disp(pathloss_library_copy_rev1(1, s.pathloss_library, s.rev_folder, built.cell_sim_data, "get"))
end
part1_calc_pathloss_clutter2108_dist_max64_rev18(1, char(s.rev_folder), double(s.workers > 0), max(s.workers, 1), built.cell_sim_data, 0, redo("part1"), 0);
check_rev_folder_ready_rev1(1, s.rev_folder, stage="part2");
if s.pathloss_library ~= ""
    disp(pathloss_library_copy_rev1(1, s.pathloss_library, s.rev_folder, built.cell_sim_data, "put"))
end
result.stopped_after = "part1";
if last == 4
    print_summary(result.summary, "Part 1 is done, and " + s.rev_folder + " is ready for Part 2.", in.Run);
    return
end

% 5. part2
result.part2 = part2_aggregate_rev1(1, s.rev_folder, double(s.workers > 0), s.workers, built.cell_sim_data, ...
    tf_recalc=redo("part2") == 1, tf_full_curve=s.tf_full_curve);
[~, k] = ismember(result.summary.data_label1, result.part2.data_label1);
result.summary = [result.summary, result.part2(k, ["zone_km", "zone_min_km", "zone_max_km", "n_off", "draw_sets", "note"])];
result.summary.part2 = result.part2.status(k);
result.stopped_after = "part2";
print_summary(result.summary, "Part 2 is done.", in.Run);
print_zones(result.summary, result.part2(k, :), in.Run);
if handsets && built.run.mc_size < 1000            % handsets take fewer (2026-12-29)
    fprintf("Development result: ue_mc_size is %d. The default is 1,000.\n", built.run.mc_size);
elseif ~handsets && built.run.mc_size < 10000
    fprintf("Development result: mc_size is %d. Use 10,000 for a final run.\n", built.run.mc_size);
end
for site = reshape(split(in.Run.example_sites), 1, [])
    if site ~= "" && result.part2.status(result.part2.data_label1 == site) == "protected"
        example = aggregate_example_rev1(1, s.rev_folder, built.cell_sim_data, site, workers=s.workers);
        result.examples.(matlab.lang.makeValidName(site)) = example;
        fprintf("Example calculation of %s (set of draws %d): %s\n", site, example.draw_set, fileparts(example.files(1)));
        disp(example.table);
    end
end
if last == 5
    return
end

% 6. part3
result.part3 = part3_mitigation_rev1(1, s.rev_folder, double(s.workers > 0), s.workers, built.cell_sim_data, ...
    tf_recalc=redo("part3") == 1, tf_maps=true);
[~, k] = ismember(result.summary.data_label1, result.part3.data_label1);
result.summary.part3 = result.part3.status(k);
result.summary.part3_off = result.part3.n_off(k);
result.summary.part3_changed = result.part3.n_changed(k);
result.summary.margin_used_db = result.part3.margin_used_db(k);
result.stopped_after = "part3";
print_tiers(result.summary, result.part3(k, :));
if last == 6
    return
end

% 7. part4
place = built.in.Locations(:, ["data_label1", "site_id"]);
result.part4 = part4_population_rev1(1, s.rev_folder, built.cell_sim_data, site_id=place, tf_recalc=redo("part4") == 1);
circle = result.part4.zones(result.part4.zones.shape == "circle", :);     % one row for each site that has a result
[found, k] = ismember(result.summary.data_label1, circle.data_label1);
result.summary.population = NaN(height(result.summary), 1);
result.summary.population(found) = circle.population(k(found));
result.stopped_after = "part4";
print_population(result.part4);
if strip(in.Run.example_sites) ~= ""
    z = aggregate_zone_table_rev1(1, s.rev_folder, built.cell_sim_data);
    z = z.polygon(z.mitigation == "part2_turnoff" & z.shape == "hull");
    if any(~cellfun(@isempty, z))
        aggregate_coordination_map_rev1(1, z, fullfile(s.rev_folder, "coordination_zones.png"));
    end
end
L = built.in.Locations;
last_phase = L.last_phase(L.run == 1);
if ~isempty(other_revs) || (numel(unique(last_phase)) > 1 && ~anynan(last_phase))         % sites of more than one phase
    result.part4_phases = part4_phases_rev1(1, [other_revs, s.rev_folder], {}, L(~isnan(L.last_phase), :), s.rev_folder, tf_recalc=redo("part4") == 1);
    print_phases(result.part4_phases.summary);
end

% 8. The union with single entry
if tf_union
    revs = [string(s.rev_folder), other_revs];
    [parent, leaf] = fileparts(strip(revs, "right", filesep));
    singles = fullfile(parent, "single_entry", leaf);
    lost = singles(~isfolder(singles));
    if ~isempty(lost)
        error("aggRun:Settings", "The union needs the single-entry run of each Rev folder in phase_revs. Missing: %s.", strjoin(lost, ", "));
    end
    keep = L.run == 1 | (~isempty(other_revs) & ~isnan(L.last_phase));
    result.union = union_zones_rev1(1, revs, singles, L(keep, :), s.union_reliability, tf_recalc=redo("part4") == 1);
    print_union(result.union, s.union_reliability);
end
end

% ------------------------------------------------------------------------
function s = apply_overrides(s, args)
% The settings s with the name-value pairs of the call in place
if mod(numel(args), 2) ~= 0
    error("aggRun:Settings", "Overrides come as name-value pairs.");
end
for k = 1:2:numel(args)
    name = string(args{k});
    if ~isfield(s, name)
        error("aggRun:Settings", "Unknown setting: %s.", name);
    end
    v = args{k + 1};
    if ischar(v)
        v = string(v);
    end
    s.(name) = v;
end
end

function s = check_settings(s)
% Every setting, before anything is read or written
bad = strings(0, 1);
for name = ["workbook", "rev_folder", "terrain_folder", "stop_after", "pathloss_library", "matlab_single_entry"]
    if ~(isstring(s.(name)) && isscalar(s.(name)))
        bad(end + 1, 1) = name + " must be one piece of text"; %#ok<AGROW> error path
        s.(name) = "";
    end
end
if s.workbook == "" || ~isfile(s.workbook)
    bad(end + 1, 1) = "workbook: set it to the input workbook (.xlsx); no file """ + s.workbook + """";
end
from_part1 = ["part1", "part2", "part3", "part4"];     % the steps that need Part 1, and so terrain and a process pool
if ~ismember(s.stop_after, ["read", "init", "part0", from_part1])
    bad(end + 1, 1) = "stop_after must be ""read"", ""init"", ""part0"", ""part1"", ""part2"", ""part3"", or ""part4"", not """ + s.stop_after + """";
end
if ~(islogical(s.check_only) && isscalar(s.check_only))
    bad(end + 1, 1) = "check_only must be true or false";
    s.check_only = true;
end
if ~(islogical(s.tf_full_curve) && isscalar(s.tf_full_curve))
    bad(end + 1, 1) = "tf_full_curve must be true or false";
end
parts = ["part0", "part1", "part2", "part3", "part4"];
if islogical(s.tf_recalculate) && isscalar(s.tf_recalculate)
    s.tf_recalculate = parts(repmat(s.tf_recalculate, 1, numel(parts)));       % false: none
elseif ~isstring(s.tf_recalculate) || ~all(ismember(s.tf_recalculate, parts))
    bad(end + 1, 1) = "tf_recalculate must be true, false, or parts to redo: ""part0"", ""part1"", ""part2"", ""part3"", ""part4""";
end
if ~(isnumeric(s.workers) && isscalar(s.workers) && s.workers >= 0 && s.workers == round(s.workers))
    bad(end + 1, 1) = "workers must be a whole number, 0 or more";
elseif s.workers > 0 && ~s.check_only && ismember(s.stop_after, from_part1) && isa(gcp("nocreate"), "parallel.ThreadPool")
    bad(end + 1, 1) = "workers: the open pool is thread-based, and Parts 1, 2, and 3 need a process pool. Close it with delete(gcp(""nocreate"")), or set workers to 0";
end
writes = ~s.check_only && s.stop_after ~= "read";
[~, leaf] = fileparts(strip(s.rev_folder, "right", filesep));
if writes && isempty(regexp(leaf, "^Rev(0|[1-9]\d*)$", "once"))
    bad(end + 1, 1) = "rev_folder: set it to a folder named Rev<number>, with no leading zero, not """ + s.rev_folder + """";
end
if s.terrain_folder ~= "" && ~isfolder(s.terrain_folder)
    bad(end + 1, 1) = "terrain_folder isn't there: " + s.terrain_folder + ". Connect the drive or choose another folder";
end
if s.terrain_folder == ""
    s.terrain_folder = string(getenv("MATLAB_ITM_TERRAIN_DIR"));
    if ~s.check_only && ismember(s.stop_after, from_part1) && ~isfolder(s.terrain_folder)
        bad(end + 1, 1) = "terrain_folder: set it, or the MATLAB_ITM_TERRAIN_DIR environment variable, to the folder of ITM terrain tiles. Part 1 needs it";
    end
end
if s.matlab_single_entry == ""
    s.matlab_single_entry = string(getenv("MATLAB_SINGLE_ENTRY"));
end
if s.matlab_single_entry == "" || ~isfile(fullfile(s.matlab_single_entry, "src", "build_cell_sim_data_rev1.m"))
    bad(end + 1, 1) = "matlab_single_entry: set it, or the MATLAB_SINGLE_ENTRY environment variable, to the matlab_single_entry folder; """ ...
        + s.matlab_single_entry + """ doesn't hold src/build_cell_sim_data_rev1.m";
end
if isempty(which("wgs84Ellipsoid")) || isempty(which("geodetic2aer"))
    bad(end + 1, 1) = "Mapping Toolbox is missing: Part 0 needs it for distances and dish pointing";
end
if ~isempty(bad)
    error("aggRun:Settings", "%d setting(s) to fix:\n%s", numel(bad), strjoin("  " + bad, newline));
end
if s.terrain_folder ~= ""
    setenv("MATLAB_ITM_TERRAIN_DIR", s.terrain_folder);     % Part 1 reads it
end
end

function add_code_paths(s)
% This repository's src first, then the shared code. First on the path wins
if isdeployed
    return
end
here = string(fileparts(mfilename("fullpath")));
mse = s.matlab_single_entry;
folders = [fullfile(here, "src"), fullfile(mse, "src"), fullfile(mse, "p2p"), fullfile(mse, "p2p", "src"), fullfile(mse, "ext", "FDR_itu_337", "src")];
lost = folders(~isfolder(folders));
if ~isempty(lost)
    error("aggRun:Settings", "Code folder(s) not found: %s. matlab_single_entry needs its submodules.", strjoin(lost, ", "));
end
addpath(folders{:});
[~, shared] = setup_p2p_rev1(add_paths=false);      % the folders and pinned repos that Part 1 uses
shared = cellstr([fullfile(here, "src"); shared]);
addpath(shared{:});
rehash;
end

function t = job_summary(cell_sim_data, cases, fdr, towers, count_name)
% One row per case: what the run will do. Needs no Rev folder, and for
% handsets no terrain, so the sea and other countries are still in their count
header = string(cell_sim_data(1, :));
column = @(name) cell_sim_data(2:end, header == name);
radius = cell2mat(column("sim_radius_km"));
pts = column("base_protection_pts");
key = cellfun(@(p) sprintf("%.17g ", p(:, 1:2)), pts, UniformOutput=false);
[~, first, same] = unique(string(key) + radius);
in_range = zeros(numel(first), 1);
ue = [];
if count_name == "handsets_in_range"
    ue = cell2mat([column("ue_grid_km"), column("ue_height_m")]);
end
for j = 1:numel(first)                             % cases at one place have the same towers
    if ~isempty(ue)
        in_range(j) = height(part0_ue_grid_rev1(1, pts{first(j)}, ue(first(j), 1), radius(first(j)), ue(first(j), 2), drop=false));
        continue
    end
    [~, idx] = part0_towers_in_range_rev1(1, towers, pts{first(j)}, radius(first(j)));
    in_range(j) = numel(idx);
end
in_range = in_range(same);
[~, j] = ismember(cases.data_label1, fdr.data_label1);
t = table(cases.site_label, cases.data_label1, cases.sat_id, cases.n_points, in_range, fdr.limit_dbm(j), fdr.fdr_db(j), ...
    VariableNames=["site_label", "data_label1", "sat_id", "antennas", count_name, "limit_dbm", "fdr_db"]);
end

function print_summary(t, last_line, run, all_counted)
% The table of results in the Command Window
handsets = run.tx_source == "ue_grid";
words = ["towers in range", "limit (dBm/MHz)"];
in_range = "towers_in_range";
if handsets
    words = ["handsets", "limit (dBm)"];
    in_range = "handsets_in_range";
end
fprintf("\n%-28s %-36s %-20s %8s %15s %15s\n", "site", "case", "satellites", "antennas", words);
row = table2cell(t(:, ["site_label", "data_label1", "sat_id", "antennas", in_range, "limit_dbm"])).';
fprintf("%-28s %-36s %-20s %8d %15d %15.2f\n", row{:});
if handsets
    if nargin > 3 && all_counted
        fprintf("The handset count is before Part 0 leaves out the sea and other countries.\n");
    end
    fprintf("The limit is aggregate power at the antenna terminal in the %g MHz carrier, receive gain not included. Each handset's EIRP, %g dBm, is its total power.\n", ...
        run.carrier_bw_mhz, run.ue_eirp_dbm);
    fprintf("Every handset sends at once, on the same carrier, with P.2108 clutter. The same EIRP in a narrower channel puts more power in the receiver and makes the zone longer.\n%s\n", last_line);
    return
end
none = t.data_label1(t.towers_in_range == 0);
if ~isempty(none)
    fprintf("No tower in range: %s. Part 0 stops for a site with none.\n", strjoin(none, ", "));
end
fprintf("The limit is aggregate power at the antenna terminal, in the units of the EIRP, receive gain not included.\n%s\n", last_line);
end

function print_no_effect(run)
% The run values that Part 2 accepts and doesn't read, when they aren't at
% their defaults, so that nobody thinks they changed the result.
% mitigation_dB isn't one of them: Part 3 reads it
c = aggregate_input_columns_rev1();
for name = ["tf_opt", "tf_full_binary_search"]
    k = c.sheet == "Run" & c.name == name;
    normal = c.default(k);
    if c.type(k) == "choice"                       % the default is a position in the list of words
        words = split(c.choices(k));
        normal = str2double(words(normal));
    end
    if ~isequal(run.(name), normal)
        fprintf("Note: %s is %s in the workbook. It has no effect in Part 2 today.\n", name, strjoin(string(run.(name)), " "));
    end
end
end

function print_zones(t, part2, run)
% One row per site, then a warning for each site that has one
who = "tower";
if run.tx_source == "ue_grid"
    who = "handset";
end
fprintf("\n%-28s %-14s %10s %14s %12s %10s %21s\n", "site", "status", "zone (km)", "range (km)", who + "s off", "draw sets", "next shorter (dB)");
for j = 1:height(t)
    range = "none";
    if ~isnan(t.zone_min_km(j))
        range = sprintf("%g to %g", t.zone_min_km(j), t.zone_max_km(j));
    end
    fprintf("%-28s %-14s %10g %14s %12g %10g %+21.4f\n", t.site_label(j), t.part2(j), t.zone_km(j), range, t.n_off(j), t.draw_sets(j), part2.next_shorter_over_db(j));
end
fprintf("The zone is the largest result over the sets of draws. At a zone, every set is at or under the limit plus margin with the %ss off.\n", who);
fprintf("The range covers random-draw noise only: path loss and clutter are independent draws for each %s.\n", who);
fprintf("Next shorter: how far over the limit a set is at the next shorter distance, with its own list. A small value means that other draws could move the zone.\n");
for j = find(part2.note ~= "").'
    fprintf("WARNING: %s: %s.\n", t.site_label(j), part2.note(j));
end
fprintf("No radius warning isn't proof that the radius is large enough. Before you use a zone as final, run the site once at twice the radius.\n");
end

function print_tiers(t, part3)
% One row per site, the towers of each tier with the farthest tower of
% its zone, then each site's note
fprintf("\nPart 3 is done.\n%-28s %-20s %17s %14s %11s %15s %16s\n", "site", "status", "Part 2 zone (km)", "towers inside", "towers off", "margin used (dB)", "over limit (dB)");
for j = 1:height(t)
    fprintf("%-28s %-20s %17g %14g %11g %15g %+16.4f\n", t.site_label(j), part3.status(j), part3.part2_zone_km(j), part3.n_inside(j), ...
        part3.n_off(j), part3.margin_used_db(j), part3.over_limit_db(j));
    if ~ismember(part3.status(j), ["mitigated", "no_mitigation_found"])
        continue
    end
    names = part3.tier_names{j};
    towers = part3.tier_towers{j};
    reach = [compose(" (zone to %.1f km)", part3.zone_km{j}), ""];     % the last tier, no change, has none
    reach([cumsum(towers(1:end - 1)) == 0, true]) = "";               % no tower with that much or more: no zone
    fprintf("    towers in each tier: %s\n", strjoin(names + " " + towers + reach, ", "));
end
fprintf("A tier's zone holds every tower with that reduction or more: the distance is its farthest tower.\n");
fprintf("Margin used: list margin added to move_list_margin so that every set of draws is at or under the limit. Over limit: under 0 is under the limit.\n");
fprintf("A tier is one way to share the work, for this list of reductions. It isn't what each tower needs.\n");
fprintf("The off tier, the largest reduction, and the total that change are stable. The sizes of the tiers between depend on the random draws, so don't quote them as firm numbers.\n");
for j = find(part3.note ~= "").'
    fprintf("NOTE: %s: %s.\n", t.site_label(j), part3.note(j));
end
end

function print_phases(p)
% The people inside in each protection phase, for Part 2's distance and each tier's hull
fprintf("\nPeople inside, by protection phase\n%-6s %7s %10s %-18s %-9s %16s %10s\n", "phase", "places", "receivers", "mitigation", "shape", "people inside", "share (%)");
for j = find(p.shape ~= "azimuth").'
    fprintf("%-6d %7d %10d %-18s %-9s %16d %10.3f\n", p.phase(j), p.places(j), p.receivers(j), p.mitigation(j), p.shape(j), p.encumbered_population(j), 100*p.encumbered_fraction(j));
end
end

function get_tiles(in, folder)
% The tiles that Part 0 looks up: single entry's grid, and the handsets'
handsets = in.Run.tx_source == "ue_grid";
radius = [];
if in.Run.run_mode ~= "aggregate" && ~handsets
    radius = in.Run.sim_radius_km;
elseif handsets
    radius = in.Run.ue_sim_radius_km;
end
if isempty(radius)
    return
end
if ~isfolder(folder)
    mkdir(folder);
end
cell_sim_data = aggregate_cell_sim_data_rev3(1, in);
points = cell_sim_data(2:end, string(cell_sim_data(1, :)) == "base_protection_pts");
get_terrain_tiles_rev2(1, cell2mat(points), radius);
end

function print_union(u, percent)
% The people inside the union, and where the files are
fprintf("\nUnion of the aggregate and single entry (%g%% of the time). DRAFT//PRE-DECISIONAL\n%-6s %7s %10s %-18s %16s %14s\n", percent, "phase", "places", "receivers", "mitigation", "people inside", "available (%)");
for j = 1:height(u.summary)
    q = u.summary(j, :);
    fprintf("%-6d %7d %10d %-18s %16d %14.1f\n", q.phase, q.places, q.receivers, q.mitigation, q.encumbered_population, 100*(1 - q.encumbered_fraction));
end
fprintf("KML files: %s\nZones over each PEA, urban area, and tract: the workbooks <phase>_<mitigation>_zones_by_area.xlsx, and maps, in %s\n", fullfile(u.folder, "kml"), u.folder);
end

function print_population(part4)
% One row for each mitigation and zone shape, then the sites left out
s = part4.summary;
fprintf("\nPart 4 is done. DRAFT//PRE-DECISIONAL\n%-18s %-9s %7s %7s %16s %12s %14s %10s\n", "mitigation", "shape", "places", "sites", "people inside", "in one zone", "in two or more", "share (%)");
for j = 1:height(s)
    fprintf("%-18s %-9s %7d %7d %16d %12d %14d %10.3f\n", s.mitigation(j), s.shape(j), s.zones(j), s.sites(j), s.encumbered_population(j), ...
        s.exclusive_population(j), s.overlap_population(j), 100*s.encumbered_fraction(j));
end
fprintf("People inside: the 2020 population of the census tracts whose center is inside a zone. Don't add up rows: the zones of different mitigations are nested.\n");
if any(~s.in_total)
    fprintf("not_protected is a lower bound, in a row of its own: the whole search circle of each site that has no protected distance.\n");
end
left = unique(s.sites_left_out(s.sites_left_out ~= ""));
if ~isempty(left)
    fprintf("WARNING: not in the other rows, so their totals are too low: %s.\n", strjoin(left, "; "));
end
fprintf("Tables, KML files, and maps: %s\n", part4.folder);
end

