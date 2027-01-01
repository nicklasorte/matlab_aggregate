function files = write_aggregate_run_files_rev1(app, rev_folder, cell_sim_data, run, towers)
%WRITE_AGGREGATE_RUN_FILES_REV1 The run files the old aggregate wrapper loads and write_rev_folder_rev1 doesn't write.
%   files = WRITE_AGGREGATE_RUN_FILES_REV1(app, rev_folder, cell_sim_data,
%       run, towers)
%   saves 18 files in rev_folder, one variable per .mat file named after it.
%   neighborhood_wrapper_rev23_ue_grid (General_Movelist) loads 27 run files
%   through load_data_* functions that wait forever for a missing file.
%   write_rev_folder_rev1 (matlab_single_entry) writes 9 of them. These are
%   the rest.
%
%   File and where its value comes from
%     mc_size, sim_radius_km, margin, move_list_margin, tf_full_binary_search,
%     min_binaray_spacing, tf_opt, tf_full_turnoff, mc_percentile
%                              run, which holds the Run sheet's values
%     move_list_reliability, agg_check_reliability
%                              run, as columns, or run.reliability when run
%                              doesn't have them
%     building_loss, deployment_percentage, maine_exception
%                              the cell_sim_data columns of those names. Every
%                              row has to hold the same value. Part 2 loads
%                              the first two and doesn't use them.
%                              maine_exception has to be 0
%     tf_test                  0: the test branch of the old Part 2 is off
%     bs_eirp_dist             [reliability, zeros]: no EIRP distribution, as
%                              the old aggregate init script saves it with
%                              tf_no_bs_dist = 1. Loaded, not used
%     cell_aas_dist_data       2-by-1 cell {(-180:2:180).', zeros(181, K)}: the
%                              same script's layout when there is no
%                              three-sector pattern
%     base_station_latlonheight   every tower: latitude, longitude, height,
%                              azimuth, ID, 1, area code (the same script's
%                              columns). Loaded, not used. 0-by-7 for
%                              handsets, which have no tower file
%
%   Inputs
%     rev_folder     the Rev folder; it must exist
%     cell_sim_data  from aggregate_cell_sim_data_rev3
%     run            the run struct from the same function
%     towers         table from read_base_stations_rev1
%
%   Output: files, the full paths written (string column, 18 rows).
%
%   Errors: agg:RunFiles (a missing run value, a value that isn't one
%   number, a column that differs between rows, or maine_exception not 0).
%
%   Library: save_atomic_rev1.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app %#ok<INUSA> app keeps the shared call signature
    rev_folder (1, 1) string {mustBeFolder}
    cell_sim_data cell {must_be_cell_sim_data_rev1(cell_sim_data)}
    run (1, 1) struct
    towers table
end
scalars = ["mc_size", "sim_radius_km", "margin", "move_list_margin", "tf_full_binary_search", ...
    "min_binaray_spacing", "tf_opt", "tf_full_turnoff", "mc_percentile"];
lost = setdiff([scalars, "reliability"], string(fieldnames(run)), "stable");
if ~isempty(lost)
    error("agg:RunFiles", "run has no field %s.", strjoin(lost, ", "));
end
v = struct();
for name = scalars
    v.(name) = one_number(run.(name), name);
end
rel = double(run.reliability(:));
if isempty(rel) || any(~isfinite(rel))
    error("agg:RunFiles", "run.reliability needs one or more finite values.");
end
for name = ["move_list_reliability", "agg_check_reliability"]
    v.(name) = rel;                                % the whole list, unless run has its own
    if isfield(run, name)
        v.(name) = double(run.(name)(:));
    end
    if isempty(v.(name)) || ~all(ismember(v.(name), rel))
        error("agg:RunFiles", "run.%s needs one or more values, each of them on run.reliability.", name);
    end
end

header = string(cell_sim_data(1, :));
for name = ["building_loss", "deployment_percentage", "maine_exception"]
    col = find(header == name);
    if ~isscalar(col)
        error("agg:RunFiles", "cell_sim_data needs one %s column.", name);
    end
    x = cell_sim_data(2:end, col);
    if ~isequaln(x, repmat(x(1), size(x)))
        error("agg:RunFiles", "%s differs between rows of cell_sim_data. The old Part 2 loads one value for the Rev folder.", name);
    end
    v.(name) = one_number(x{1}, name);
end
if v.maine_exception ~= 0
    error("agg:RunFiles", "maine_exception is %g. It has to be 0.", v.maine_exception);
end
v.tf_test = 0;
v.bs_eirp_dist = [rel, zeros(numel(rel), 1)];
v.cell_aas_dist_data = {(-180:2:180).'; zeros(181, numel(rel))};
need = ["latitude", "longitude", "height_m", "azimuth_deg", "id", "area_code"];
lost = setdiff(need, string(towers.Properties.VariableNames), "stable");
if ~isempty(lost)
    error("agg:RunFiles", "towers has no column %s.", strjoin(lost, ", "));
end
v.base_station_latlonheight = [towers.latitude, towers.longitude, towers.height_m, towers.azimuth_deg, towers.id, ...
    ones(height(towers), 1), towers.area_code];

names = string(fieldnames(v));
files = fullfile(rev_folder, names + ".mat");
for k = 1:numel(names)
    save_atomic_rev1(files(k), struct(names(k), {v.(names(k))}));
end
end

function x = one_number(x, name)
% x as a double, or an error when it isn't one finite number
if ~(isnumeric(x) || islogical(x)) || ~isscalar(x) || ~isfinite(x)
    error("agg:RunFiles", "%s must be one finite number.", name);
end
x = double(x);
end
