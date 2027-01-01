function [S, R, info] = mc_site_tables_rev1(app, rev_folder, cell_sim_data, label)
%MC_SITE_TABLES_REV1 Load and check everything Part 2 needs for one site.
%   [S, R, info] = MC_SITE_TABLES_REV1(app, rev_folder, cell_sim_data, label)
%   S, for the core: towers sorted by ID, so the order of the tower file
%   doesn't matter. N towers, A antennas, K reliabilities
%     site_label, id (N-by-1), reliability (K-by-1)
%     fixed_dbm    N-by-A: EIRP, tower gain, and receive gain, from Part 0's
%                  list and _tx_geometry
%     dist_km      N-by-A
%     loss_db, clutter_db   K-by-N-by-A, from Part 1. A rural tower has 0 dB
%                  clutter when tf_clutter is 3
%   R, the run values
%     mc_size, base_seed, draw_rev, margin, move_list_margin,
%     tf_full_turnoff, sim_radius_km, step_km (min_binaray_spacing), and
%     percentile, limit_dbm, and in_ratio_db: one value, or two with a
%     second criterion. limit_dbm is at the antenna terminal, receive gain
%     not included in the limit. A blank draw_rev is the folder's number
%   info: sim_array_list_bs in the same tower order, row (each tower's row in
%   the saved list), part1_digest, and mc_draw_sets, how many sets of draws
%   the run uses.
%
%   Stops with agg:Part2Inputs when
%     - Part 0's or Part 1's completion marker isn't there. Each part deletes
%       its marker before it computes the site and writes it last, so the
%       site's files might be from two runs
%     - a file is missing or won't load, or a size is wrong
%     - the site's row isn't the one Part 0 used, or a run file (mc_size.mat
%       and so on) differs from the row
%     - Part 1's files are from different runs (part1_digest)
%     - Part 1 used another frequency, reliability, confidence,
%       polarization, or clutter setting than the row, or didn't save them
%     - a path loss is more than 6 dB below free space on the ground
%       distance. Part 1 allows 6 dB
%     - Part 1's cache, which holds each path's tower coordinates, doesn't
%       give these towers these losses: Part 0 ran again and Part 1 didn't.
%       Without a cache it warns (agg:Part2NoCache), because it can't tell
%     - the row asks for more than one pointing, or cell_aas_dist_data
%       holds an EIRP distribution. Part 2 doesn't draw EIRP
%   Run Part 1 before every Part 2 run. It skips a finished site.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app %#ok<INUSA> app keeps the shared call signature
    rev_folder (1, 1) string {mustBeFolder}
    cell_sim_data cell {must_be_cell_sim_data_rev1(cell_sim_data)}
    label (1, 1) string {mustBeNonzeroLengthText}
end
rev_folder = strip(rev_folder, "right", filesep);
[~, leaf] = fileparts(rev_folder);
sim_number = extractAfter(string(leaf), "Rev");
cell_sim_data = drop_mitigation_column_rev1(app, cell_sim_data);
header = string(cell_sim_data(1, :));
k = find(string(cell_sim_data(2:end, 1)) == label) + 1;
need(isscalar(k), "it has " + numel(k) + " rows in cell_sim_data");
row = cell_sim_data(k, :);
get = @(name) row{find(header == name, 1)};
in_site = @(name) fullfile(rev_folder, label, name + ".mat");
need(isfile(in_site(label + "_file_" + sim_number + "_grid_points_status")), "it has no Part 0 completion marker: run Part 0 again, then Part 1");
need(isfile(in_site(label + "_ITM_" + sim_number + "_dll_status")), "it has no Part 1 completion marker: run Part 1 again");
need(isequaln(one(in_site(label + "_sim_inputs"), "part0_row"), row), "its row isn't the one Part 0 used: run Part 0 again");

% ---- Run values, from the row. The run files hold them too
for name = ["mc_size", "margin", "move_list_margin", "tf_full_turnoff", "sim_radius_km", "min_binaray_spacing", "mc_percentile"]
    R.(name) = double(get(name));
    need(isequal(one(fullfile(rev_folder, name + ".mat"), name), R.(name)), name + ".mat differs from the site's row");
