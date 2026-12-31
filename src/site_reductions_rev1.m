function m = site_reductions_rev1(app, rev_folder, cell_sim_data, label)
%SITE_REDUCTIONS_REV1 The EIRP reductions that Part 3 tries at one site.
%   m = SITE_REDUCTIONS_REV1(app, rev_folder, cell_sim_data, label) returns
%   the site's array_mitigation from cell_sim_data, in dB, as a row. Each
%   site can have another list (2026-12-29). Only 0 means that Part 3
%   does nothing there. A Rev folder from before this column uses the run
%   file mitigation_dB.mat for every site. m is [] when that is missing too.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app %#ok<INUSA> app keeps the shared call signature
    rev_folder (1, 1) string
    cell_sim_data cell {must_be_cell_sim_data_rev1(cell_sim_data)}
    label (1, 1) string
end
m = [];
col = find(string(cell_sim_data(1, :)) == "array_mitigation", 1);
if ~isempty(col)
    row = find(string(cell_sim_data(2:end, 1)) == label, 1) + 1;
    m = cell_sim_data{row, col};
end
if isempty(m)
    try
        m = load(fullfile(rev_folder, "mitigation_dB.mat"), "mitigation_dB").mitigation_dB;
    catch
        return
    end
end
m = reshape(double(m), 1, []);
end
