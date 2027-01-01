function report = check_rev_folder_ready_rev1(app, rev_folder, opts)
%CHECK_REV_FOLDER_READY_REV1 List everything missing or wrong in a Rev folder before Part 1 or Part 2.
%   report = CHECK_REV_FOLDER_READY_REV1(app, rev_folder) loads every file
%   that Part 1 and the old Part 2 need and checks its shape. The old
%   wrapper's load_data_* functions wait forever for a missing file, so a
%   gap has to stop the run here, with a message. Every problem is found
%   first, and one error lists them all.
%
%   Name-value options
%     stage      "part1" (default): the run files and Part 0's files
%                "part2": also Part 1's path loss, clutter, and marker
%     tf_error   true (default) stops with agg:NotReady when anything is
%                wrong. false returns the report only
%
%   report is a table, one row per check that failed: where (the file or
%   folder, relative to rev_folder) and problem. It is empty when the
%   folder is ready.
%
%   Run files (one variable per file, named after it)
%     cell_sim_data             header row starting with data_label1, and
%                               one or more sites, each listed once
%     reliability, move_list_reliability, agg_check_reliability
%                               K-by-1 columns, each value inside (0, 100)
%     FreqMHz, confidence, Tpol, tf_clutter, bs_eirp_reductions, mc_size,
%     mc_percentile, sim_radius_km, margin, move_list_margin, tf_opt,
%     tf_full_binary_search, tf_full_turnoff, min_binaray_spacing,
%     building_loss, deployment_percentage, maine_exception, tf_test
%                               one finite number each. tf_clutter is 0, 1,
%                               or 3; maine_exception and tf_test are 0
%     sim_radius_km             a power of 2: the old Part 2 rounds the
%                               search radius up to one, past the towers
%                               Part 0 saved
%     min_binaray_spacing       a whole number of km, 1 or more: the old
%                               search rounds to whole km, and a smaller
%                               step can repeat forever
%     mitigation_dB             finite numbers
%     norm_aas_zero_elevation_data   two or more columns, finite
%     bs_eirp_dist              K-by-2
%     cell_aas_dist_data        2-by-1 cell: an M-by-1 column of azimuths and
%                               an M-by-K array
%     base_station_latlonheight N-by-7, finite. No rows for handsets
%     aggregate_cases, aggregate_rev_record   written by
%                               init_aggregate_rev_folder_rev1
%   Each site (the files of part0_site_files_rev1)
%     the folder, the completion marker (not older than _sim_inputs.mat),
%     and no _part0_error.mat
%     _sim_inputs               part0_row equals the site's row
%     _base_protection_pts      P-by-3, equal to the row's
%     _base_polygon             two columns
%     _sim_array_list_bs        N-by-9 with N of 1 or more, all finite,
%                               column 8 all 0, column 9 in 1 to 3
%     _custom_antenna_pattern   two columns, finite
%     _dpa_threshold, _ant_beamwidth, _min_ant_loss, _min_azimuth,
%     _max_azimuth              one finite number each
%     _rx_pointing              a struct
%     _tx_geometry              dist_km, az_site_to_tx_deg, rx_gain_dbi,
%                               tx_gain_db, each N-by-P and finite
%   Stage part2, for each site and antenna
%     ITM_pathloss_<pt>_<sim>_<label> (pathloss) and
%     P2108_clutter_loss_<pt>_<sim>_<label> (clutter_loss): N-by-K, finite;
%     and the marker <label>_ITM_<sim>_dll_status.mat
%   Folders: a folder in rev_folder that isn't a site of cell_sim_data. The
%   folder "set aside" doesn't count: it holds sites that left the run
%   (part0_set_aside_rev1). Neither does a folder whose name
%   starts with "part4_": Part 4's results, or one that it is writing. Nor
%   does "union", the joined zones of union_zones_rev1.
%
%   Errors: agg:NotReady.
%
%   Built-ins: load (each file is small, so it is loaded whole), isequaln,
%   dir, setdiff.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app %#ok<INUSA> app keeps the shared call signature
    rev_folder (1, 1) string
    opts.stage (1, 1) string {mustBeMember(opts.stage, ["part1", "part2"])} = "part1"
    opts.tf_error (1, 1) logical = true
end
rev_folder = strip(rev_folder, "right", filesep);
where = strings(0, 1);
problem = strings(0, 1);
[~, leaf] = fileparts(rev_folder);
sim_number = extractAfter(string(leaf), "Rev");
if ~isfolder(rev_folder)
    add(leaf, "the Rev folder doesn't exist");
