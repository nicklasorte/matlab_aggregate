function value = mc_run_step_rev2(app, S, key, step, mc_size, statistic, args, opts)
%MC_RUN_STEP_REV2 Run one Monte Carlo step in chunks, and join the chunks in order.
%   value = MC_RUN_STEP_REV2(app, S, key, step, mc_size, statistic, args)
%   draws the received power of every iteration (mc_received_power_rev2),
%   passes it to statistic (a handle to a named function), and joins the
%   results: value has one row per iteration.
%     x = statistic(app, P, S, args{:})   one row per iteration in P
%   The turnoff list uses mc_turnoff_count_rev2, and the aggregate check
%   uses mc_aggregate_power_rev2.
%
%   Name-value options. None of them changes a result
%     workers     parfor workers; 0 (default) runs on this process alone
%     num_chunks  mc_chunk_ranges_rev1's rule by default
%     max_values  most numbers in one power array (default 2e7, 160 MB). A
%                 chunk that needs more runs in blocks of iterations
%     folder      where the chunk files go; "" (default) saves none
%     name        start of each file name, <name>_c001_of_024.mat
%     file_key    text saved in each file. A file with other text isn't used
%
%   Chunk files. Several servers can run the same step in one folder. Each
%   works the missing chunks in its own random order and skips a chunk that
%   is there, and the first file stays. A file goes into place in one rename
%   (save_atomic_rev1), so no server reads half of one. A file that won't
%   load, or holds the wrong key or size, is recomputed and replaced. No
%   file is deleted and nothing waits for another server.
%   Every server reads the joined value from the files.
%
%   Errors: agg:Part2Chunks (a chunk still can't be read after 3 rounds).
%
%   Library: mc_received_power_rev2, mc_chunk_ranges_rev1, save_atomic_rev1,
%   and process_rand_stream_rev1 (matlab_single_entry), which sets the order
%   of the work only.
%
%   Rev2 checks its inputs and gives the same results as
%   mc_run_step_rev1.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app
    S (1, 1) struct {must_be_site_tables_rev1(S, ["id", "reliability", "fixed_dbm", "loss_db", "clutter_db"])}
    key (1, 1) struct {must_be_draw_key_rev1}
    step (1, 1) double {mustBeMember(step, 1:3)}
    mc_size (1, 1) double {mustBeInteger, mustBePositive}
    statistic (1, 1) function_handle
    args cell
    opts.workers (1, 1) double {mustBeInteger, mustBeNonnegative} = 0
    opts.num_chunks (1, :) double {mustBeInteger, mustBePositive} = []
    opts.max_values (1, 1) double {mustBePositive} = 2e7
    opts.folder (1, 1) string {mustBeFolderOrBlank} = ""
    opts.name (1, 1) string {mustBeNonzeroLengthText} = "chunk"
    opts.file_key (1, 1) string = ""
end
if isempty(opts.num_chunks)
    ranges = mc_chunk_ranges_rev1(app, mc_size);
else
    ranges = mc_chunk_ranges_rev1(app, mc_size, opts.num_chunks);
end
n = height(ranges);
block = max(1, floor(opts.max_values/numel(S.fixed_dbm)));
part = cell(n, 1);
if opts.folder == ""
    parfor (k = 1:n, opts.workers)
        part{k} = one_chunk(S, key, step, ranges(k, :), block, statistic, args);
    end
    value = vertcat(part{:});
    return
end

files = fullfile(opts.folder, opts.name + compose("_c%03d_of_%03d.mat", (1:n).', n));
file_key = opts.file_key;
max_rounds = 3;
for pass = 0:max_rounds
    for k = find(cellfun(@isempty, part)).'
        part{k} = read_chunk(files(k), file_key, ranges(k, :));
    end
    todo = find(cellfun(@isempty, part));
    if isempty(todo)
        value = vertcat(part{:});
        return
    elseif pass == max_rounds
        break
    end
    todo = todo(randperm(process_rand_stream_rev1(), numel(todo)));
    my_files = files(todo);
    my_ranges = ranges(todo, :);
    parfor (j = 1:numel(todo), opts.workers)
        if isempty(read_chunk(my_files(j), file_key, my_ranges(j, :)))     % another server might have it by now
            x = one_chunk(S, key, step, my_ranges(j, :), block, statistic, args);
            save_chunk(my_files(j), file_key, my_ranges(j, :), x);
        end
    end
end
error("agg:Part2Chunks", "%d chunk(s) can't be read back, the first is %s. Check the drive.", numel(todo), files(todo(1)));
end

% ------------------------------------------------------------------------
function x = one_chunk(S, key, step, range, block, statistic, args)
% The statistic of the iterations range(1) to range(2), at most block of them at a time
first = range(1):block:range(2);
x = cell(numel(first), 1);
for b = 1:numel(first)
    P = mc_received_power_rev2([], S, key, step, first(b):min(first(b) + block - 1, range(2)));
    x{b} = feval(statistic, [], P, S, args{:});
end
x = vertcat(x{:});
end

function save_chunk(file, file_key, range, x)
% Windows refuses to replace a file another server has open. That is fine
% when the file is a good one
try
    save_atomic_rev1(file, struct(key=file_key, iterations=range, value=x));
catch e
    if isempty(read_chunk(file, file_key, range))
        rethrow(e);
    end
end
end

function x = read_chunk(file, file_key, range)
% The chunk's value, or [] when the file is missing, damaged, or not this run's
x = [];
if ~isfile(file)
    return
end
try
    s = load(file);
    if isequal(string(s.key), file_key) && isequal(s.iterations, range) && size(s.value, 1) == range(2) - range(1) + 1
        x = s.value;
    end
catch
    x = [];                                    % damaged: the caller recomputes it
end
end

% ------------------------------------------------------------------------
function mustBeFolderOrBlank(folder)
if folder ~= ""
    mustBeFolder(folder)
end
end