end
R.step_km = R.min_binaray_spacing;
R.percentile = R.mc_percentile;
R = rmfield(R, ["min_binaray_spacing", "mc_percentile"]);
R.base_seed = double(get("base_seed"));
R.draw_rev = [cell_sim_data{k, header == "draw_rev"}, str2double(sim_number)];   % no column in older folders; a blank is NaN or []
R.draw_rev = double(R.draw_rev(find(~isnan(R.draw_rev), 1)));
R.limit_dbm = double(get("dpa_threshold"));
R.in_ratio_db = double(get("in_ratio"));
if ~isnan(get("dpa_second_threshold"))
    R.percentile(2) = double(get("second_mc_percentile"));
    R.limit_dbm(2) = double(get("dpa_second_threshold"));
    R.in_ratio_db(2) = double(get("second_in_ratio"));
end
need(any(header == "mc_draw_sets"), "its row has no mc_draw_sets: build the Rev folder again (tf_recalculate)");
draw_sets = double(get("mc_draw_sets"));
need(isscalar(draw_sets) && draw_sets >= 1 && draw_sets == round(draw_sets), "mc_draw_sets must be a whole number, 1 or more");
values = struct2cell(R);
need(all(isfinite([values{:}])), "a run value, limit, or percentile isn't a number");
need(get("ant_hor_beamwidth") >= 360, "ant_hor_beamwidth is under 360: Part 2 evaluates one pointing");
aas = one(fullfile(rev_folder, "cell_aas_dist_data.mat"), "cell_aas_dist_data");
need(~any(aas{2}, "all"), "cell_aas_dist_data holds an EIRP distribution, and Part 2 doesn't draw EIRP");
reliability = double(get("reliability"));
need(iscolumn(reliability) && all(diff(reliability) > 0), "reliability must be a rising column");
for name = ["reliability", "move_list_reliability", "agg_check_reliability"]
    need(isequal(one(fullfile(rev_folder, name + ".mat"), name), double(get(name))), name + ".mat differs from the site's row");
end
% The draws fall between the lowest and highest percentage of each list, as in General_Movelist:
% row 1 for the turnoff list, and row 2 for the aggregate check
S.draw_percent = zeros(2);
for k_list = 1:2
    lists = ["move_list_reliability", "agg_check_reliability"];
    x = double(get(lists(k_list)));
    need(~isempty(x) && all(ismember(x(:), reliability)), lists(k_list) + " has a value that isn't on reliability, or is empty");
    S.draw_percent(k_list, :) = [min(x), max(x)];
end
R.move_list_reliability = S.draw_percent(1, :);    % in R, so that the key of Part 2's results holds them
R.agg_check_reliability = S.draw_percent(2, :);

% ---- Towers and fixed gains
bs = one(in_site(label + "_sim_array_list_bs"), "sim_array_list_bs");
g = one(in_site(label + "_tx_geometry"), "tx_geometry");
[n, p] = size(g.dist_km);
need(isequal(size(bs), [n 9]) && n > 0, "_sim_array_list_bs and _tx_geometry have different numbers of towers");
need(p == size(get("base_protection_pts"), 1), "_tx_geometry and base_protection_pts have different numbers of antennas");
% Columns of sim_array_list_bs read here: 1 latitude and 2 longitude (deg), 3 height (m), 4 EIRP (dBm for
% handsets, dBm/MHz for base stations), and 5 tower ID
[~, order] = sort(bs(:, 5));
bs = bs(order, :);
need(all(diff(bs(:, 5)) > 0), "a tower ID repeats");
S.site_label = label;
S.id = bs(:, 5);
S.reliability = reliability;
S.dist_km = g.dist_km(order, :);
% EQ: fixed_dbm = EIRP + tower gain toward the site (dB) + receive gain toward the tower (dBi)
S.fixed_dbm = bs(:, 4) + g.tx_gain_db(order, :) + g.rx_gain_dbi(order, :);