elseif isempty(regexp(leaf, "^Rev(0|[1-9]\d*)$", "once"))
    add(leaf, "the folder name must be Rev<number>");
else
    check_all();
end
report = table(where, problem);
if opts.tf_error && height(report) > 0
    error("agg:NotReady", "%s isn't ready for %s. %d problem(s):\n%s", rev_folder, replace(opts.stage, "part", "Part "), ...
        height(report), strjoin("  " + report.where + ": " + report.problem, newline));
end

    function add(w, p)
        % Record one problem p at place w
        where(end + 1, 1) = w;
        problem(end + 1, 1) = p;
    end

    function [v, ok] = load_var(file, name)
        % One variable of one file. A problem is recorded when it's missing
        v = [];
        ok = false;
        full = fullfile(rev_folder, file);
        if ~isfile(full)
            add(file, "missing");
            return
        end
        try
            s = load(full);
        catch
            add(file, "won't load");
            return
        end
        if ~isfield(s, name)
            add(file, "has no variable " + name);
            return
        end
        v = s.(name);
        ok = true;
    end

    function [v, ok] = number(file, name)
        % load_var for a variable that must be one finite number
        [v, ok] = load_var(file, name);
        if ok && ~(is_numeric(v) && isscalar(v) && isfinite(v))
            add(file, name + " must be one finite number");
            ok = false;
        end
    end

    function check_all()
        % ---- Run files
        k = NaN;
        listed = [];
        for name = ["reliability", "move_list_reliability", "agg_check_reliability"]
            [v, ok] = load_var(name + ".mat", name);
            if ok && ~(is_numeric(v) && iscolumn(v) && ~isempty(v) && all(v > 0 & v < 100))
                add(name + ".mat", name + " must be a K-by-1 column of values inside (0, 100); it is " + size_text(v));
            elseif ok && name == "reliability"
                k = numel(v);
                listed = v;
            elseif ok && ~isempty(listed) && ~(all(ismember(v, listed)) && all(diff(v) > 0))
                add(name + ".mat", name + " has " + numel(v) + " values and reliability has " + k + ": its values must rise, and each one must be on reliability, because path loss has one column for each value there");
            end
        end
        vals = struct();
        for name = ["FreqMHz", "confidence", "Tpol", "tf_clutter", "bs_eirp_reductions", "mc_size", "mc_percentile", ...
                "sim_radius_km", "margin", "move_list_margin", "tf_opt", "tf_full_binary_search", "tf_full_turnoff", ...
                "min_binaray_spacing", "building_loss", "deployment_percentage", "maine_exception", "tf_test"]
            [v, ok] = number(name + ".mat", name);
            if ok
                vals.(name) = double(v);
            end
        end
        if isfield(vals, "tf_clutter") && ~ismember(vals.tf_clutter, [0 1 3])
            add("tf_clutter.mat", "tf_clutter must be 0, 1, or 3");
        end
        for name = ["maine_exception", "tf_test"]
            if isfield(vals, name) && vals.(name) ~= 0
                add(name + ".mat", name + " must be 0");
            end
        end
        if isfield(vals, "sim_radius_km") && (vals.sim_radius_km < 1 || log2(vals.sim_radius_km) ~= round(log2(vals.sim_radius_km)))
            add("sim_radius_km.mat", "sim_radius_km must be a power of 2 (it is " + vals.sim_radius_km + "): the old Part 2 rounds it up to one");
        end
        if isfield(vals, "min_binaray_spacing") && (vals.min_binaray_spacing < 1 || vals.min_binaray_spacing ~= round(vals.min_binaray_spacing))
            add("min_binaray_spacing.mat", "min_binaray_spacing must be a whole number of km, 1 or more (it is " + vals.min_binaray_spacing + ")");
        end
        [v, ok] = load_var("mitigation_dB.mat", "mitigation_dB");
        if ok && ~(is_numeric(v) && ~isempty(v) && all(isfinite(v), "all"))
            add("mitigation_dB.mat", "mitigation_dB must hold finite numbers");
        end
        [v, ok] = load_var("norm_aas_zero_elevation_data.mat", "norm_aas_zero_elevation_data");
        if ok && ~(is_numeric(v) && ismatrix(v) && size(v, 2) >= 2 && size(v, 1) >= 2 && all(isfinite(v), "all"))
            add("norm_aas_zero_elevation_data.mat", "needs two or more columns of finite numbers; it is " + size_text(v));
        end
        [v, ok] = load_var("bs_eirp_dist.mat", "bs_eirp_dist");
        if ok && ~(is_numeric(v) && ismatrix(v) && size(v, 2) == 2 && (isnan(k) || size(v, 1) == k))
            add("bs_eirp_dist.mat", "bs_eirp_dist must be K-by-2; it is " + size_text(v));
        end
        [v, ok] = load_var("cell_aas_dist_data.mat", "cell_aas_dist_data");
        if ok && ~(iscell(v) && isequal(size(v), [2 1]) && is_numeric(v{1}) && iscolumn(v{1}) && is_numeric(v{2}) ...
                && size(v{2}, 1) == numel(v{1}) && (isnan(k) || size(v{2}, 2) == k))
            add("cell_aas_dist_data.mat", "cell_aas_dist_data must be a 2-by-1 cell: an M-by-1 column and an M-by-K array");
        end
        [v, ok] = load_var("base_station_latlonheight.mat", "base_station_latlonheight");
        if ok && ~(is_numeric(v) && ismatrix(v) && size(v, 2) == 7 && all(isfinite(v), "all"))
            add("base_station_latlonheight.mat", "base_station_latlonheight must be N-by-7 and finite; it is " + size_text(v));
        end
        load_var("aggregate_cases.mat", "aggregate_cases");
        load_var("aggregate_rev_record.mat", "aggregate_rev_record");

        % ---- Sites
        [csd, ok] = load_var("cell_sim_data.mat", "cell_sim_data");
        if ok && ~(iscell(csd) && size(csd, 1) >= 2 && (ischar(csd{1, 1}) || isstring(csd{1, 1})) && string(csd{1, 1}) == "data_label1")
            add("cell_sim_data.mat", "cell_sim_data needs a header row starting with data_label1 and one or more sites");
            ok = false;
        end
        labels = strings(0, 1);
        if ok
            labels = string(csd(2:end, 1));
            if numel(unique(lower(labels))) < numel(labels)
                add("cell_sim_data.mat", "a site is listed more than once");
            end
            csd = drop_mitigation_column_rev1(1, csd);
            header = string(csd(1, :));
            for j = 1:numel(labels)
                check_site(labels(j), csd(j + 1, :), header, k);
            end
        end
        d = dir(rev_folder);
        sub = string({d([d.isdir]).name});
        for name = setdiff(sub(~startsWith(sub, ".") & ~startsWith(sub, "part4_")), [labels; "set aside"; "union"])
            add(name, "a folder that isn't a site of cell_sim_data. If the site left the run, set tf_recalculate (""part2"" keeps finished path loss): the folder is moved to ""set aside"". Otherwise, move it out of the Rev folder yourself");
        end
    end

    function check_site(label, row, header, k)
        % Every file of one site. row is its cell_sim_data row, and k its number, for messages
        if ~isfolder(fullfile(rev_folder, label))
            add(label, "the site has no folder: run Part 0");
            return
        end
        file = @(name) fullfile(label, label + "_" + name + ".mat");
        if isfile(fullfile(rev_folder, file("part0_error")))
            add(file("part0_error"), "Part 0 failed for this site");
        end
        marker = file("file_" + sim_number + "_grid_points_status");
        if ~isfile(fullfile(rev_folder, marker))
            add(marker, "missing: Part 0 didn't finish");
        elseif isfile(fullfile(rev_folder, file("sim_inputs"))) ...
                && dir(fullfile(rev_folder, marker)).datenum < dir(fullfile(rev_folder, file("sim_inputs"))).datenum
            add(marker, "older than _sim_inputs.mat: Part 0 didn't finish");
        end
        [v, ok] = load_var(file("sim_inputs"), "part0_row");
        if ok && ~isequaln(v, row)
            add(file("sim_inputs"), "part0_row differs from the site's row in cell_sim_data: run Part 0 again");
        end
        pts = [];
        if any(header == "base_protection_pts")
            pts = row{find(header == "base_protection_pts", 1)};
        else
            add("cell_sim_data.mat", "no base_protection_pts column");
        end
        [v, ok] = load_var(file("base_protection_pts"), "base_protection_pts");
        p = NaN;
        if ok && ~(is_numeric(v) && ismatrix(v) && size(v, 2) == 3 && ~isempty(v) && all(isfinite(v), "all"))
            add(file("base_protection_pts"), "base_protection_pts must be P-by-3 and finite; it is " + size_text(v));
        elseif ok
            p = size(v, 1);
            if ~isequaln(double(v), double(pts))
                add(file("base_protection_pts"), "base_protection_pts differs from the site's row in cell_sim_data");
            end
        end
        [v, ok] = load_var(file("base_polygon"), "base_polygon");
        if ok && ~(is_numeric(v) && ismatrix(v) && size(v, 2) == 2 && ~isempty(v) && all(isfinite(v), "all"))
            add(file("base_polygon"), "base_polygon must be finite with two columns; it is " + size_text(v));
        end
        [v, ok] = load_var(file("sim_array_list_bs"), "sim_array_list_bs");
        n = NaN;
        if ok && ~(is_numeric(v) && ismatrix(v) && size(v, 2) == 9 && size(v, 1) >= 1)
            add(file("sim_array_list_bs"), "sim_array_list_bs must be N-by-9 with one or more rows; it is " + size_text(v));
        elseif ok
            n = size(v, 1);
            if any(~isfinite(v), "all")
                add(file("sim_array_list_bs"), nnz(any(~isfinite(v), 2)) + " row(s) hold a value that isn't finite: Part 2 can't turn those towers off");
            end
            if any(v(:, 8) ~= 0)
                add(file("sim_array_list_bs"), "column 8 must be 0 in every row");
            end
            if ~all(ismember(v(:, 9), 1:3))
                add(file("sim_array_list_bs"), "column 9 (area code) must be 1, 2, or 3");
            end
        end
        [v, ok] = load_var(file("custom_antenna_pattern"), "custom_antenna_pattern");
        if ok && ~(is_numeric(v) && ismatrix(v) && size(v, 2) == 2 && size(v, 1) >= 2 && all(isfinite(v), "all"))
            add(file("custom_antenna_pattern"), "custom_antenna_pattern must be M-by-2 and finite; it is " + size_text(v));
        end
        for name = ["dpa_threshold", "ant_beamwidth", "min_ant_loss", "min_azimuth", "max_azimuth"]
            number(file(name), name);
        end
        [v, ok] = load_var(file("rx_pointing"), "rx_pointing");
        if ok && ~isstruct(v)
            add(file("rx_pointing"), "rx_pointing must be a struct");
        end
        [v, ok] = load_var(file("tx_geometry"), "tx_geometry");
        if ok
            for name = ["dist_km", "az_site_to_tx_deg", "rx_gain_dbi", "tx_gain_db"]
                if ~isstruct(v) || ~isfield(v, name)
                    add(file("tx_geometry"), "tx_geometry has no field " + name);
                elseif ~(is_numeric(v.(name)) && all(isfinite(v.(name)), "all") && (isnan(n) || size(v.(name), 1) == n) ...
                        && (isnan(p) || size(v.(name), 2) == p))
                    add(file("tx_geometry"), name + " must be N-by-P and finite; it is " + size_text(v.(name)));
                end
            end
        end
        if opts.stage ~= "part2"
            return
        end
        % ---- Part 1's files
        tag = label + "_ITM_" + sim_number;
        if ~isfile(fullfile(rev_folder, label, tag + "_dll_status.mat"))
            add(fullfile(label, tag + "_dll_status.mat"), "missing: Part 1 didn't finish");
        end
        if isnan(p)
            return
        end
        for pt = 1:p
            for pair = ["ITM_pathloss", "P2108_clutter_loss"; "pathloss", "clutter_loss"]
                f = fullfile(label, pair(1) + "_" + pt + "_" + sim_number + "_" + label + ".mat");
                [v, ok] = load_var(f, pair(2));
                if ok && ~(is_numeric(v) && ismatrix(v) && all(isfinite(v), "all") && (isnan(n) || size(v, 1) == n) ...
                        && (isnan(k) || size(v, 2) == k))
                    add(f, pair(2) + " must be N-by-K and finite; it is " + size_text(v));
                end
            end
        end
    end
end

function tf = is_numeric(v)
% Real numbers of any numeric class
tf = isnumeric(v) && isreal(v);
end

function s = size_text(v)
% The size and class of a value, for messages
s = strjoin(string(size(v)), "-by-") + " " + class(v);
end
