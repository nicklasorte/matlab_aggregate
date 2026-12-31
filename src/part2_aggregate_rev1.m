function t = part2_aggregate_rev1(app, rev_folder, parallel_flag, workers, cell_sim_data, opts)
%PART2_AGGREGATE_REV1 Part 2 for every site: turnoff lists, aggregate checks, and zone distances.
%   t = PART2_AGGREGATE_REV1(app, rev_folder, parallel_flag, workers,
%       cell_sim_data) runs part2_aggregate_site_rev1 for each row of
%   cell_sim_data and returns a table, one row per site in that order:
%   data_label1, status, zone_km, zone_min_km and zone_max_km (the range over
%   the sets of draws, which covers random-draw noise only), n_off, towers,
%   draw_sets (how many), over_limit_db (level less limit for the worst set, antenna, and criterion at the zone
%   distance; NaN without one), next_shorter_over_db, and note (what a
%   reader has to know, as a rule empty). See part2_aggregate_site_rev1.
%   Nothing is written outside the site folders, so no summary can go stale.
%
%   parallel_flag 1 runs the chunks on the open pool, or opens one of
%   `workers`. 0 runs here. The results are the same. The pool has to be a
%   process pool. A thread-based one stops the run at the start.
%   Several servers can run one Rev folder: each takes the sites in its own
%   random order, skips finished ones, and shares the chunks of a site
%   another server is on. None waits for another.
%
%   A site that stops writes <label>_part2_error.mat (part2_error, the
%   message). The others still run, and the call ends with agg:Part2Failed.
%
%   Before this, run Part 1 and check_rev_folder_ready_rev1 with stage
%   "part2". Part 2 stops a site when Part 0 or Part 1 didn't finish it, or
%   when Part 1's path loss was made for other towers or other settings
%   (mc_site_tables_rev1). It can't check the towers when Part 1's cache is
%   gone, and then it warns.
%
%   Name-value options: look_ahead, tf_full_curve, and tf_recalc, as in
%   part2_aggregate_site_rev1.
%
%   Errors: agg:DrawKey (two sites with the same draws, before any work),
%   agg:ThreadPool (also before any work), agg:Part2Failed.
%
%   Library: part2_aggregate_site_rev1, mc_draw_key_rev2, save_atomic_rev1;
%   process_rand_stream_rev1 and p2p_worker_count_rev1 (matlab_single_entry).
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app
    rev_folder (1, 1) string {mustBeFolder}
    parallel_flag (1, 1) double {mustBeMember(parallel_flag, [0 1])}
    workers (1, 1) double {mustBeInteger, mustBeNonnegative}
    cell_sim_data cell {must_be_cell_sim_data_rev1(cell_sim_data, ["draw_rev", "base_seed", "mc_draw_sets"])}
    opts.look_ahead (1, 1) double {mustBeInteger, mustBePositive} = 4
    opts.tf_full_curve (1, 1) logical = false
    opts.tf_recalc (1, 1) logical = false
end
rev_folder = strip(rev_folder, "right", filesep);
label = string(cell_sim_data(2:end, 1));
n = numel(label);
[~, leaf] = fileparts(rev_folder);
header = string(cell_sim_data(1, :));
draw_rev = [cell_sim_data{2, header == "draw_rev"}, str2double(extractAfter(leaf, "Rev"))];
draw_rev = draw_rev(find(~isnan(draw_rev), 1));
num_sets = max([1, cell_sim_data{2:end, header == "mc_draw_sets"}]);
mc_draw_key_rev2(app, cell_sim_data{2, header == "base_seed"}, draw_rev, label.', 1:num_sets);   % stops when two sites or sets would share draws
if parallel_flag == 1 && workers > 0
    pool = open_pool(workers);
    workers = min(workers, pool.NumWorkers);
else
    workers = 0;
end
names = ["zone_km", "zone_min_km", "zone_max_km", "n_off", "towers", "draw_sets", "over_limit_db", "next_shorter_over_db"];
t = [table(label, repmat("failed", n, 1), VariableNames=["data_label1", "status"]), array2table(NaN(n, numel(names)), VariableNames=names)];
t.note = strings(n, 1);
failed = strings(0, 1);
for k = randperm(process_rand_stream_rev1(), n)
    error_file = fullfile(rev_folder, label(k), label(k) + "_part2_error.mat");
    try
        r = part2_aggregate_site_rev1(app, rev_folder, cell_sim_data, label(k), workers=workers, ...
            look_ahead=opts.look_ahead, tf_full_curve=opts.tf_full_curve, tf_recalc=opts.tf_recalc);
    catch e
        failed(end + 1, 1) = e.message; %#ok<AGROW> error path
        if isfolder(fileparts(error_file))
            save_atomic_rev1(error_file, struct(part2_error=e.message));
        end
        continue
    end
    if isfile(error_file)
        delete(error_file);
    end
    t.status(k) = r.status;
    n_off = NaN;
    if ~isnan(r.zone_km)
        n_off = numel(r.off_id);
    end
    t{k, names} = [r.zone_km, r.zone_range_km, n_off, r.record.n_towers, height(r.draw_sets), r.over_limit_db, r.next_shorter_over_db];
    t.note(k) = strjoin(r.notes, "; ");
end
if ~isempty(failed)
    error("agg:Part2Failed", "%d of %d site(s) stopped in Part 2:\n%s", numel(failed), n, strjoin(failed, newline));
end
end

function pool = open_pool(workers)
% The open process pool, or a new one, with this code on its path
pool = gcp("nocreate");
if isa(pool, "parallel.ThreadPool")
    error("agg:ThreadPool", "The open pool is thread-based, and Part 2 needs a process pool. Close it with delete(gcp(""nocreate"")), or use 0 workers.");
elseif isempty(pool)
    pool = parpool(p2p_worker_count_rev1(workers));   % at least 2 GB per worker, no more than the cores
end
if ~isdeployed                                 % a pool opened earlier might not have the path
    code = cellfun(@(f) fileparts(which(f)), {'part2_aggregate_rev1', 'stable_hash_rev1', 'process_rand_stream_rev1'}, UniformOutput=false);
    wait(parfevalOnAll(pool, @addpath, 0, code{:}));
end
end
