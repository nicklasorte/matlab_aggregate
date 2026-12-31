function out = init_aggregate_rev_folder_rev1(app, workbook, rev_folder, opts)
%INIT_AGGREGATE_REV_FOLDER_REV1 Build the Rev folder from the input workbook, or reuse one that matches.
%   out = INIT_AGGREGATE_REV_FOLDER_REV1(app, workbook, rev_folder) reads
%   the workbook and its tower file (none for ue_grid), builds cell_sim_data, and writes the
%   run files in rev_folder:
%     cell_sim_data and the run files of write_rev_folder_rev1
%     the 18 run files of write_aggregate_run_files_rev1
%     aggregate_cases.mat      table: which cases belong to one site
%     aggregate_rev_record.mat the record, written last
%   A Rev folder without the record isn't ready.
%
%   One workbook is one Rev folder. A folder that has a record is reused
%   only when the workbook, the tower file (for handsets, the US boundary
%   file of part0_us_boundary_rev1), the setup and Part 0 code (each by SHA-256), the settings, and cell_sim_data all equal the record. Otherwise the call
%   stops and asks for a new Rev folder, as the 7 GHz runner does, unless
%   tf_update is true.
%
%   Several servers. The first server takes the folder with an exclusive
%   file, aggregate_building.txt. A server that finds that file and no
%   record waits up to wait_s for the record, then stops. When the first
%   server has stopped (claim_is_dead_rev1), this one builds in its place. Every file is
%   written under a temporary name and renamed into place.
%
%   After a stopped build. When the build ran on another computer, nothing
%   here can tell that it stopped, so the error asks you to delete
%   aggregate_building.txt and run again with tf_recalculate set. With
%   tf_update true, a folder that has no record is then built again, as long
%   as its cell_sim_data.mat came from this function (single entry's has no
%   tower_file_sha256 column). Finished path loss stays.
%
%   Sites that left the run. When a site goes to run = no, or upper and lower
%   case changes in its label, its folder is moved to "set aside" in the Rev
%   folder (part0_set_aside_rev1). Nothing in it is deleted.
%
%   Name-value options
%     tf_update   true (default false) updates a folder whose record doesn't
%                 match: the run files and the record are written again.
%                 Parts 0, 1, and 2 then redo only what the change touches,
%                 because each one checks its own inputs. Use it only when
%                 no other server is working in the folder. It also builds a
%                 folder again that a stopped build left with no record
%     tf_itm_dll  0 (default) matlab_itm. It is one of the settings compared
%     pipeline    "aggregate" (default), or "single_entry": the site rows of
%                 single_entry_cell_sim_data_rev1, with no tower file. Give each
%                 pipeline its own folder
%     wait_s      how long to wait for another server's build (default 600)
%
%   Output struct: in (the workbook), towers (no rows for ue_grid), cell_sim_data, run, fdr,
%   cases, record, reused (true when the folder was there already), updated
%   (what had changed, when tf_update rewrote the folder), set_aside (the
%   new paths of the folders of sites that left the run), and
%   files (the run files written; empty when reused).
%
%   Errors: agg:RevFolder (a name that isn't Rev<number>, a folder that
%   isn't empty and has no record, a record that doesn't match, or a build
%   by another server that didn't finish), and the readers' own errors.
%
%   Library: read_aggregate_workbook_rev1, read_base_stations_rev1,
%   aggregate_cell_sim_data_rev3, write_aggregate_run_files_rev1,
%   file_sha256_rev1, save_atomic_rev1, and write_rev_folder_rev1
%   (matlab_single_entry), claim_take_rev1, claim_is_dead_rev1,
%   part0_set_aside_rev1, part0_us_boundary_rev1, and part0_code_sha256_rev1.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app
    workbook (1, 1) string {mustBeFile}
    rev_folder (1, 1) string {mustBeNonzeroLengthText}
    opts.tf_itm_dll (1, 1) double {mustBeMember(opts.tf_itm_dll, [0 1])} = 0
    opts.wait_s (1, 1) double {mustBeNonnegative} = 600
    opts.tf_update (1, 1) logical = false
    opts.pipeline (1, 1) string {mustBeMember(opts.pipeline, ["aggregate", "single_entry"])} = "aggregate"
end
rev_folder = strip(rev_folder, "right", filesep);
[~, leaf] = fileparts(rev_folder);
if isempty(regexp(leaf, "^Rev(0|[1-9]\d*)$", "once"))
    error("agg:RevFolder", "rev_folder must end in Rev<number> with no leading zero, not ""%s"".", leaf);
end

% Everything is read and checked before anything is written
in = read_aggregate_workbook_rev1(app, workbook);
single = opts.pipeline == "single_entry";
handsets = ~single && in.Run.tx_source == "ue_grid";
builder = "aggregate_cell_sim_data_rev3";
if single || handsets                              % Part 0 makes the grid of each site
    towers = array2table(zeros(0, 6), VariableNames=["latitude", "longitude", "height_m", "azimuth_deg", "id", "area_code"]);
    tower_sha = "";
else
    towers = read_base_stations_rev1(app, in.base_station_file);
    tower_sha = file_sha256_rev1(in.base_station_file);
end
if single
    builder = "single_entry_cell_sim_data_rev1";
    [cell_sim_data, run, fdr, cases] = single_entry_cell_sim_data_rev1(app, in);
else
    [cell_sim_data, run, fdr, cases] = aggregate_cell_sim_data_rev3(app, in);
end
run.tf_itm_dll = opts.tf_itm_dll;
record = struct(workbook_sha256=file_sha256_rev1(workbook), tower_file_sha256=tower_sha, ...
    code_sha256=aggregate_build_code_sha256_rev1(opts.pipeline), ...
    settings=struct(tf_itm_dll=opts.tf_itm_dll, builder="init_aggregate_rev_folder_rev1", ...
    cell_sim_data_builder=builder));
record.cell_sim_data = cell_sim_data;
if handsets                                        % the file that says where the United States ends
    [~, record.us_boundary_sha256] = part0_us_boundary_rev1();
end
out = struct(reused=true, updated=strings(0, 1), set_aside=strings(0, 1), files=strings(0, 1));
out.in = in;
out.towers = towers;
out.cell_sim_data = cell_sim_data;
out.run = run;
out.fdr = fdr;
out.cases = cases;
out.record = record;

if ~isfolder(rev_folder)
    [ok, msg] = mkdir(rev_folder);
    if ~ok
        error("agg:RevFolder", "Can't make %s: %s", rev_folder, msg);
    end
end
[~, a] = fileattrib(rev_folder);
rev_folder = string(a.Name);                       % the full path: Java doesn't know "~"
record_file = fullfile(rev_folder, "aggregate_rev_record.mat");
claim = fullfile(rev_folder, "aggregate_building.txt");
labels = string(cell_sim_data(2:end, 1));
redo = "tf_recalculate set (""part2"" keeps finished path loss)";
taken_over = false;
t0 = tic;
while ~isfile(record_file) && ~claim_take_rev1(claim)
    % Another server is building. Wait for its record, with a limit. When
    % that server has stopped, build in its place
    if claim_is_dead_rev1(claim)
        delete(claim);
        taken_over = true;
        continue
    elseif toc(t0) >= opts.wait_s
        error("agg:RevFolder", "%s was started by another build that hasn't finished (%s). If that build was stopped, delete %s and run again with %s.", ...
            rev_folder, strip(claim_text(claim)), claim, redo);
    end
    pause(1);
end
if isfile(record_file)
    old = load_record(record_file);
    differs = ["workbook_sha256", "tower_file_sha256", "code_sha256", "settings", "cell_sim_data", "us_boundary_sha256"];
    differs = differs(isfield(record, differs));       % the last one only with handsets
    differs = differs(arrayfun(@(n) ~isfield(old, n) || ~isequaln(old.(n), record.(n)), differs));
    what = replace(differs, ["workbook_sha256", "tower_file_sha256", "code_sha256", "cell_sim_data", "us_boundary_sha256"], ["the workbook", "the tower file", "the code", "the site rows", "the US boundary"]);
    if isempty(what) && opts.tf_update
        [~, left] = part0_set_aside_rev1(app, rev_folder, labels, tf_move=false);
        what = repmat("the list of sites", 1, ~isempty(left));       % left there by an earlier version
    end
    if ~isempty(what)
        if ~opts.tf_update
            error("agg:RevFolder", "%s was built from different inputs (%s). Use a new Rev folder, or set tf_recalculate to update this one.", ...
                rev_folder, strjoin(what, ", "));
        end
        delete(claim);                             % the claim of the finished build
        if ~claim_take_rev1(claim)
            error("agg:RevFolder", "Another server is updating %s. Run again without tf_recalculate when it's done.", rev_folder);
        end
        delete(record_file);                       % without it, a folder that is half updated isn't ready
        taken_over = true;
        out.updated = what(:);
    else
        return
    end
end

% This server holds the claim and builds. Nothing else may be in the folder
d = dir(rev_folder);
other = setdiff(string({d.name}), [".", "..", "aggregate_building.txt"]);
other = other(~startsWith(other, ".") & ~matches(other, regexpPattern("tp[0-9a-f_\-]{30,}(\.part)?\.mat")));   % a killed save leaves tp<number>.mat
if ~isempty(other) && ~taken_over               % after a stopped build, they are its files, and are written again
    ours = is_our_folder(rev_folder, single);
    if ~(ours && opts.tf_update)
        delete(claim);
        if ours
            error("agg:RevFolder", "%s has no record: a build or an update of it was stopped. Run again with %s.", rev_folder, redo);
        end
        error("agg:RevFolder", "%s isn't empty and has no record (%s). Use an empty folder named Rev<number>.", rev_folder, strjoin(other(1:min(3, end)), ", "));
    end
end
try
    out.set_aside = part0_set_aside_rev1(app, rev_folder, labels);
    files = write_rev_folder_rev1(app, rev_folder, cell_sim_data, run);
    files = files(:);
    if ~single
        files = [files; write_aggregate_run_files_rev1(app, rev_folder, cell_sim_data, run, towers)];
    end
    save_atomic_rev1(fullfile(rev_folder, "aggregate_cases.mat"), struct(aggregate_cases=cases));
    save_atomic_rev1(record_file, struct(aggregate_rev_record=record));   % last: a Rev folder without it isn't ready
catch e
    id = fopen(claim, "a");                    % a server that waits stops at once
    if id > 0
        fprintf(id, "FAILED: %s\n", e.message);
        fclose(id);
    end
    rethrow(e);
end
out.reused = false;
out.files = [files; fullfile(rev_folder, ["aggregate_cases.mat"; "aggregate_rev_record.mat"])];
end

function tf = is_our_folder(rev_folder, single)
% True when this function wrote the folder's cell_sim_data.mat, which comes first
tf = false;
try
    c = load(fullfile(rev_folder, "cell_sim_data.mat"), "cell_sim_data").cell_sim_data;
    names = ["tower_file_sha256", "sizing_mode"];  % a column that each pipeline's rows have and the other's don't
    tf = iscell(c) && any(string(c(1, :)) == names(1 + single));
catch                                              % missing or damaged: not known to be ours
end
end

function r = load_record(file)
% The record, with a bounded retry: another server may have just renamed it
for t = 1:10
    try
        r = load(file, "aggregate_rev_record").aggregate_rev_record;
        return
    catch e
        if t == 10
            error("agg:RevFolder", "Can't read %s: %s", file, e.message);
        end
        pause(0.5);
    end
end
end

function s = claim_text(claim)
% What the claim file says, or "" when it can't be read
s = "";
if isfile(claim)
    try
        s = string(fileread(claim));
    catch
    end
end
end
