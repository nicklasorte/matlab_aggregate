function [cell_sim_data, run, fdr, cases] = single_entry_cell_sim_data_rev1(app, in)
%SINGLE_ENTRY_CELL_SIM_DATA_REV1 cell_sim_data and run values for single entry, from the aggregate's workbook.
%   [cell_sim_data, run, fdr, cases] = SINGLE_ENTRY_CELL_SIM_DATA_REV1(app, in)
%   takes the struct from read_aggregate_workbook_rev1 and returns what
%   aggregate_cell_sim_data_rev3 returns, for a single-entry run: the largest
%   area where one tower, or one handset, by itself exceeds the limit.
%
%   The same as the aggregate, from the same workbook cells: the site and its
%   antennas, the receive gain, noise, in_ratio, FDR, the tower EIRP
%   (bs_eirp_dbm_mhz), the path loss frequency, and tf_clutter.
%   Only for single entry
%     tx_source       grid: one possible tower at each grid point
%     tx_height_m     the site's own, or the Run value
%     grid_spacing    the Run value (km). Part 0 lowers it to a 30th of a small radius
%     reliability     single_reliability: a zone for each ITM time percentage
%     sizing_mode     2: sim_radius_km in every direction
%     steps_per_distance   30: the grid is at least 30 steps wide, so that
%                     every direction has a line of points at its edge. With
%                     15, half of the directions had none, and Part 2 left
%                     them at 1 km (red team RT-309)
%     mitigation_dB   the site's array_mitigation: a zone for each EIRP
%                     reduction, as if every tower had it
%   One handset (tx_source ue_grid; 2026-12-30). The EIRP is ue_eirp_dbm in
%   the whole carrier, and so is the limit. The height is ue_height_m, and
%   every handset has P.2108 clutter. Part 2 adds the clutter at the same
%   percentage as the ITM path loss, so ue_single_reliability 50 is 50% and
%   50%. The clutter is 0 dB under 0.25 km. From 0.25 km it follows the P.2108
%   curve, which is flat past 2 km (2026-12-30). Under 1 km, the path loss is
%   free space, because ITM starts at 1 km. Spacing and radius are
%   ue_single_grid_km and ue_single_radius_km. The spacing is also the distance to
%   the closest grid point (min_dist_km). There is no mitigation.
%
%   dpa_threshold and required_pathloss are single entry's own
%   (part0_dpa_threshold_rev1), with its constant and its rounding to a whole
%   dB (2026-12-29: both limit formulas stay).
%
%   Values that only the aggregate uses, such as mc_size and the seed, are at
%   their defaults or left out, so that a change to one of them doesn't make
%   single entry run again.
%
%   Errors: agg:CellSimData (no EIRP, height, spacing, or reliability), and
%   those of aggregate_cell_sim_data_rev3.
%
%   Library: aggregate_cell_sim_data_rev3, and cell_sim_data_columns_rev1,
%   part0_dpa_threshold_rev1, and stable_hash_rev1 (matlab_single_entry).
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app
    in (1, 1) struct {must_have_fields_rev1(in, ["Run", "Locations", "Points", "Satellites", "Selectivity"])}
end
handset = in.Run.tx_source == "ue_grid";
if ~handset
    in.Run.tx_source = "base_stations";            % the tower EIRP and a limit per MHz
end
in.base_station_file = "";                         % no tower file: the grid takes its place
r = in.Run;
L = in.Locations(in.Locations.run == 1, :);
% BRANCH: one handset (tx_source ue_grid) or one tower. Each has its own EIRP, spacing, radius, and percentages
if handset
    height_m = repmat(r.ue_height_m, height(L), 1);
    [eirp, spacing_km, radius_km, rel] = deal(r.ue_eirp_dbm, r.ue_single_grid_km, r.ue_single_radius_km, r.ue_single_reliability);
else
    height_m = fillmissing(L.tx_height_m, "constant", r.tx_height_m);
    [eirp, spacing_km, radius_km, rel] = deal(r.bs_eirp_dbm_mhz, r.grid_spacing, r.sim_radius_km, r.single_reliability);
