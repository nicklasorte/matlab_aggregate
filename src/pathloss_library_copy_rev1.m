function t = pathloss_library_copy_rev1(app, library, rev_folder, cell_sim_data, direction)
%PATHLOSS_LIBRARY_COPY_REV1 Share finished path loss between Rev folders.
%   Path loss is the slowest step. Runs that differ only in the protection
%   level, the tower power, or the percentages that they draw have the same
%   path loss. This function saves each site's files once, and gives them to
%   the next run.
%
%   Inputs:
%     library        the library folder. It is made when it isn't there
%     rev_folder     a Rev<number> folder, after Part 0 ("get") or after Part 1 ("put")
%     cell_sim_data  the run's table: header row, and one row for each site
%     direction      "get" copies from the library to the Rev folder, "put" the other way
%
%   Output:
%     t              table: data_label1, key, and status ("reused", "not in the library", "already done",
%                    "added", or "no path loss")
%
%   Files:   library/<key> has Part 1's files for one site without the label and Rev number in their
%            names, and its cache folders. The key is from pathloss_library_key_rev1.
%   Limits:  a copy can't put wrong path loss in a result. Part 1 compares its own digest (code, settings,
%            towers, and receive points) with the digest in every file, and computes the site again when
%            they differ. Part 2 compares the cache's towers and losses with the files.
%
%   See also pathloss_library_key_rev1, part1_calc_pathloss_clutter2108_dist_max64_rev18

arguments
    app
    library (1, 1) string {mustBeNonzeroLengthText}
    rev_folder (1, 1) string {mustBeFolder}
    cell_sim_data cell {must_be_cell_sim_data_rev1(cell_sim_data)}
    direction (1, 1) string {mustBeMember(direction, ["get", "put"])}
end
[~, leaf] = fileparts(strip(rev_folder, "right", filesep));
number = extractAfter(string(leaf), "Rev");
if ismissing(number)
    error("agg:Library", "The folder has to be named Rev<number>. It is %s.", leaf);
end
header = string(cell_sim_data(1, :));
labels = string(cell_sim_data(2:end, header == "data_label1"));
[key, status] = deal(strings(numel(labels), 1));
for j = 1:numel(labels)
    row = cell_sim_data(j + 1, :);
    for name = ["FreqMHz", "reliability", "confidence", "Tpol", "tf_clutter"]
        settings.(name) = double(row{header == name});
    end
    site = fullfile(rev_folder, labels(j));
    towers = load(fullfile(site, labels(j) + "_sim_array_list_bs.mat"), "sim_array_list_bs").sim_array_list_bs;
    rx = double(row{header == "base_protection_pts"});
    key(j) = pathloss_library_key_rev1(app, double(towers), rx, settings);
    shelf = fullfile(library, key(j));
    [here, there] = pathloss_library_files_rev1(labels(j), number, height(rx));
    here = fullfile(site, here);
    there = fullfile(shelf, there);
    if direction == "get"
        status(j) = get_site(here, there, site, shelf);
    else
        status(j) = put_site(here, there, site, shelf);
    end
end
t = table(labels, key, status, VariableNames=["data_label1", "key", "status"]);
end

function status = get_site(here, there, site, shelf)
% Library to Rev folder. The marker is last in the list, so a stopped copy looks unfinished to Part 1
if all(isfile(here))
    status = "already done";
elseif ~all(isfile(there))
    status = "not in the library";
else
    for d = reshape(dir(fullfile(shelf, "pathloss_*_rx_*")), 1, [])
        copyfile(fullfile(d.folder, d.name), fullfile(site, d.name));
    end
    for f = 1:numel(here)
        copy_atomic(there(f), here(f));
    end
    status = "reused";
end
end

function status = put_site(here, there, site, shelf)
% Rev folder to library. Files with the same digest are there already; another digest means newer code
inputs = numel(here) - 1;                          % part1_inputs is next to last, before the marker
if ~all(isfile(here))
    status = "no path loss";
    return
elseif all(isfile(there)) && isequal(digest_of(there(inputs)), digest_of(here(inputs)))
    status = "already done";
    return
end
% Another server may read the shelf now, so the files are made beside it and renamed into place
part = shelf + "_" + feature("getpid") + ".part";
mkdir(part);
for f = 1:numel(here)
    [~, name, ext] = fileparts(there(f));
    copyfile(here(f), fullfile(part, name + ext));
end
for d = reshape(dir(fullfile(site, "pathloss_*_rx_*")), 1, [])
    copyfile(fullfile(d.folder, d.name), fullfile(part, d.name));
end
if isfolder(shelf)
    rmdir(shelf, "s");
end
[ok, message] = movefile(part, shelf);
if ~ok && ~all(isfile(there))                      % all there: another server was first, with the same key
    error("agg:Library", "Couldn't save %s: %s.", shelf, message);
elseif ~ok
    rmdir(part, "s");
end
status = "added";
end

function d = digest_of(file)
% Part 1's digest (SHA-256) in a part1_inputs file
d = string(load(file, "part1_inputs").part1_inputs.digest);
end

function copy_atomic(from, to)
% A reader never sees half a file: copy beside the target, then rename
part = to + "_" + feature("getpid") + ".part";
copyfile(from, part);
option = javaArray("java.nio.file.CopyOption", 2);
option(1) = java.nio.file.StandardCopyOption.REPLACE_EXISTING;
option(2) = java.nio.file.StandardCopyOption.ATOMIC_MOVE;
java.nio.file.Files.move(java.io.File(char(part)).toPath(), java.io.File(char(to)).toPath(), option);
end
