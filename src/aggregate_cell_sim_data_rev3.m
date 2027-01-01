function [cell_sim_data, run, fdr, cases] = aggregate_cell_sim_data_rev3(app, in)
%AGGREGATE_CELL_SIM_DATA_REV3 cell_sim_data, run values, and the cases of each site.
%   [cell_sim_data, run, fdr, cases] = AGGREGATE_CELL_SIM_DATA_REV3(app, in)
%   takes the struct from read_aggregate_workbook_rev1 and returns
%     cell_sim_data  header row plus one row per case
%     run            run values for write_rev_folder_rev1 and
%                    write_aggregate_run_files_rev1
%     fdr            table: each case's FDR, noise bandwidth, and limit
%     cases          table: site_label, data_label1, sat_id (the site's
%                    satellites, separated by spaces), n_points
%
%   One case per site with run = yes, labeled <data_label1>. A site must
%   protect every dish it has (2026-12-28). With rx_gain_model s580,
%   Part 0 aims a dish at each satellite and keeps the higher gain at each
%   azimuth (2026-12-28), so one case covers them all.
%   Antennas. A site with rows on Points takes them in place of its
%   Locations coordinates and height. A Points row that names a sat_id
%   points at that satellite; one with a blank sat_id points at all of
%   its site's satellites.
%   Format. The first 75 columns are single entry's, in its order
%   (cell_sim_data_columns_rev1), and build_cell_sim_data_rev1 lays them
%   out. The run fills these for the aggregate:
%     gs_azimuth, gs_elevation   dish pointing, degrees, P antennas by S
%                          satellites, NaN where antenna p doesn't point at
%                          satellite s. One number for one dish, as in
%                          single entry; 0 for flat
%     Sat_ID               the satellites, separated by spaces
%     Antenna_Pattern_Str  'itu_antenna_aperec015v01' for s580, 'flat_gain' for
%                          flat (2026-12-30)
%     TF_Custom_Ant_Pattern   1: both are custom patterns
%     rx_ant_gain_mb       peak gain for s580, the flat gain for flat
%     freq_mhz             the receiver's tuned frequency
%     rx_if_bw_mhz         bandwidth of the EIRP and the limit: 1 for base
%                          stations (dBm/MHz), the carrier's for handsets
%     rx_bw_mhz            the receiver's noise bandwidth
%     fdr_dB               loss beyond the ratio of carrier to receiver
%                          bandwidth, so single entry's threshold formula
%                          holds with G = 0 (the pattern keeps its absolute
%                          gain, as for the Appendix 8 pattern)
%     tf_ue_grid, ue_grid_km, ue_height_m   the handset inputs
%     tf_full_turnoff, sim_radius_km, mc_size, tf_clutter   for ue_grid, the
%                          workbook's ue_tf_full_turnoff, ue_sim_radius_km,
%                          and ue_mc_size, and 1: every handset has clutter
%                          (2026-12-29). run holds the same values, so
%                          the run files agree with the rows. A tower run
%                          uses none of the ue_ values
%   Added after them: FreqMHz (path loss; Part 1 reads it by that name),
%   tx_source, sat_lon_deg (1-by-S), pointing_method, ant_efficiency,
%   base_seed, draw_rev, mc_draw_sets, and tower_file_sha256.
%   The last column, array_mitigation, is the site's own list of reductions
%   for Part 3 (1-by-N, dB). It isn't in input_hash. The shared column
%   mitigation_dB is 0 in every row.
%
%   Changes from rev2: one case per site, where rev2 had one per
%   satellite. The dish pointing is found here, so check_only finds a
%   satellite that a site can't see. The standard columns above are filled.
%
%   The reliability lists stay K-by-1: Part 2 subtracts them from a column
%   of draws.
%
%   dpa_threshold is the limit on aggregate power at the antenna terminal,
%   WITHOUT the receive gain, because Part 2 adds the gain by azimuth. It is
%   per MHz for base stations (EIRP in dBm/MHz) and per carrier for handsets
%   (EIRP in dBm).
%
%   Errors: agg:CellSimData, agg:Pointing (a satellite below the horizon;
%   the message lists each site).
%
%   Library: aggregate_fdr_threshold_rev2, rx_satellite_pointing_rev2,
%   rx_horizon_gain_rev3 (peak gain), file_sha256_rev1, and
%   build_cell_sim_data_rev1 and stable_hash_rev1 (matlab_single_entry).
%   Built-ins: ismember, split, mat2cell.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app
    in (1, 1) struct {must_have_fields_rev1(in, ["Run", "Locations", "Points", "Satellites", "Selectivity"])}
