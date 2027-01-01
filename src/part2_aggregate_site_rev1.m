function [part2_result, chunk_folder] = part2_aggregate_site_rev1(app, rev_folder, cell_sim_data, label, opts)
%PART2_AGGREGATE_SITE_REV1 Turnoff list, aggregate check, and zone distance for one site.
%   part2_result = PART2_AGGREGATE_SITE_REV1(app, rev_folder, cell_sim_data,
%       label) searches for the zone distance (aggregate_zone_search_rev2)
%   once with each of the row's mc_draw_sets sets of draws. At each distance
%   it builds the turnoff list (aggregate_turnoff_list_rev2), then checks the
%   aggregate of every tower still on (aggregate_check_rev2). The site's zone
%   is the largest of the sets' zones, and its list is the longest that any
%   set asks for there, so every set passes (aggregate_zone_sets_rev2).
%
%   What the range covers. Path loss is drawn independently for each tower,
%   clutter too, and the two independently of each other. So the range of the
%   sets' zones covers random-draw noise only. It leaves out path losses that
%   rise and fall together, which can put the aggregate higher, and errors
%   in the models and inputs. The largest of the sets is a cautious choice,
%   not a confidence bound, and more sets tend to push the zone out.
%
%   It saves <rev_folder>/<label>/<label>_part2_result.mat, which Part 0
%   deletes when it recomputes the site. The struct holds
%     site_label, limit_dbm, percentile, margin, move_list_margin
%     status       "protected", "no_zone_needed", or "not_protected", when
%                  any set isn't protected at the longest distance
%     zone_km      NaN when not protected
%     zone_range_km   smallest and largest zone of the sets that have one
%     moved_out_km how far past the largest zone the site's zone is, because
%                  a set failed there. 0 as a rule
%     over_limit_db   level less the limit at zone_km with the site's list:
%                  the worst set, antenna, and criterion. Under 0 is under
%                  the limit. It leaves margin out
%     next_shorter_km, next_shorter_over_db   the next shorter distance
%                  tried, which fails, and how far it is over the limit: for
%                  the sets with the largest zone, each with its own list
%                  (after a move out, for every set with the site's list)
%     fails_above_km   every computed distance past zone_km where a set
%                  fails with its own list
%     notes        what a reader has to know, in words, such as a zone too
%                  close to the search radius (radius_note_rev2). Empty as
%                  a rule
%     off_id       IDs of the towers off at the zone distance
%     turnoff_list_bs   their rows of sim_array_list_bs, in that list's order
%     zone_level_dbm   level at zone_km with the site's list: antennas by
%                  criteria by sets
%     draw_sets    table, one row per set: draw_set, status, zone_km, n_off,
%                  over_limit_db, next_shorter_km, and next_shorter_over_db,
%                  with the set's own zone and list, and site_zone_over_db,
%                  at the site's zone with the site's list
%     sets         1-by-M struct, each set's own search and lists
%       draw_set, status, zone_km
%       distance_km  every distance computed, rising. in_search marks the
%                    ones the binary search used; visited_km lists them in
%                    order
%       n_off        towers off at each distance
%       level_dbm    percentile of the aggregate: distances by antennas by
%                    criteria. in_db is the same as I/N
%       pass         true where every antenna and criterion passes
%       curve        [] unless tf_full_curve
%     record       what the draws and results came from
%
%   Name-value options. None changes a zone, a list, or a level
%     workers        parfor workers (0)
%     look_ahead     levels of the search computed in one pass (4, the fastest
%                    of 1, 3, and 4 at 10,000 iterations and 512 km). It
%                    changes which distances are computed beyond the
%                    search's own, and so distance_km and fails_above_km
%     num_chunks     mc_chunk_ranges_rev1's rule by default
%     tf_full_curve  true also computes every step_km from 0 to the top for
%                    each set, and stops when a distance of the search
%                    differs. curve has distance_km, n_off, level_dbm, pass,
%                    crossings (how often pass changes), and zone_km (the
%                    smallest distance where it and every larger one pass).
%                    fails_above_km then covers every step
%     tf_recalc      true deletes the saved result and chunks of these inputs
%                    and starts over. The answer is the same. Use it only
%                    when no other server is working in the Rev folder
%     save_result    false neither reads nor writes the result file. Chunks
%                    are kept either way
%   tf_opt, tf_full_binary_search, and mitigation_dB aren't read.
%
%   The same Rev number, base_seed, site label, and inputs give the same
%   result, whatever the folder, server, workers, or chunk order.
%
%   Files. Each set's chunks go in <rev_folder>/<label>/part2_<key>/
%   (chunk_folder, one per set). key is a hash of the set's draws' key, every
%   table and run value the core reads, and the core's code, so a changed
%   input or edited function never meets an old chunk, and a run with more
%   sets uses the chunks of the first ones. A result with another key is
%   recomputed. Several servers can run one site: they share chunks, and the
%   first result stays. A killed run goes on from its finished chunks.
%
%   Errors: agg:Part2Inputs, agg:Part2Chunks, agg:Part2.
%
%   Library: mc_site_tables_rev1, mc_draw_key_rev2, part0_code_sha256_rev1,
%   part0_site_folder_rev1, save_atomic_rev1, stable_hash_rev1
%   (matlab_single_entry).
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app
    rev_folder (1, 1) string {mustBeFolder}
    cell_sim_data cell {must_be_cell_sim_data_rev1(cell_sim_data)}
    label (1, 1) string {mustBeNonzeroLengthText}
    opts.workers (1, 1) double {mustBeInteger, mustBeNonnegative} = 0
    opts.look_ahead (1, 1) double {mustBeInteger, mustBePositive} = 4
    opts.num_chunks (1, :) double {mustBeInteger, mustBePositive} = []
    opts.tf_full_curve (1, 1) logical = false
    opts.save_result (1, 1) logical = true
    opts.tf_recalc (1, 1) logical = false
end
rev_folder = strip(rev_folder, "right", filesep);
started = tic;
folder = part0_site_folder_rev1(rev_folder, label);
[S, R, info] = mc_site_tables_rev1(app, rev_folder, cell_sim_data, label);
num_sets = info.mc_draw_sets;
key = mc_draw_key_rev2(app, R.base_seed, R.draw_rev, label, 1:num_sets);
[code, code_files] = part0_code_sha256_rev1(fileparts(mfilename("fullpath")), ["mc_draw_key_rev2"; "mc_draw_uniform_rev2"; ...
    "mc_chunk_ranges_rev1"; "mc_site_tables_rev1"; "mc_received_power_rev2"; "draw_ends_rev1"; "mc_turnoff_order_rev2"; "mc_turnoff_count_rev2"; ...
    "mc_aggregate_power_rev2"; "mc_run_step_rev2"; "aggregate_turnoff_list_rev2"; "aggregate_check_rev2"; ...
    "aggregate_zone_search_rev2"; "aggregate_zone_sets_rev2"; "part2_aggregate_site_rev1"; "radius_note_rev2"; ...
    "part0_code_sha256_rev1"; "part0_site_folder_rev1"; "drop_mitigation_column_rev1"; "save_atomic_rev1"; ...
    "must_be_cell_sim_data_rev1"; "must_be_draw_key_rev1"; "must_be_run_values_rev1"; "must_be_site_tables_rev1"]);
inputs = stable_hash_rev1({S, R, char(code)});
% CACHE: the chunk folder and the result carry this hash of the draws, every table and run value, and the
% code. Any change makes a new one, and tf_recalc deletes the current one
set_key = arrayfun(@(k) string(stable_hash_rev1({k.text, inputs})), key).';
run_key = string(stable_hash_rev1(set_key));
chunk_folder = fullfile(folder, "part2_" + set_key);
file = fullfile(folder, label + "_part2_result.mat");
if opts.tf_recalc
    if isfile(file)
        delete(file);
    end
    for f = chunk_folder(isfolder(chunk_folder))
        rmdir(f, "s");
    end
end
if opts.save_result
    part2_result = finished(file, run_key, opts.tf_full_curve);
    if ~isempty(part2_result)
        return
    end
end
for f = chunk_folder(~isfolder(chunk_folder))
    [~, ~] = mkdir(f);                         % another server might make it first
end

% ---- Each set's own search
[n, p] = size(S.dist_km);
num_q = numel(R.limit_dbm);
top = floor(R.sim_radius_km/R.step_km)*R.step_km;
done = repmat(struct(distance_km=zeros(0, 1), off=false(n, 0), level_dbm=zeros([0, p, num_q]), pass=false(0, 1)), 1, num_sets);
early = zeros(0, 1);
for m = num_sets:-1:1                          % preallocates
    z(m) = struct(zone_km=NaN, status="", visited_km=[], rounds=0);
end
for m = 1:num_sets
    z(m) = aggregate_zone_search_rev2(app, @(d) computed(m, d), R.sim_radius_km, R.step_km, opts.look_ahead, early);
    if m == 1 && z(1).zone_km > 0
        early = likely_distances(app, z(1).zone_km, R.sim_radius_km, R.step_km);     % most sets then need one pass
    end
end

% ---- One zone and one list that every set passes with
site = aggregate_zone_sets_rev2(app, [z.zone_km], R.step_km, top, @lists_at, @check_list);

sets = repmat(struct(draw_set=0, status="", zone_km=NaN, distance_km=[], in_search=[], visited_km=[], n_off=[], ...
    level_dbm=[], in_db=[], pass=[], curve=[]), 1, num_sets);
% EQ: I/N (dB) = level (dBm) + (I/N limit (dB) - limit (dBm))
to_in = reshape(R.in_ratio_db - R.limit_dbm, 1, 1, []);
row = NaN(num_sets, 5);                        % n_off, over_limit_db, next_shorter_km, its dB, site_zone_over_db
fails_km = zeros(0, 1);
for m = 1:num_sets
    curve = [];
    if opts.tf_full_curve
        curve = full_curve(m);
        fails_km = [fails_km; curve.distance_km(~curve.pass)]; %#ok<AGROW> a few sets
    end
    [d, order] = sort(done(m).distance_km);
    level = done(m).level_dbm(order, :, :);
    sets(m) = struct(draw_set=m, status=z(m).status, zone_km=z(m).zone_km, distance_km=d, in_search=ismember(d, z(m).visited_km), ...
        visited_km=z(m).visited_km, n_off=sum(done(m).off(:, order), 1).', level_dbm=level, in_db=level + to_in, ...
        pass=done(m).pass(order), curve=curve);
    fails_km = [fails_km; d(~sets(m).pass)]; %#ok<AGROW>
    if ~isnan(z(m).zone_km)
        row(m, 1) = sets(m).n_off(d == z(m).zone_km);
        row(m, 2) = over_limit(level(d == z(m).zone_km, :, :));
        if z(m).zone_km > 0
            row(m, 3) = max(z(m).visited_km(z(m).visited_km < z(m).zone_km));
            row(m, 4) = over_limit(level(d == row(m, 3), :, :));
        end
    end
    if ~isnan(site.zone_km)
        row(m, 5) = over_limit(reshape(site.level(:, :, m), 1, p, num_q));
    end
end
draw_sets = [table((1:num_sets).', [sets.status].', [sets.zone_km].', VariableNames=["draw_set", "status", "zone_km"]), ...
    array2table(row, VariableNames=["n_off", "over_limit_db", "next_shorter_km", "next_shorter_over_db", "site_zone_over_db"])];

% The next shorter distance: it fails for the sets with the largest zone
[shorter_km, shorter_db] = deal(NaN);
if site.moved_km > 0                           % it is the last one that a set failed at with the joined list
    shorter_km = site.tried_km(end - 1);
    level = site.tried_level{end - 1};
    shorter_db = max(arrayfun(@(m) over_limit(reshape(level(:, :, m), 1, p, num_q)), 1:num_sets));
elseif site.zone_km > 0
    widest = draw_sets.zone_km == site.zone_km;
    shorter_km = draw_sets.next_shorter_km(find(widest, 1));       % the same for each: the search ends with one bracket for a zone
    shorter_db = max(draw_sets.next_shorter_over_db(widest));
end
fails_above = unique(fails_km(fails_km > site.zone_km));          % none when zone_km is NaN

at_zone = false(n, 1);
if ~isnan(site.zone_km)
    at_zone = site.off;
end
[~, own] = sort(info.row(at_zone));            % back to the order of the site's own list
bs = info.sim_array_list_bs(at_zone, :);
bs = bs(own, :);
% OUTPUT: the zone is the shortest distance tried at which every set of draws passes, not a proven minimum
part2_result = struct(site_label=label, status=site.status, zone_km=site.zone_km, ...
    zone_range_km=[min(draw_sets.zone_km), max(draw_sets.zone_km)], moved_out_km=site.moved_km, ...
    over_limit_db=max(row(:, 5)), next_shorter_km=shorter_km, next_shorter_over_db=shorter_db, fails_above_km=fails_above, ...
    notes=[notes_of(z, site, fails_above, top); radius_note(cell_sim_data, label, site.zone_km, R.sim_radius_km)], limit_dbm=R.limit_dbm, percentile=R.percentile, margin=R.margin, move_list_margin=R.move_list_margin, ...
    off_id=S.id(at_zone), turnoff_list_bs=bs, zone_level_dbm=site.level, draw_sets=draw_sets, sets=sets);
part2_result.record = struct(key=run_key, set_key=set_key, draw_text=[key.text], base_seed=R.base_seed, draw_rev=R.draw_rev, mc_draw_sets=num_sets, ...
    seed=[key.seed], stream_base=[key.stream_base], generator="philox4x32_10", rule=key(1).rule, mc_size=R.mc_size, ...
    sim_radius_km=R.sim_radius_km, step_km=R.step_km, tf_full_turnoff=R.tf_full_turnoff, n_towers=n, part1_digest=info.part1_digest, ...
    code_sha256=code, code_files=code_files, matlab=string(version), computer=string(computer));
if opts.save_result
    other = finished(file, run_key, opts.tf_full_curve);  % another server might have finished: its file stays
    if ~isempty(other)
        part2_result = other;
        return
    end
    part2_run = struct(seconds=toc(started), finished=datetime("now", TimeZone="UTC"), workers=opts.workers);
    save_atomic_rev1(file, struct(part2_result=part2_result, part2_run=part2_run));
end

    function pass = computed(m, d)
        % Computes set m at distances d, keeps the results, and returns pass
        x = evaluate(m, d);
        done(m).distance_km = [done(m).distance_km; x.distance_km];
        done(m).off = [done(m).off, x.off];
        done(m).level_dbm = cat(1, done(m).level_dbm, x.level_dbm);
        done(m).pass = [done(m).pass; x.pass];
        pass = x.pass;
    end

    function x = evaluate(m, d)
        % Set m's turnoff list and aggregate check at distances d (km). Keeps nothing
        common = run_options(m);
        T = aggregate_turnoff_list_rev2(app, S, key(m), R, d, common{:});
        C = aggregate_check_rev2(app, S, key(m), R, T.off, common{:});
        x = struct(distance_km=T.distance_km, off=T.off, level_dbm=C.level_dbm, pass=C.pass);
    end

    function c = run_options(m)
        % The options of mc_run_step_rev2 for set m
        c = {"workers", opts.workers, "num_chunks", opts.num_chunks, "folder", chunk_folder(m), "file_key", set_key(m)};
    end

    function off = lists_at(d)
        % Each set's own list at distance d
        off = false(n, num_sets);
        for q = 1:num_sets
            if ~ismember(d, done(q).distance_km)
                computed(q, d);
            end
            off(:, q) = done(q).off(:, done(q).distance_km == d);
        end
    end

    function [pass, level] = check_list(off, d)
        % Every set with the list off. A set whose own list it is has its answer
        pass = false(1, num_sets);
        level = zeros(p, num_q, num_sets);
        for q = 1:num_sets
            at = done(q).distance_km == d;
            C = struct(level_dbm=done(q).level_dbm(at, :, :), pass=done(q).pass(at));
            if ~isequal(off, done(q).off(:, at))
                common = run_options(q);
                C = aggregate_check_rev2(app, S, key(q), R, off, common{:});
            end
            pass(q) = C.pass;
            level(:, :, q) = reshape(C.level_dbm, p, num_q);
        end
    end

    function f = full_curve(m)
        % Every step_km from 0 to the top for set m, compared with what the search found
        x = evaluate(m, union((0:R.step_km:top).', done(m).distance_km));
        [~, k] = ismember(done(m).distance_km, x.distance_km);
        if ~isequal(x.off(:, k), done(m).off) || ~isequal(x.level_dbm(k, :), done(m).level_dbm(:, :))
            error("agg:Part2", "%s: the full curve differs from the search at a distance both computed.", label);
        end
        f = struct(distance_km=x.distance_km, n_off=sum(x.off, 1).', level_dbm=x.level_dbm, pass=x.pass, zone_km=NaN, crossings=nnz(diff(x.pass)));
        last_fail = find([true; ~f.pass], 1, "last");     % 1 when every distance passes
        if last_fail <= numel(f.pass)
            f.zone_km = f.distance_km(last_fail);
        end
    end

    function db = over_limit(level)
        % level is 1 by antennas by criteria
        db = max(level - reshape(R.limit_dbm, 1, 1, []), [], "all");
    end
end

% ------------------------------------------------------------------------
function d = likely_distances(app, zone_km, sim_radius_km, step_km)
% Every distance a search visits when its zone is within 4 steps of zone_km
edge = zone_km + (-4:4)*step_km;
edge = edge(edge > 0 & edge <= sim_radius_km);
d = arrayfun(@(e) aggregate_zone_search_rev2(app, @(x) x(:) >= e, sim_radius_km, step_km).visited_km, edge, UniformOutput=false);
d = unique(vertcat(d{:}));
end

function t = radius_note(cell_sim_data, label, zone_km, radius_km)
% radius_note_rev2 with the site's own source and spacing. A folder from
% before the handset grid has no such columns: it holds towers
header = string(cell_sim_data(1, :));
k = [false; string(cell_sim_data(2:end, 1)) == label];
source = "base_stations";
spacing = NaN;
if any(header == "tx_source")
    source = string(cell_sim_data{k, header == "tx_source"});
end
if startsWith(source, "ue_") && any(header == "ue_grid_km")
    spacing = double(cell_sim_data{k, header == "ue_grid_km"});
end
t = radius_note_rev2(zone_km, radius_km, source, spacing);
end

function t = notes_of(z, site, fails_above, top)
% What a reader has to know about the zone, one string each
t = strings(0, 1);
lost = nnz(isnan([z.zone_km]));
if lost > 0
    t(end + 1, 1) = sprintf("%d of %d sets of draws aren't protected at the longest distance, %g km", lost, numel(z), top);
end
if site.moved_km > 0
    t(end + 1, 1) = sprintf("a set of draws fails at the largest zone of the sets, so the zone is %g km farther out", site.moved_km);
end
if ~isempty(fails_above)
    t(end + 1, 1) = sprintf("%d larger distance(s) above the zone fail for a set of draws with its own list, from %g to %g km: see the full curve (tf_full_curve)", ...
        numel(fails_above), fails_above(1), fails_above(end));
end
end

% ------------------------------------------------------------------------
function r = finished(file, run_key, tf_full_curve)
% The saved result, or [] when there is none for these inputs
r = [];
if isfile(file)
    try
        r = load(file, "part2_result").part2_result;
        if r.record.key ~= run_key || (tf_full_curve && isempty(r.sets(1).curve))
            r = [];
        end
    catch
        r = [];                                % damaged: it is computed and saved again
    end
end
end
