function labels = single_entry_record_rev1(app, rev_folder, cell_sim_data)
%SINGLE_ENTRY_RECORD_REV1 Write down which inputs the finished single-entry zones of a Rev folder belong to.
%   labels = SINGLE_ENTRY_RECORD_REV1(app, rev_folder, cell_sim_data) writes
%   <label>_single_entry_record.mat in the folder of each site that has
%   zones, and returns those sites. run_single_entry_rev1 calls it after
%   Part 2. The record holds:
%     row_hash      the hash of the site's cell_sim_data row
%     part2_digest  the digest that Part 2 saved with the zones
%   zone_table_single_rev1 compares both, so zones that are older than their
%   inputs don't pass as current (RT-312). The hash covers the whole row, so
%   a changed note also counts as a change. Run single entry again: it skips
%   the finished parts, and writes the record.
%
%   Library: stable_hash_rev1, save_atomic_rev1.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app %#ok<INUSA> app keeps the shared call signature
    rev_folder (1, 1) string {mustBeFolder}
    cell_sim_data cell {must_be_cell_sim_data_rev1(cell_sim_data)}
end
rev_folder = strip(rev_folder, "right", filesep);
[~, leaf] = fileparts(rev_folder);
labels = string(cell_sim_data(2:end, 1));
has = false(size(labels));
for k = 1:numel(labels)
    folder = fullfile(rev_folder, labels(k));
    file = fullfile(folder, labels(k) + "_ITM_" + erase(leaf, "Rev") + "_zones.mat");
    if ~isfile(file)
        continue
    end
    has(k) = true;
    digest = string(load(file, "part2_digest").part2_digest);
    save_atomic_rev1(fullfile(folder, labels(k) + "_single_entry_record.mat"), ...
        struct(row_hash=string(stable_hash_rev1(cell_sim_data([1, k + 1], :))), part2_digest=digest));
end
labels = labels(has);
end