end
r = in.Run;
if r.tx_source == "ue_grid"                       % the handsets' own values, in the row and in run
    r.tf_full_turnoff = r.ue_tf_full_turnoff;
    r.sim_radius_km = r.ue_sim_radius_km;
    r.mc_size = r.ue_mc_size;
    % ASSUMPTION: every handset has clutter
    r.tf_clutter = 1;
end
L = in.Locations(in.Locations.run == 1, :);
if height(L) == 0
    error("agg:CellSimData", "No site has run = yes.");
end
other = L.mc_percentile ~= r.mc_percentile;
if any(other)
    error("agg:CellSimData", "mc_percentile differs from the Run value (%g) at %s. Part 2 uses one value for the Rev folder: clear the site's cell, or put the site in its own workbook.", ...
        r.mc_percentile, strjoin(L.data_label1(other), ", "));
end
P = in.Points;
if ~ismember("sat_id", string(P.Properties.VariableNames))
    P.sat_id = strings(height(P), 1);              % a struct built without the column
end
L.site_label = L.data_label1;
n = height(L);
sats = repmat({""}, n, 1);                    % each site's satellites, 1-by-S
sat_lon = repmat({NaN}, n, 1);
if r.rx_gain_model == "s580"
    sats = arrayfun(@(s) split(s).', L.satellites, UniformOutput=false);
    lost = setdiff([sats{:}], in.Satellites.sat_id);
    if ~isempty(lost)
        error("agg:CellSimData", "Not on the Satellites sheet: %s.", strjoin(lost, ", "));
    end
    [~, k] = ismember([sats{:}], in.Satellites.sat_id);
    sat_lon = mat2cell(in.Satellites.sat_lon_deg(k).', 1, cellfun(@numel, sats)).';
end
L.sat_id = cellfun(@(s) strjoin(s, " "), sats);
per_mhz = r.tx_source == "base_stations";
eirp = r.ue_eirp_dbm;
if per_mhz
    eirp = r.bs_eirp_dbm_mhz;
end
tower_sha = "";
if isfield(in, "base_station_file") && in.base_station_file ~= ""
    tower_sha = file_sha256_rev1(in.base_station_file);
end

fdr = table(L.data_label1, NaN(n, 1), NaN(n, 1), NaN(n, 1), VariableNames=["data_label1", "fdr_db", "noise_bw_hz", "limit_dbm"]);
[~, ~, curve] = unique(L.selectivity_curve);
[~, first, same] = unique([curve, L.rx_tuned_mhz, L.Noise_TempK, L.in_ratio], "rows", "stable");
value = NaN(numel(first), 3);
for j = 1:numel(first)                        % one FDR call per distinct receiver, not per case
    k = first(j);
    q = in.Selectivity(in.Selectivity.curve_id == L.selectivity_curve(k), :);
    f = aggregate_fdr_threshold_rev2(app, q.offset_khz.', q.attenuation_db.', r.carrier_bw_mhz, ...
        r.carrier_center_mhz - L.rx_tuned_mhz(k), L.Noise_TempK(k), L.in_ratio(k));
    limit = f.threshold_dbm;
    if per_mhz
        limit = f.threshold_dbm_mhz;
    end
    % EQ: limit = noise + I/N + FDR + polarization loss (dBm/MHz for base stations, dBm for handsets)
    value(j, :) = [f.fdr_db, f.noise_bw_hz, limit + r.X_POL_dB];
end
fdr{:, 2:4} = value(same, :);

% The antennas of each site, and the satellites each one points at
first = [L.latitude, L.longitude, L.rx_height_m];
points = num2cell(first, 2);
aim = cellfun(@(s) true(1, numel(s)), sats, UniformOutput=false);
for k = find(ismember(L.site_label, P.data_label1)).'          % only the sites with rows on Points
    p = P(P.data_label1 == L.site_label(k), :);
    points{k} = [p.latitude, p.longitude, p.rx_height_m];
    first(k, :) = points{k}(1, :);
    aim{k} = (p.sat_id == "" | p.sat_id == sats{k});
end
if r.rx_gain_model == "s580"
    idle = cellfun(@(a) ~all(any(a, 1)) || ~all(any(a, 2)), aim);
    if any(idle)
        error("agg:CellSimData", "%s: a satellite with no dish on Points, or a dish on a satellite the site doesn't list.", strjoin(L.site_label(idle), ", "));
    end
end

% Dish pointing, one call per satellite, and the peak gain
s580 = r.rx_gain_model == "s580";
[gs_az, gs_el] = deal(repmat({0}, n, 1));
gain = L.rx_ant_gain_dbi;
if s580
    [gs_az, gs_el] = aim_dishes(app, L.site_label, points, sats, sat_lon, aim, r.pointing_method);
    try
        [~, ~, gmax] = rx_horizon_gain_rev3(app, 0, 0, 0, L.ant_diameter_m, r.FreqMHz, r.ant_efficiency);
    catch e
        name_small_dishes(app, L, r, e);
    end
    gain = gmax.';
end

% The grid inputs belong to single entry. The shared code wants a number for
% each, and nothing reads them when tx_source isn't grid.
unused = 1;
% reliability is a column: Part 2 subtracts it from a column of draws.
run = struct(FreqMHz=r.FreqMHz, reliability=r.reliability(:), move_list_reliability=r.move_list_reliability(:), ...
    agg_check_reliability=r.agg_check_reliability(:), confidence=r.confidence, Tpol=r.Tpol, ...
    tx_height_m=unused, bs_eirp_reductions=eirp, mitigation_dB=r.mitigation_dB, grid_spacing=unused, ...
    sim_scale_factor=unused, tf_clutter=r.tf_clutter, max_itm_dist_km=unused, tf_itm_dll=0);
for name = ["margin", "move_list_margin", "mc_size", "sim_radius_km", "tf_full_binary_search", ...
        "min_binaray_spacing", "tf_opt", "tf_full_turnoff", "mc_percentile"]
    run.(name) = r.(name);
end

% The row's own coordinates and height are the first antenna's
t = table(L.data_label1, first(:, 1), first(:, 2), first(:, 3), VariableNames=["data_label1", "latitude", "longitude", "rx_height"]);
t.location_name = L.location_name;
t.notes = L.notes;
t.workbook_row = L.workbook_row;
t.ant_hor_beamwidth(:) = 360;                 % one pointing: Part 2 evaluates a single azimuth
t.max_azimuth(:) = 360;
t.rx_ant_gain_mb = gain;
t.ant_diamter_m = L.ant_diameter_m;
t.Noise_TempK = L.Noise_TempK;
t.in_ratio = L.in_ratio;
t.mc_percentile = L.mc_percentile;
t.X_POL_dB(:) = r.X_POL_dB;
% EQ: fdr_dB (dB) = total FDR - 10*log10(carrier bandwidth / noise bandwidth of the receiver)
t.fdr_dB = fdr.fdr_db - 10*log10(r.carrier_bw_mhz*1e6./fdr.noise_bw_hz);
t.dpa_threshold = fdr.limit_dbm;
t.second_in_ratio(:) = r.second_in_ratio;
t.second_mc_percentile(:) = r.second_mc_percentile;
% EQ: second limit = limit - first I/N + second I/N (dB)
t.dpa_second_threshold = fdr.limit_dbm - L.in_ratio + r.second_in_ratio;    % NaN without a second criterion
t.Sat_ID = L.sat_id;
t.TF_Custom_Ant_Pattern(:) = 1;
t.Antenna_Pattern_Str(:) = "flat_gain";
if s580
    t.Antenna_Pattern_Str(:) = "itu_antenna_aperec015v01";
end
t.freq_mhz = L.rx_tuned_mhz;
t.rx_bw_mhz = fdr.noise_bw_hz/1e6;
t.rx_if_bw_mhz(:) = 1;
if ~per_mhz
    t.rx_if_bw_mhz(:) = r.carrier_bw_mhz;
    t.tf_ue_grid(:) = double(r.tx_source == "ue_grid");
    t.ue_grid_km(:) = r.ue_grid_km;
    t.ue_height_m(:) = r.ue_height_m;
end
% Not in the standard columns
t.FreqMHz(:) = r.FreqMHz;                     % Part 1 reads the row's FreqMHz (location_sim_inputs_rev2)
t.tx_source(:) = r.tx_source;
t.sat_lon_deg(:) = 0;                         % filled below, one value per satellite
t.pointing_method(:) = r.pointing_method;
t.ant_efficiency(:) = r.ant_efficiency;
t.base_seed(:) = r.base_seed;
t.draw_rev(:) = r.draw_rev;                   % NaN: Part 2 uses the Rev folder's own number
t.mc_draw_sets(:) = r.mc_draw_sets;
t.tower_file_sha256(:) = tower_sha;
cell_sim_data = build_cell_sim_data_rev1(app, t, run);

header = string(cell_sim_data(1, :));
% reliability is the list for path loss. Part 2 draws between the ends of the other two: one for the
% turnoff list, one for the check (as in General_Movelist). The shared builder fills all three from the
% row's reliability
for name = ["reliability", "move_list_reliability", "agg_check_reliability"]
    cell_sim_data(2:end, header == name) = {r.(name)(:)};
end
cell_sim_data(2:end, header == "base_protection_pts") = points;
cell_sim_data(2:end, header == "sat_lon_deg") = sat_lon;
cell_sim_data(2:end, header == "gs_azimuth") = gs_az;
cell_sim_data(2:end, header == "gs_elevation") = gs_el;
cell_sim_data(2:end, header == "input_hash") = {''};
% Part 3 reads array_mitigation, added below. mitigation_dB, the shared
% column, stays 0: a changed list doesn't make Parts 0 to 2 compute a site
% again
cell_sim_data(2:end, header == "mitigation_dB") = {0};
for k = 1:n                                   % the hash takes one row at a time
    cell_sim_data{k + 1, header == "base_polygon"} = points{k}(:, 1:2);
    cell_sim_data{k + 1, header == "input_hash"} = stable_hash_rev1(cell_sim_data(k + 1, :));
end
cell_sim_data(1, end + 1) = {'array_mitigation'};      % after the hash. drop_mitigation_column_rev1 takes it out for Parts 0 to 2
cell_sim_data(2:end, end) = L.array_mitigation;
% A mark for the merge: single entry has another clutter setting on purpose. No column when it's the same,
% so the rows of earlier studies don't change
if r.tx_source ~= "ue_grid" && isfield(r, "single_tf_clutter") && ~isnan(r.single_tf_clutter) && r.single_tf_clutter ~= r.tf_clutter
    cell_sim_data(1, end + 1) = {'single_tf_clutter'};
    cell_sim_data(2:end, end) = {r.single_tf_clutter};
end
cases = table(L.site_label, L.data_label1, L.sat_id, cellfun(@(p) size(p, 1), points), ...
    VariableNames=["site_label", "data_label1", "sat_id", "n_points"]);
end

% ------------------------------------------------------------------------
function name_small_dishes(app, L, r, e)
% The pattern stops at the first dish that is too small for it, and gives its
% position in the list. This names every such site (RT-58)
small = strings(0, 1);
if startsWith(e.identifier, "s580:")
    for k = 1:height(L)
        try
            rx_horizon_gain_rev3(app, 0, 0, 0, L.ant_diameter_m(k), r.FreqMHz, r.ant_efficiency);
        catch
            small(end + 1, 1) = L.data_label1(k) + " (ant_diameter_m " + L.ant_diameter_m(k) + ")"; %#ok<AGROW> error path
        end
    end
end
if isempty(small)
    rethrow(e);
end
error("agg:CellSimData", "The dish is too small for the s580 pattern at %g MHz: %s. %s", r.FreqMHz, strjoin(small, ", "), e.message);
end

function [gs_az, gs_el] = aim_dishes(app, label, points, sats, sat_lon, aim, method)
% Azimuth and elevation of every dish: one P-by-S array per site
[gs_az, gs_el] = deal(cellfun(@(a) NaN(size(a)), aim, UniformOutput=false));
low = strings(0, 1);
for s = unique([sats{:}])
    where = cellfun(@(x) find(x == s), sats, UniformOutput=false);     % the satellite's column at each site
    site = find(~cellfun(@isempty, where)).';
    use = arrayfun(@(k) aim{k}(:, where{k}), site, UniformOutput=false);
    p = arrayfun(@(k, u) points{k}(u{1}, :), site, use, UniformOutput=false);
    lon = sat_lon{site(1)}(where{site(1)});
    x = vertcat(p{:});
    try
        [az, el] = rx_satellite_pointing_rev2(app, x(:, 1), x(:, 2), x(:, 3), lon, method);
    catch e
        if string(e.identifier) ~= "agg:Pointing"
            rethrow(e);
        end
        for j = 1:numel(site)                 % find the sites that can't see it
            try
                rx_satellite_pointing_rev2(app, p{j}(:, 1), p{j}(:, 2), p{j}(:, 3), lon, method);
            catch e
                low(end + 1, 1) = label(site(j)) + ", " + s + ": " + e.message; %#ok<AGROW> error path
            end
        end
        continue
    end
    count = cellfun(@(q) size(q, 1), p);
    az = mat2cell(az, count);
    el = mat2cell(el, count);
    for j = 1:numel(site)
        k = site(j);
        gs_az{k}(use{j}, where{k}) = az{j};
        gs_el{k}(use{j}, where{k}) = el{j};
    end
end
if ~isempty(low)
    error("agg:Pointing", "A site can't use a satellite on its list:\n%s", strjoin(low, newline));
end
end
