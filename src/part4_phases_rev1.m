function out = part4_phases_rev1(app, rev_folders, cell_sim_data, receivers, out_folder, opts)
%PART4_PHASES_REV1 The people inside the zones in each protection phase, from the sites of one Rev folder or several.
%   out = PART4_PHASES_REV1(app, rev_folders, cell_sim_data, receivers,
%       out_folder) counts Part 4 once for each phase (2026-12-29).
%   A receiver is in phase p when its last_phase is p or more. So the
%   phases, and the sites in each, come from the workbook (last_phase on
%   Locations).
%   Mitigation: a phase has the rows of Part 3 only when every receiver in
%   it has reductions to try (array_mitigation). When one or more has only
%   0 dB, the whole phase is counted at 0 dB: Part 2's circle and turnoff
%   list. So with a list for the permanent sites alone, the phases with the
%   temporary sites have no mitigation (2026-12-29).
%     rev_folders     string array: the folders that hold the sites. The
%                     permanent sites can be in one, with more iterations,
%                     and the temporary ones in another
%     cell_sim_data   cell array: each folder's cell_sim_data. {} reads the
%                     one that each folder holds
%     receivers       table of data_label1, site_id, and last_phase, such as
%                     the workbook's Locations. A receiver on it that no
%                     folder holds is named in missing
%     out_folder      where the results go. It is made when it isn't there
%
%   Files: <out_folder>/part4_phase1, part4_phase2, and so on, each with
%   everything that part4_population_rev1 writes, and phases_summary.xlsx,
%   with one row for each phase, mitigation, and zone shape. A phase with
%   no receiver in the folders is left out. These are results: keep
%   them out of Git.
%
%   Output struct
%     summary   phase, places and receivers (in the phase and the folders),
%               missing (receivers of the phase that no folder holds), then
%               the columns of part4_population_rev1's summary
%     phase     1 by phases struct: number and part4 (its output)
%
%   Name-value options: census, tf_recalc, and tf_maps, as in
%   part4_population_rev1. And:
%     single_entry        the finished single-entry Rev folder of the same
%                         receivers, or several folders. Each zone is then the union of the
%                         aggregate's and single entry's (merge_zones_rev1).
%                         "" (the default) counts the aggregate alone
%     single_reliability  the ITM time percentage of the single-entry zones.
%                         Needed with single_entry
%     tf_circle           false leaves out the circles of the zone distance and the
%                         zones by azimuth, so only the boundary (hull) is
%                         counted. true by default
%   The two runs have to be for the same receivers: antennas, path loss
%   frequency, I/N, noise, receive gain and bandwidth, and EIRP. A difference stops the call and names the column.
%
%   Errors: agg:Merge, agg:Part4 (a receiver in two folders, or in none of the rows of
%   receivers, or a bad last_phase), and Part 4's.
%
%   Library: aggregate_zone_table_rev1, add_single_entry_rev1,
%   part4_population_rev1,
%   site_reductions_rev1.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app
    rev_folders (1, :) string {mustBeNonempty}
    cell_sim_data (1, :) cell
    receivers table
    out_folder (1, 1) string
    opts.census struct = struct([])
    opts.tf_recalc (1, 1) logical = false
    opts.tf_maps (1, 1) logical = true
    opts.single_entry (1, :) string = ""
    opts.single_reliability (1, 1) double = NaN
    opts.tf_circle (1, 1) logical = true
end
if isempty(cell_sim_data)
    cell_sim_data = arrayfun(@(f) load(fullfile(f, "cell_sim_data.mat")).cell_sim_data, rev_folders, UniformOutput=false);
end
if numel(rev_folders) ~= numel(cell_sim_data)
    error("agg:Part4", "There are %d Rev folders and %d cell_sim_data.", numel(rev_folders), numel(cell_sim_data));
end
if ~all(ismember(["data_label1", "site_id", "last_phase"], string(receivers.Properties.VariableNames)))
    error("agg:Part4", "receivers needs the columns data_label1, site_id, and last_phase.");
end
label = string(receivers.data_label1);
last_phase = double(receivers.last_phase);
if any(~(last_phase >= 1 & last_phase == round(last_phase)))
    error("agg:Part4", "last_phase must be a whole number, 1 or more, for every receiver: %s.", strjoin(label(~(last_phase >= 1 & last_phase == round(last_phase))), ", "));
end
T = cell(1, numel(rev_folders));
held = strings(0, 1);
off = strings(0, 1);                               % the receivers whose only reduction is 0 dB
for k = 1:numel(rev_folders)
    T{k} = aggregate_zone_table_rev1(app, rev_folders(k), cell_sim_data{k}, site_id=receivers(:, ["data_label1", "site_id"]));
    own = string(cell_sim_data{k}(2:end, 1));
    only_0 = arrayfun(@(s) isequal(site_reductions_rev1(app, rev_folders(k), cell_sim_data{k}, s), 0), own);
    off = [off; own(only_0)]; %#ok<AGROW> a few folders
    held = [held; string(cell_sim_data{k}(2:end, 1))]; %#ok<AGROW> a few folders
end
if numel(unique(held)) < numel(held)
    [~, first] = unique(held, "stable");
    error("agg:Part4", "A receiver is in more than one Rev folder: %s.", strjoin(unique(held(setdiff(1:numel(held), first))), ", "));
end
T = vertcat(T{:});
if any(opts.single_entry ~= "")
    if isnan(opts.single_reliability)
        error("agg:Merge", "single_reliability is blank: which percentage of the single-entry zones to use?");
    end
    T = add_single_entry_rev1(app, T, cell_sim_data, opts.single_entry, opts.single_reliability);
end
if ~opts.tf_circle                                 % a site with no finished result keeps its row
    T = T(~(ismember(T.shape, ["circle", "azimuth"]) & ismember(T.status, ["protected", "no_zone_needed"])), :);
end
if ~isfolder(out_folder)
    mkdir(out_folder);
end
rows = {};
phase = struct(number={}, part4={});
for p = 1:max(last_phase)
    on = last_phase >= p;
    here = on & ismember(label, held);
    if ~any(here)
        continue
    end
    rows_p = T(ismember(T.data_label1, label(here)), :);
    % BRANCH: one receiver with a reduction of 0 dB only takes Part 3's rows out of the whole phase
    if any(ismember(label(here), off))
        rows_p = rows_p(rows_p.source ~= "part3", :);              % 0 dB for the whole phase
    end
    r = part4_population_rev1(app, out_folder, {}, zones=rows_p, name="part4_phase" + p, ...
        tag="phase" + p, census=opts.census, tf_recalc=opts.tf_recalc, tf_maps=opts.tf_maps);
    phase(end + 1) = struct(number=p, part4=r); %#ok<AGROW> three phases
    n = height(r.summary);
    place = string(receivers.site_id(here));
    % CHECK: every blank site_id gets the label of the first receiver, so several receivers without a site_id
    % count as one place in the places column. The people don't depend on it. union_zones_rev1 fills site_id first
    place(ismissing(place) | place == "") = label(find(here, 1));
    rows{end + 1, 1} = [table(repmat(p, n, 1), repmat(numel(unique(place)), n, 1), repmat(nnz(here), n, 1), ...
        repmat(strjoin(label(on & ~here), ", "), n, 1), VariableNames=["phase", "places", "receivers", "missing"]), r.summary]; %#ok<AGROW>
end
summary = vertcat(rows{:});
file = fullfile(out_folder, "phases_summary.xlsx");
if isfile(file)
    delete(file);
end
writetable(summary, file);
out = struct(summary=summary, phase=phase, merged=T);
end
