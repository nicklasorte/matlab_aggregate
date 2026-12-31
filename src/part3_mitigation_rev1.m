function t = part3_mitigation_rev1(app, rev_folder, parallel_flag, workers, cell_sim_data, opts)
%PART3_MITIGATION_REV1 Part 3 for every site: mitigation tiers inside Part 2's zones.
%   t = PART3_MITIGATION_REV1(app, rev_folder, parallel_flag, workers,
%       cell_sim_data) runs part3_mitigation_site_rev1 for each row of
%   cell_sim_data and returns a table, one row per site in that order:
%     data_label1, status
%     part2_zone_km   Part 2's distance
%     n_inside        towers inside it
%     n_off           towers that still go off
%     n_changed       towers that go off or get a reduction
%     margin_used_db  list margin added so that every set of draws passes.
%                     0 as a rule
%     over_limit_db   level less limit with the list: the worst set,
%                     antenna, and criterion
%     tier_names, tier_towers   cells: the tiers ("off", "30dB", ...,
%                     "none") and the towers in each
%     zone_km         cell: the farthest tower of each tier's zone
%     note
%   The reductions are the run's mitigation_dB. With only 0 dB, every site
%   is "skipped".
%
%   parallel_flag, workers, and several servers work as in
%   part2_aggregate_rev1: the results are the same, the pool has to be a
%   process pool, and each server takes the sites in its own random order.
%   A site that stops writes <label>_part3_error.mat (part3_error, the
%   message). The others still run, and the call ends with agg:Part3Failed.
%
%   Run Part 2 first. A site whose Part 2 result is missing or out of date
%   gets Part 2 here, before its Part 3.
%
%   Name-value options: tf_recalc and tf_maps, as in
%   part3_mitigation_site_rev1.
%
%   Errors: agg:ThreadPool (before any work), agg:Part3Failed.
%
%   Library: part3_mitigation_site_rev1, save_atomic_rev1;
%   process_rand_stream_rev1 and p2p_worker_count_rev1 (matlab_single_entry).
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app
    rev_folder (1, 1) string {mustBeFolder}
    parallel_flag (1, 1) double {mustBeMember(parallel_flag, [0 1])}
    workers (1, 1) double {mustBeInteger, mustBeNonnegative}
    cell_sim_data cell {must_be_cell_sim_data_rev1(cell_sim_data)}
    opts.tf_recalc (1, 1) logical = false
    opts.tf_maps (1, 1) logical = false
end
rev_folder = strip(rev_folder, "right", filesep);
label = string(cell_sim_data(2:end, 1));
n = numel(label);
if parallel_flag == 1 && workers > 0
    pool = open_pool(workers);
    workers = min(workers, pool.NumWorkers);
else
    workers = 0;
end
names = ["part2_zone_km", "n_inside", "n_off", "n_changed", "margin_used_db", "over_limit_db"];
t = [table(label, repmat("failed", n, 1), VariableNames=["data_label1", "status"]), array2table(NaN(n, numel(names)), VariableNames=names)];
t.tier_names = cell(n, 1);
t.tier_towers = cell(n, 1);
t.zone_km = cell(n, 1);
t.note = strings(n, 1);
failed = strings(0, 1);
for k = randperm(process_rand_stream_rev1(), n)
    error_file = fullfile(rev_folder, label(k), label(k) + "_part3_error.mat");
    try
        r = part3_mitigation_site_rev1(app, rev_folder, cell_sim_data, label(k), workers=workers, tf_recalc=opts.tf_recalc, tf_maps=opts.tf_maps);
    catch e
        failed(end + 1, 1) = e.message; %#ok<AGROW> error path
        if isfolder(fileparts(error_file))
            save_atomic_rev1(error_file, struct(part3_error=e.message));
        end
        continue
    end
    if isfile(error_file)
        delete(error_file);
    end
    t.status(k) = r.status;
    t{k, names} = [r.part2_zone_km, r.n_inside, r.n_off, r.n_changed, r.margin_used_db, r.over_limit_db];
    t.tier_names{k} = r.tier_names;
    t.tier_towers{k} = r.tier_towers;
    if ~isempty(r.zones)
        t.zone_km{k} = r.zones.max_km.';
    end
    t.note(k) = strjoin(r.notes, "; ");
end
if ~isempty(failed)
    error("agg:Part3Failed", "%d of %d site(s) stopped in Part 3:\n%s", numel(failed), n, strjoin(failed, newline));
end
end

function pool = open_pool(workers)
% As in part2_aggregate_rev1
pool = gcp("nocreate");
if isa(pool, "parallel.ThreadPool")
    error("agg:ThreadPool", "The open pool is thread-based, and Part 3 needs a process pool. Close it with delete(gcp(""nocreate"")), or use 0 workers.");
elseif isempty(pool)
    pool = parpool(p2p_worker_count_rev1(workers));   % at least 2 GB per worker, no more than the cores
end
if ~isdeployed                                 % a pool opened earlier might not have the path
    code = cellfun(@(f) fileparts(which(f)), {'part3_mitigation_rev1', 'stable_hash_rev1', 'process_rand_stream_rev1'}, UniformOutput=false);
    wait(parfevalOnAll(pool, @addpath, 0, code{:}));
end
end
