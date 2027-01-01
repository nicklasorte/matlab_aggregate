function T = add_single_entry_rev1(app, T, cell_sim_data, single_folders, reliability)
%ADD_SINGLE_ENTRY_REV1 Join the single-entry zones of finished Rev folders to the aggregate's zone table.
%   T = ADD_SINGLE_ENTRY_REV1(app, T, cell_sim_data, single_folders,
%       reliability) returns T (aggregate_zone_table_rev1) with each zone
%   replaced by the union (merge_zones_rev1). cell_sim_data has the
%   aggregate's cell arrays, one for each of its Rev folders.
%   single_folders are the single-entry Rev folders, which have each
%   receiver once, and reliability is their ITM time percentage.
%
%   The two rows of a receiver have to agree on the inputs that both zones
%   depend on: antennas, path loss frequency and polarization, clutter, I/N,
%   noise, receive gain and bandwidth, FDR, polarization loss, antenna size
%   and pattern, satellites and pointing, and EIRP. A difference stops the
%   call and names the column, and so does a column that only one of them
%   has. Clutter can differ only when the aggregate's row has single_tf_clutter,
%   and then single entry has to have that value. The limits aren't compared, because the two pipelines state them in
%   different units. Not compared either: the ITM engine (tf_itm_dll), which
%   is a setting of the Rev folder and not of the row.
%   Single entry has no second criterion, so a receiver that has one stops.
%   The EIRP is also what keeps towers and handsets apart: single entry's row
%   has no other mark for a handset.
%
%   Errors: agg:Merge.
%   Library: zone_table_single_rev1, merge_zones_rev1.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app
    T table {must_have_columns_rev1(T, "data_label1")}
    cell_sim_data (1, :) cell {mustBeNonempty}
    single_folders (1, :) string {mustBeFolder}
    reliability (1, 1) double {mustBePositive, mustBeLessThan(reliability, 100)}
end
S = cell(1, numel(single_folders));
one = S;
for k = 1:numel(single_folders)
    one{k} = load(fullfile(single_folders(k), "cell_sim_data.mat")).cell_sim_data;
    S{k} = zone_table_single_rev1(app, single_folders(k), one{k}, reliability);
end
S = vertcat(S{:});
held = cellfun(@(c) string(c(2:end, 1)), one, UniformOutput=false);
held = vertcat(held{:});
if numel(unique(held)) < numel(held)
    error("agg:Merge", "A receiver is in more than one single-entry Rev folder.");
end
T.radius_km = NaN(height(T), 1);
for a = cell_sim_data
    c = a{1};
    for k = 2:size(c, 1)
        label = string(c{k, 1});
        folder = find(cellfun(@(s) any(string(s(2:end, 1)) == label), one), 1);
        if isempty(folder)
            error("agg:Merge", "Single entry doesn't have %s.", label);
        end
        s = one{folder};
        same(label, c([1, k], :), s([true; string(s(2:end, 1)) == label], :));
        T.radius_km(T.data_label1 == label) = double(c{k, string(c(1, :)) == "sim_radius_km"});
    end
end
T = merge_zones_rev1(app, T, S);
end

% ------------------------------------------------------------------------
function same(label, a, s)
% Both have a header and one row
ha = string(a(1, :));
hs = string(s(1, :));
names = ["base_protection_pts", "FreqMHz", "Tpol", "tf_clutter", "in_ratio", "Noise_TempK", "rx_ant_gain_mb", "rx_bw_mhz", "fdr_dB", ...
    "X_POL_dB", "ant_diamter_m", "array_ant_pattern", "Sat_ID", "gs_azimuth", "gs_elevation", "bs_eirp_reductions"];
if any(ha == "single_tf_clutter")                  % the workbook gave single entry its own clutter setting
    a(2, ha == "tf_clutter") = a(2, ha == "single_tf_clutter");
end
for name = names(ismember(names, ha) | ismember(names, hs))
    if ~all([any(ha == name), any(hs == name)])
        error("agg:Merge", "%s: only one of the aggregate and single entry has %s.", label, name);
    end
    if ~isequaln(plain(a{2, ha == name}), plain(s{2, hs == name}))
        error("agg:Merge", "%s: %s isn't the same in the aggregate and single entry.", label, name);
    end
end
second = ha == "second_in_ratio";
if any(second) && any(~isnan(double(a{2, second})))
    error("agg:Merge", "%s has a second criterion (second_in_ratio), which single entry doesn't use.", label);
end
end

function v = plain(v)
% Text as string and numbers as double, so that only the value counts
if ischar(v) || iscellstr(v)
    v = string(v);
elseif isnumeric(v) || islogical(v)
    v = double(v);
end
end