end
if any(isnan(height_m)) || anynan([eirp, spacing_km, radius_km]) || isempty(rel) || anynan(rel)
    error("agg:CellSimData", "Single entry needs an EIRP, a height, a grid spacing, a radius, and a list of percentages for its transmitter.");
end
% BRANCH: single entry can have its own clutter setting. Its tower stands for any place on the grid, and the
% aggregate's towers are real ones with known surroundings
if ~handset && isfield(r, "single_tf_clutter") && ~isnan(r.single_tf_clutter)
    in.Run.tf_clutter = r.single_tf_clutter;
end
in.Run.single_tf_clutter = NaN;                    % used. Without this, the row below would carry the aggregate's mark
in.Locations.mc_percentile(:) = r.mc_percentile;   % the aggregate's: not used here
[cell_sim_data, run, fdr, cases] = aggregate_cell_sim_data_rev3(app, in);
rel = reshape(rel, 1, []);

% Leave out what single entry never reads, and put the shared columns at their defaults
header = string(cell_sim_data(1, :));
mitigation = cell_sim_data(2:end, header == "array_mitigation");
if handset
    mitigation(:) = {0};
end
cell_sim_data(:, ismember(header, ["array_mitigation", "pointing_method", "base_seed", "draw_rev", "mc_draw_sets", "tower_file_sha256"])) = [];
header = string(cell_sim_data(1, :));
cols = cell_sim_data_columns_rev1(app);
for name = ["margin", "move_list_margin", "mc_size", "mc_percentile", "tf_full_binary_search", "min_binaray_spacing", "tf_opt", "tf_full_turnoff", ...
        "second_in_ratio", "second_mc_percentile", "dpa_second_threshold", "second_required_pathloss", "tf_ue_grid", "ue_grid_km", "ue_height_m"]
    cell_sim_data(2:end, header == name) = cols.default(cols.name == name);
end

% Single entry's own values
set = struct(tx_source={{'grid'}}, tx_height_m={num2cell(height_m)}, grid_spacing=spacing_km, max_itm_dist_km=radius_km, sim_radius_km=radius_km, ...
    reliability=rel, move_list_reliability=rel, agg_check_reliability=rel, mitigation_dB={mitigation});
for name = string(fieldnames(set)).'
    v = set.(name);
    if ~iscell(v)
        v = {v};
    end
    cell_sim_data(2:end, header == name) = v;
end
cell_sim_data(1, end + 1:end + 2) = {'sizing_mode', 'steps_per_distance'};
cell_sim_data(2:end, end - 1) = {2};
cell_sim_data(2:end, end) = {30};
if handset                                         % points from one step out, not from 1 km
    cell_sim_data(1, end + 1:end + 2) = {'min_spacing_km', 'min_dist_km'};
    cell_sim_data(2:end, end - 1:end) = {spacing_km};
end
data_header = cell_sim_data(1, :).';
for k = 2:size(cell_sim_data, 1)
    % EQ: single entry's own limit and required path loss, in part0_dpa_threshold_rev1. The aggregate's isn't used
    [limit, loss] = part0_dpa_threshold_rev1(app, cell_sim_data(k, :), data_header, run.bs_eirp_reductions);
    cell_sim_data(k, header == "dpa_threshold") = {limit};
    cell_sim_data(k, header == "required_pathloss") = {loss};
    cell_sim_data(k, header == "input_hash") = {''};
    cell_sim_data{k, header == "input_hash"} = stable_hash_rev1(cell_sim_data(k, :));
end
fdr.limit_dbm = cell2mat(cell_sim_data(2:end, header == "dpa_threshold"));

run.reliability = rel;
run.tx_height_m = height_m(1);                     % the rows hold each site's own
run.grid_spacing = spacing_km;
run.max_itm_dist_km = radius_km;
run.sim_radius_km = radius_km;
run.mitigation_dB = unique([mitigation{:}]);
end