% ---- Path loss and clutter
part1 = one(in_site(label + "_ITM_" + sim_number + "_part1_inputs"), "part1_inputs");
digest = string(part1.digest);
need(isfield(part1, "settings"), "Part 1's result doesn't say which frequency and settings it used. Run Part 1 again: it saves them");
for name = ["FreqMHz", "reliability", "confidence", "Tpol", "tf_clutter"]
    need(isfield(part1.settings, name) && isequal(reshape(double(part1.settings.(name)), 1, []), reshape(double(get(name)), 1, [])), ...
        "Part 1's path loss was made with another " + name + ". Run Part 1 again");
end
[S.loss_db, S.clutter_db] = deal(zeros(numel(reliability), n, p));
for a = 1:p
    tail = "_" + a + "_" + sim_number + "_" + label;
    S.loss_db(:, :, a) = table_of("ITM_pathloss" + tail, "pathloss");
    S.clutter_db(:, :, a) = table_of("P2108_clutter_loss" + tail, "clutter_loss");
end
% EQ: free-space loss (dB) between isotropic antennas, from the distance in km and the frequency in MHz
free_space = 20*log10(max(S.dist_km, 1e-3)) + 20*log10(double(get("FreqMHz"))) + 32.45;
low = reshape(min(S.loss_db, [], 1), n, p) - free_space < -6.01;
need(~any(low, "all"), nnz(low) + " path loss(es) are more than 6 dB below free space: the rows might belong to other towers. Run Part 1 again");
need(all(isfinite(S.fixed_dbm), "all") && all(isfinite(S.dist_km), "all"), "a gain or distance isn't a number");
pts = double(get("base_protection_pts"));
for a = 1:p
    found = in_cache(fullfile(rev_folder, label), a, pts(a, :), bs(:, 1:3), S.loss_db(:, :, a).');
    need(found ~= "no", "the path loss at antenna " + a + " was computed for other towers: run Part 1 again");
    if found == "none"
        warning("agg:Part2NoCache", "%s: no path loss cache for antenna %d, so Part 2 can't check that the path loss belongs to these towers.", label, a);
    end
end
info = struct(sim_array_list_bs=bs, row=order, part1_digest=digest, mc_draw_sets=draw_sets);

    function x = table_of(name, variable)
        % One of Part 1's tables (dB), in S's tower order, reliabilities by towers
        s = whole(in_site(name));
        need(isfield(s, variable) && isfield(s, "part1_digest"), name + ".mat has no " + variable + " or part1_digest");
        need(string(s.part1_digest) == digest, name + ".mat has another part1_digest: run Part 1 again");
        need(isequal(size(s.(variable)), [n, numel(reliability)]) && all(isfinite(s.(variable)), "all"), name + ".mat has the wrong size, or a value that isn't a number");
        x = double(s.(variable)(order, :)).';
    end

    function s = whole(file)
        % Every variable of a file. A file that won't load stops the site
        try
            s = load(file);
        catch
            need(false, file + " is missing or won't load");
        end
    end

    function v = one(file, variable)
        % One variable of a file
        s = whole(file);
        need(isfield(s, variable), file + " has no " + variable);
        v = s.(variable);
    end

    function need(ok, message)
        % Stop with the site's name when ok is false
        if ~ok
            error("agg:Part2Inputs", "%s: %s.", label, message);
        end
    end
end

% ------------------------------------------------------------------------
function found = in_cache(folder, a, rx, tower, loss_db)
% "yes" when one of Part 1's cache folders for antenna a has every tower,
% by latitude, longitude, and height, with these losses; "no" when none
% does; "none" when there is no cache for this antenna
found = "none";
for d = dir(fullfile(folder, "pathloss_*_rx_" + a)).'
    file = dir(fullfile(d.folder, d.name, "chunk_*.mat"));
    key = cell(numel(file), 1);
    loss = key;
    for k = 1:numel(file)
        try
            s = load(fullfile(file(k).folder, file(k).name), "key", "loss_db", "rx");
        catch
            continue                           % Part 1 replaces a damaged file
        end
        if isequal(s.rx, rx)
            key{k} = s.key;
            loss{k} = s.loss_db;
        end
    end
    key = vertcat(key{:});
    loss = vertcat(loss{:});
    if isempty(key) || width(loss) ~= width(loss_db)
        continue
    end
    [there, k] = ismember(tower, key, "rows");
    if all(there) && isequal(loss(k, :), loss_db)
        found = "yes";
        return
    end
    found = "no";
end
end
