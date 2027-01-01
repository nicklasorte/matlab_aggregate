function in = read_aggregate_workbook_rev1(app, file)
%READ_AGGREGATE_WORKBOOK_REV1 Read and check the aggregate input workbook.
%   in = READ_AGGREGATE_WORKBOOK_REV1(app, file) reads the sheets Run,
%   Locations, Points, Satellites, and Selectivity (aggregate_input_columns_rev1 lists
%   the inputs) and returns a struct:
%     Run                struct, one field per run value; the 0/1/3 choices
%                        come back as numbers
%     Locations          table, every site, with workbook_row. Blank
%                        overrides hold the Run value
%     Points             table of antennas (may be empty)
%     Satellites         table of satellites (may be empty)
%     Selectivity        table of receiver curve points
%     base_station_file  full path of the tower file, "" when not used
%   A blank row is skipped, and Points and Satellites can be missing.
%
%   A list is numbers separated by spaces or commas. A range in MATLAB's
%   form, start:step:stop or start:stop, also works, alone or among the
%   numbers: 0:10:30 is 0 10 20 30. The list comes back rising, each value
%   once. mitigation_dB, and array_mitigation of a site, must hold 0, and no
%   value twice. A site with a blank array_mitigation takes mitigation_dB.
%   Excel stores a range typed in a General cell as a time of day: 0:10:30
%   becomes 0.0073. The reader stops at a list cell with a time format, and
%   at a mitigation_dB above 0 and under 0.1 dB, and says how to fix it.
%
%   Every problem is collected, and one error lists them all by sheet and
%   cell, for example "Run!B5 (mc_size): blank".
%
%   Errors: agg:Workbook.
%
%   Built-ins: sheetnames, readcell. readtable isn't used: it turns text it
%   can't read into NaN without saying so. The cell checks follow
%   read_ras_workbook_rev1 (matlab_single_entry).
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app %#ok<INUSA> app keeps the shared call signature
    file (1, 1) string {mustBeFile}
end
cols = aggregate_input_columns_rev1();
have = sheetnames(file);
need = ["Run", "Locations", "Selectivity"];
if ~all(ismember(need, have))
    error("agg:Workbook", "%s has no sheet %s.", file, strjoin(need(~ismember(need, have)), ", "));
end
[bad, time_cells] = error_cells(file, unique(cols.sheet));      % readcell reads #N/A and the like as blank, and a time as a number

% Run: name in column A, value in column B
c = readcell(file, Sheet="Run", Range="A1");
c(:, end + 1:2) = {missing};
txt = as_text(c(:, 1:2));
names = txt(:, 1);
want = cols(cols.sheet == "Run", :);
unknown = find(names ~= "" & ~ismember(names, [want.name; "name"]));
bad = [bad; "Run!A" + unknown + ": """ + names(unknown) + """ isn't a run value"];
in.Run = struct();
run_cell = "Run (" + want.name + ")";            % where each run value is, for messages
run_bad = false(height(want), 1);
for k = 1:height(want)
    row = find(names == want.name(k));
    raw = {missing};
    raw_txt = "";
    if ~isempty(row)
        raw = c(row(1), 2);
        raw_txt = txt(row(1), 2);
        run_cell(k) = "Run!B" + row(1) + " (" + want.name(k) + ")";
    end
    if numel(row) > 1
        bad(end + 1, 1) = "Run!A" + row(2) + " (" + want.name(k) + "): listed twice"; %#ok<AGROW> error path
    end
    [in.Run.(want.name(k)), msg] = check_cells(raw, raw_txt, want(k, :));
    if want.type(k) == "list" && ~isempty(row) && ismember("Run!B" + row(1), time_cells)
        msg = "Excel stored this cell as a time of day (" + raw_txt + "), because a range such as 0:10:30 was typed in a cell that isn't in Text format. " + ...
            "Set the cell's format to Text and type the range again, or write the list with spaces: 0 10 20 30";
    end
    if msg ~= ""
        bad(end + 1, 1) = run_cell(k) + ": " + msg; %#ok<AGROW> error path
        run_bad(k) = true;
    end
end
for name = want.name(want.type == "choice" & ~ismember(want.name, ["run_mode", "tx_source", "rx_gain_model", "pointing_method"])).'
    in.Run.(name) = str2double(in.Run.(name));   % the 0/1/3 choices
end

% The table sheets: headers in row 1
for sheet = ["Locations", "Points", "Satellites", "Selectivity"]
    want_t = cols(cols.sheet == sheet, :);
    in.(sheet) = empty_table(want_t);
    if ismember(sheet, have)
        [in.(sheet), msg] = read_sheet(file, sheet, want_t, time_cells);
        bad = [bad; msg]; %#ok<AGROW> four sheets
    end
end

bad = [bad; run_problems(in.Run, want, run_cell, run_bad); site_problems(in); single_entry_problems(in, want, run_cell, run_bad); draw_list_problems(in.Run, want, run_cell, run_bad)];
in.base_station_file = "";
if in.Run.run_mode ~= "single_entry" && in.Run.base_station_file ~= "" && ismember(in.Run.tx_source, ["base_stations", "ue_per_sector"])
    in.base_station_file = fullfile(fileparts(string(which_file(file))), in.Run.base_station_file);
    if ~isfile(in.base_station_file)
        bad(end + 1, 1) = run_cell(want.name == "base_station_file") + ": no file " + in.base_station_file;
    end
end
if ~isempty(bad)
    error("agg:Workbook", "%s has %d problem(s):\n%s", file, numel(bad), strjoin("  " + bad, newline));
end

in.Run.reliability = unique(in.Run.reliability);
for name = ["move_list_reliability", "agg_check_reliability"]
    if all(isnan(in.Run.(name)))
        in.Run.(name) = in.Run.reliability;
    end
    in.Run.(name) = unique(in.Run.(name));
end
in.Run.single_reliability = unique(in.Run.single_reliability);
in.Run.ue_single_reliability = unique(in.Run.ue_single_reliability);
in.Run.mitigation_dB = unique(in.Run.mitigation_dB);
blank = cellfun(@(m) any(isnan(m)), in.Locations.array_mitigation);
in.Locations.array_mitigation(blank) = {in.Run.mitigation_dB};
in.Locations.array_mitigation = cellfun(@unique, in.Locations.array_mitigation, UniformOutput=false);
in.Run.phase_revs = unique(in.Run.phase_revs(~isnan(in.Run.phase_revs)));       % none: 1-by-0
for name = ["Noise_TempK", "rx_ant_gain_dbi", "tx_height_m", "in_ratio", "mc_percentile"]
    in.Locations.(name) = fillmissing(in.Locations.(name), "constant", in.Run.(name));
end
end

% ------------------------------------------------------------------------
function f = which_file(file)
% Full path of an existing file, so the tower file is found from any folder
d = dir(file);
f = fullfile(d(1).folder, d(1).name);
end

function bad = run_problems(r, want, where, already)
% Rules across run values. An input that tx_source uses can't be blank. One
% that it doesn't use can stay filled, so one workbook holds the tower and
% the handset inputs (2026-12-29). Such a value changes no result.
bad = strings(0, 1);
at = @(name) find(want.name == name);
uses.base_stations = ["base_station_file", "bs_eirp_dbm_mhz"];
uses.ue_grid = ["ue_eirp_dbm", "ue_height_m", "ue_grid_km"];
uses.ue_per_sector = ["base_station_file", "ue_eirp_dbm", "ue_height_m", "ue_per_sector", "ue_max_dist_km"];
if ~already(at("tx_source")) && ~already(at("run_mode"))
    need = uses.(r.tx_source);
    who = "tx_source " + r.tx_source + " needs it";
    if r.run_mode == "single_entry" && r.tx_source == "ue_grid"
        need = ["ue_eirp_dbm", "ue_height_m"];
        who = "run_mode single_entry with tx_source ue_grid needs it";
    elseif r.run_mode == "single_entry"           % no tower file: a grid of towers
        need = "bs_eirp_dbm_mhz";
        who = "run_mode single_entry needs it";
    elseif r.run_mode == "both" && r.tx_source ~= "ue_grid"
        need = [need, "bs_eirp_dbm_mhz"];
    end
    for name = unique([uses.base_stations, uses.ue_grid, uses.ue_per_sector])
        k = at(name);
        is_blank = isequal(r.(name), "") || (isnumeric(r.(name)) && isnan(r.(name)));
        used = ismember(name, need);
        if already(k)
            continue
        elseif used && is_blank
            bad(end + 1, 1) = where(k) + ": blank; " + who; %#ok<AGROW> error path
        end
    end
end
if r.rx_gain_model == "flat" && isnan(r.rx_ant_gain_dbi) && ~already(at("rx_ant_gain_dbi"))
    bad(end + 1, 1) = where(at("rx_ant_gain_dbi")) + ": blank; rx_gain_model flat needs it";
end
for name = ["mc_size", "base_seed", "draw_rev", "mc_draw_sets", "ue_per_sector", "ue_mc_size"]
    v = r.(name);
    if ~already(at(name)) && ~isnan(v) && v ~= round(v)
        bad(end + 1, 1) = where(at(name)) + ": must be a whole number"; %#ok<AGROW> error path
    end
end
for name = ["sim_radius_km", "ue_sim_radius_km"]
    if ~already(at(name)) && log2(r.(name)) ~= round(log2(r.(name)))
        bad(end + 1, 1) = where(at(name)) + ": must be a power of 2 (64, 128, 256, 512, ...); the old Part 2 rounds it up to one"; %#ok<AGROW> error path
    end
end
if ~already(at("min_binaray_spacing")) && (r.min_binaray_spacing < 1 || r.min_binaray_spacing ~= round(r.min_binaray_spacing))
    bad(end + 1, 1) = where(at("min_binaray_spacing")) + ": must be a whole number of km, 1 or more";
end
if ~already(at("mitigation_dB"))
    bad = [bad; where(at("mitigation_dB")) + ": " + list_problems(r.mitigation_dB)];
end
if isnan(r.second_in_ratio) ~= isnan(r.second_mc_percentile) && ~any(already([at("second_in_ratio"), at("second_mc_percentile")]))
    bad(end + 1, 1) = "Run (second_in_ratio, second_mc_percentile): fill in both or neither";
end
end

function bad = draw_list_problems(r, want, where, already)
% The percentages that the draws use have to be ones that path loss is computed for
bad = strings(0, 1);
for name = ["move_list_reliability", "agg_check_reliability"]
    k = find(want.name == name);
    extra = setdiff(r.(name), r.reliability);
    if ~all(isnan(r.(name))) && ~already(k) && ~already(want.name == "reliability") && ~isempty(extra)
        bad(end + 1, 1) = where(k) + ": " + strjoin(compose("%.15g", extra), ", ") + " isn't on reliability, so there is no path loss for it"; %#ok<AGROW> two inputs
    end
end
end

function bad = single_entry_problems(in, want, where, already)
% What a single-entry run needs, when run_mode asks for one
bad = strings(0, 1);
r = in.Run;
at = @(name) find(want.name == name);
if ~ismember(r.run_mode, ["single_entry", "both"])
    return
end
handset = r.tx_source == "ue_grid";
lists = ["single_reliability", "ue_single_reliability"];
list = lists(1 + handset);
for name = ["grid_spacing", "single_reliability"]
    if ~handset && all(isnan(r.(name))) && ~already(at(name))
        bad(end + 1, 1) = where(at(name)) + ": blank; run_mode " + r.run_mode + " needs it"; %#ok<AGROW> two inputs
    end
end
[u, ~, j] = unique(r.(list));
twice = u(accumarray(j(:), 1) > 1);
if ~isempty(twice)
    bad(end + 1, 1) = where(at(list)) + ": " + strjoin(compose("%.15g", twice), ", ") + " is there twice";
end
if ~handset && ~already(at("sim_radius_km")) && r.sim_radius_km < 8
    bad(end + 1, 1) = where(at("sim_radius_km")) + ": single entry needs 8 km or more";
end
L = in.Locations(in.Locations.run == 1, :);
h = fillmissing(L.tx_height_m, "constant", r.tx_height_m);
gap = ~handset & isnan(h) & ~already(at("tx_height_m"));
bad = [bad; "Locations row " + L.workbook_row(gap) + " (tx_height_m): " + L.data_label1(gap) + " needs a tower height here or on Run, because run_mode is " + r.run_mode];
clutter = r.single_tf_clutter;
if isnan(clutter)
    clutter = r.tf_clutter;
end
if clutter == 3 && ~handset
    rule = "With tf_clutter 3, it must be 20 (urban), 25 (suburban), or 35 (rural)";
    if any(isnan(L.tx_height_m)) && ~isnan(r.tx_height_m) && ~ismember(r.tx_height_m, [20 25 35])
        bad(end + 1, 1) = where(at("tx_height_m")) + ": " + r.tx_height_m + " m. " + rule;
    end
    odd = ~isnan(L.tx_height_m) & ~ismember(L.tx_height_m, [20 25 35]);
    bad = [bad; "Locations row " + L.workbook_row(odd) + " (tx_height_m): " + L.tx_height_m(odd) + " m. " + rule];
end
if r.rx_gain_model == "s580"
    several = arrayfun(@(x) nnz(in.Points.data_label1 == x) > 1, L.data_label1);
    bad = [bad; "Locations row " + L.workbook_row(several) + ": " + L.data_label1(several) + " has several antennas on Points. Single entry with s580 takes one"];
end
end

function msg = list_problems(m)
% What is wrong with a list of reductions, one string each. None: 0-by-1
msg = strings(0, 1);
small = m(m > 0 & m < 0.1);
[u, ~, j] = unique(m);
twice = u(accumarray(j(:), 1) > 1);
if ~isempty(small)
    msg(end + 1, 1) = strjoin(compose("%.15g", small), ", ") + " is above 0 and under 0.1 dB. Excel stores a typed range " + ...
        "such as 0:10:30 as a time of day (0.0073). Set the cell's format to Text and type the range again, or write the list with spaces: 0 10 20 30";
elseif ~any(m == 0)
    msg(end + 1, 1) = "must hold 0, for the towers that Part 3 doesn't change. For example 0 10 20 30, or 0:10:30";
end
if ~isempty(twice)
    msg(end + 1, 1) = strjoin(compose("%.15g", twice), ", ") + " is there twice";
end
end

function bad = site_problems(in)
% Rules across the Locations, Points, and Selectivity sheets
L = in.Locations;
P = in.Points;
S = in.Selectivity;
bad = strings(0, 1);
if height(L) == 0
    bad = "Locations: no sites";
    return
elseif ~any(L.run == 1)
    bad = "Locations: no site has run = yes";
end
for k = 1:height(L)                                 % a blank list, NaN, takes the run's
    m = L.array_mitigation{k};
    if ~any(isnan(m))
        bad = [bad; "Locations row " + L.workbook_row(k) + " (array_mitigation): " + list_problems(m)]; %#ok<AGROW> error path
    end
end
lost = setdiff(split(in.Run.example_sites), [L.data_label1(L.run == 1); ""]);
if ~isempty(lost)
    bad(end + 1, 1) = "Run (example_sites): " + strjoin(lost, ", ") + " isn't a site with run = yes";
end
named = find(L.satellites ~= "");
if all(ismember(split(strjoin(L.satellites(named), " ")), in.Satellites.sat_id))
    named = [];                                     % every name is known: no row to look at
end
for k = named(:).'
    lost = setdiff(split(L.satellites(k)), in.Satellites.sat_id);
    if ~isempty(lost)
        bad(end + 1, 1) = "Locations row " + L.workbook_row(k) + " (satellites): " + strjoin(lost, ", ") + " isn't on Satellites"; %#ok<AGROW> error path
    end
end
for k = find(L.satellites ~= "").'
    s = split(L.satellites(k));
    [u, ~, j] = unique(s(s ~= ""));
    twice = u(accumarray(j(:), 1) > 1);
    if ~isempty(twice)
        bad(end + 1, 1) = "Locations row " + L.workbook_row(k) + " (satellites): " + strjoin(twice, ", ") + " is listed twice"; %#ok<AGROW> error path
    end
end
% A dish on Points can name its satellite. The name has to be one of its
% site's satellites, and each satellite of a site that runs with s580 needs
% a dish, or the site's gain would leave that satellite out.
for k = find(P.sat_id ~= "").'
    site = find(L.data_label1 == P.data_label1(k), 1);
    if ~isempty(site) && ~ismember(P.sat_id(k), split(L.satellites(site)))
        bad(end + 1, 1) = "Points row " + P.workbook_row(k) + " (sat_id): " + P.sat_id(k) + " isn't in the satellites of " + P.data_label1(k); %#ok<AGROW> error path
    end
end
if in.Run.rx_gain_model == "s580"
    for k = find(L.run == 1 & L.satellites ~= "" & ismember(L.data_label1, P.data_label1)).'
        own = P.sat_id(P.data_label1 == L.data_label1(k));
        none = setdiff(split(L.satellites(k)), own);
        if ~any(own == "") && ~isempty(none)
            bad(end + 1, 1) = "Locations row " + L.workbook_row(k) + " (satellites): no dish on Points for " + strjoin(none, ", "); %#ok<AGROW> error path
        end
    end
end
if numel(unique(lower(in.Satellites.sat_id))) < height(in.Satellites)
    bad(end + 1, 1) = "Satellites: a sat_id is repeated";
end
[~, first] = unique(lower(L.data_label1), "stable");     % folder names ignore case on Windows and macOS
again = setdiff(1:height(L), first).';
bad = [bad; "Locations row " + L.workbook_row(again) + ": " + L.data_label1(again) + " is repeated"];
lost = ~ismember(P.data_label1, [L.data_label1; ""]);
bad = [bad; "Points row " + P.workbook_row(lost) + ": " + P.data_label1(lost) + " isn't on Locations"];
lost = ~ismember(L.selectivity_curve, [S.curve_id; ""]);
bad = [bad; "Locations row " + L.workbook_row(lost) + " (selectivity_curve): " + L.selectivity_curve(lost) + " isn't on Selectivity"];
% Heights: a site that runs needs one, on Points when it has rows there
running = L.data_label1(L.run == 1);
no_height = L.run == 1 & isnan(L.rx_height_m) & ~ismember(L.data_label1, P.data_label1);
bad = [bad; "Locations row " + L.workbook_row(no_height) + " (rx_height_m): " + L.data_label1(no_height) + " runs, so it needs a height"];
no_height = ismember(P.data_label1, running) & isnan(P.rx_height_m);
bad = [bad; "Points row " + P.workbook_row(no_height) + " (rx_height_m): " + P.data_label1(no_height) + " runs, so it needs a height"];
gap = L.run == 1 & isnan(L.rx_tuned_mhz);
bad = [bad; "Locations row " + L.workbook_row(gap) + " (rx_tuned_mhz): " + L.data_label1(gap) + " runs, so it needs a frequency"];
gap = L.run == 1 & L.selectivity_curve == "";
bad = [bad; "Locations row " + L.workbook_row(gap) + " (selectivity_curve): " + L.data_label1(gap) + " runs, so it needs a curve"];
if in.Run.rx_gain_model == "s580"
    gap = L.run == 1 & isnan(L.ant_diameter_m);
    bad = [bad; "Locations row " + L.workbook_row(gap) + " (ant_diameter_m): blank; rx_gain_model s580 needs it"];
    gap = L.run == 1 & L.satellites == "";
    bad = [bad; "Locations row " + L.workbook_row(gap) + " (satellites): blank; rx_gain_model s580 needs it"];
end
q = sortrows(S(S.curve_id ~= "", :), ["curve_id", "offset_khz"]);       % each curve's rows together, by offset
[id, ~, j] = unique(q.curve_id);
flat = [false; j(2:end) == j(1:end - 1) & (q.offset_khz(2:end) <= q.offset_khz(1:end - 1) ...
    | q.attenuation_db(2:end) <= q.attenuation_db(1:end - 1))];
flat = flat(1:height(q));                           % none when there are no rows
weak = accumarray(j, 1, [numel(id), 1]) < 2 | accumarray(j, flat, [numel(id), 1]) > 0;
bad = [bad; "Selectivity (" + id(weak) + "): needs two or more offsets, with attenuation rising as offset rises"];
end

% ------------------------------------------------------------------------
function [t, bad] = read_sheet(file, sheet, want, time_cells)
% One table sheet: headers in row 1, then a row for each item. bad lists the problems
bad = strings(0, 1);
c = readcell(file, Sheet=sheet, Range="A1");
t = empty_table(want);
if isempty(c)
    return
end
txt = as_text(c);
head = txt(1, :);
lost = want.name(want.required & ~ismember(want.name, head));
if ~isempty(lost)
    bad = sheet + "!1: no column " + lost;
end
extra = head(head ~= "" & ~ismember(head, want.name));
if ~isempty(extra)
    bad = [bad; sheet + "!1: """ + extra(:) + """ isn't a column of this sheet"];
end
[u, ~, j] = unique(head(head ~= ""));
twice = u(accumarray(j(:), 1) > 1);
if ~isempty(twice)
    bad = [bad; sheet + "!1: column " + twice(:) + " is there twice"];
end
if ~isempty(bad)
    return
end
rows = find(any(txt ~= "", 2));
rows = rows(rows > 1);
if isempty(rows)
    return
end
data = cell(1, height(want));
for k = 1:height(want)                   % one check per column
    col = find(head == want.name(k), 1);
    if want.type(k) == "list"            % each cell holds a list of its own
        [data{k}, msg] = list_column(c, txt, rows, col, want(k, :));
        if ~isempty(col)
            msg(ismember(sheet + "!" + column_letters(col) + rows, time_cells)) = "Excel stored this cell as a time of day, because a range such as 0:10:30 was typed " + ...
                "in a cell that isn't in Text format. Set the cell's format to Text and type the range again, or write the list with spaces: 0 10 20 30";
            hit = msg ~= "";
            bad = [bad; sheet + "!" + column_letters(col) + rows(hit) + " (" + want.name(k) + "): " + msg(hit)]; %#ok<AGROW> error path
        end
        continue
    end
    if isempty(col)                      % an optional column that isn't there: blank in every row
        data{k} = check_cells(repmat({missing}, numel(rows), 1), strings(numel(rows), 1), want(k, :));
        continue
    end
    [data{k}, msg] = check_cells(c(rows, col), txt(rows, col), want(k, :));
    hit = msg ~= "";
    if any(hit)
        bad = [bad; sheet + "!" + column_letters(col) + rows(hit) + " (" + want.name(k) + "): " + msg(hit)]; %#ok<AGROW> error path
    end
end
t = table(data{:}, rows, VariableNames=[want.name; "workbook_row"]);
end

function [v, msg] = list_column(c, txt, rows, col, w)
% One list for each row, in a cell array. A blank cell, or no such column,
% gives the default
v = repmat({w.default}, numel(rows), 1);
msg = strings(numel(rows), 1);
if ~isempty(col)
    for k = 1:numel(rows)
        [v{k}, msg(k)] = check_cells(c(rows(k), col), txt(rows(k), col), w);
    end
end
end

function t = empty_table(want)
% A table with the columns of the sheet and no rows
types = repmat("double", height(want), 1);
types(ismember(want.type, ["label", "text"])) = "string";
types(want.type == "list") = "cell";
t = table(Size=[0, height(want) + 1], VariableTypes=[types; "double"], VariableNames=[want.name; "workbook_row"]);
end

function [v, msg] = check_cells(raw, txt, w)
% The cells of one column against its row of aggregate_input_columns_rev1.
% txt is as_text(raw). v has one row per cell. msg is "" for a good cell
msg = strings(numel(raw), 1);
blank = txt == "";
given = ~blank;
switch w.type
    case {"text", "label"}
        v = txt;
        if w.type == "label"
            bad = given & ~matches(txt, regexpPattern("[A-Za-z0-9_\-]+"));
            msg(bad) = """" + txt(bad) + """ can hold only letters, digits, - and _";
        end
    case "choice"
        words = split(w.choices);
        v = lower(txt);
        bad = given & ~ismember(v, words);
        msg(bad) = """" + txt(bad) + """ must be " + replace(w.choices, " ", " or ");
        words = [words; ""];
        v(blank) = words(min([w.default, numel(words)]));     % NaN, no default: ""
    case "yesno"
        v = NaN(size(txt));
        v(ismember(lower(txt), ["yes", "y", "1", "true"])) = 1;
        v(ismember(lower(txt), ["no", "n", "0", "false"])) = 0;
        bad = given & isnan(v);
        msg(bad) = """" + txt(bad) + """ must be yes or no";
        v(blank) = w.default;
    otherwise
        is_number = cellfun(@isnumeric, raw) & given;
        is_logical = cellfun(@islogical, raw);
        txt(is_logical) = upper(string(raw(is_logical)));
        if w.type == "list" && given && ~is_number && ~is_logical      % one cell with several numbers
            v = list_numbers(txt);
        else
            v = str2double(txt);         % NaN for TRUE, which isn't 1 here
            v(is_number) = cellfun(@double, raw(is_number));           % the cell's own value, not its 15 digits
            v(blank) = w.default;
        end
        bad = given & any(~isfinite(v) | imag(v) ~= 0, 2);
        msg(bad) = """" + txt(bad) + """ isn't a number";
        v(bad, :) = NaN;
        v = real(v);
        bad = given & any(v < w.min | v > w.max, 2);
        msg(bad) = txt(bad) + " is outside " + w.min + " to " + w.max + " " + w.unit;
end
if w.required
    msg(blank) = "blank";
end
end

function v = list_numbers(txt)
% The numbers of one list cell, as a row. A part with a colon is a range in
% MATLAB's form, start:step:stop or start:stop. Anything else that isn't a
% number gives NaN, which the caller reports.
% Built-ins: str2double and colon. str2num and eval aren't used: they run
% whatever the cell holds.
part = split(strip(regexprep(txt, "[,;\s]+", " "))).';
v = cell(1, numel(part));
for k = 1:numel(part)
    x = str2double(split(part(k), ":")).';        % one number, or the two or three of a range
    if isscalar(x)
        v{k} = x;                                  % NaN when it isn't a number
    elseif any(~isfinite(x))
        v{k} = NaN;
    elseif numel(x) == 2
        v{k} = x(1):x(2);
    elseif numel(x) == 3
        v{k} = x(1):x(2):x(3);
    else
        v{k} = NaN;
    end
    if isempty(v{k})                               % a range that holds nothing, such as 30:10:0
        v{k} = NaN;
    end
end
v = [v{:}];
end

function s = as_text(c)
% Cells as stripped strings, "" for blank; numbers keep 15 digits
s = strings(size(c));
is_text = cellfun(@(x) ischar(x) || isstring(x) || isdatetime(x), c);
is_number = cellfun(@(x) (isnumeric(x) || islogical(x)) && ~isempty(x), c);
if any(is_text, "all")
    s(is_text) = strip(replace(string(c(is_text)), char(160), " "));
end
if any(is_number, "all")
    x = cellfun(@double, c(is_number));
    s(is_number) = compose("%.15g", x(:));
    s(is_number & s == "NaN") = "";
end
s(ismissing(s)) = "";
end

function s = column_letters(k)
% Excel letters of column number k: 1 is A, 27 is AA
s = "";
while k > 0
    s = char('A' + mod(k - 1, 26)) + s;
    k = floor((k - 1) / 26);
end
end

function [bad, time_cells] = error_cells(file, sheets)
% Cells holding an Excel error, from the workbook's XML: readcell returns
% them as missing, and its ImportErrorRule needs a type for every column.
% time_cells lists the number cells with a date or time format, such as
% "Run!B40": readcell returns those as plain numbers (R2025b).
bad = strings(0, 1);
time_cells = strings(0, 1);
folder = string(tempname);
unzip(file, folder);
done = onCleanup(@() rmdir(folder, "s"));
book = fileread(fullfile(folder, "xl", "workbook.xml"));
rels = fileread(fullfile(folder, "xl", "_rels", "workbook.xml.rels"));
timed = time_formats(folder);
tags = string(regexp(book, "<(?:\w+:)?sheet\s[^>]*>", "match"));
links = string(regexp(rels, "<Relationship\s[^>]*>", "match"));
for tag = tags                             % one per sheet
    name = attribute(tag, "name");
    if ~ismember(name, sheets)
        continue
    end
    link = links(arrayfun(@(x) attribute(x, "Id") == attribute(tag, "r:id"), links));
    target = attribute(link(1), "Target");
    if startsWith(target, "/")
        part = fullfile(folder, extractAfter(target, 1));
    else
        part = fullfile(folder, "xl", target);
    end
    cells = string(regexp(fileread(part), "<(?:\w+:)?c\s[^>]*>", "match"));
    for c = cells(contains(cells, "t=""e"""))
        bad(end + 1, 1) = name + "!" + attribute(c, "r") + ": an Excel error (such as #N/A)"; %#ok<AGROW> error path
    end
    if isempty(timed)
        continue
    end
    for c = cells(~contains(cells, " t=""") | contains(cells, " t=""n"""))     % number cells
        style = str2double(attribute(c, "s"));
        if ~isnan(style) && style < numel(timed) && timed(style + 1)
            time_cells(end + 1, 1) = name + "!" + attribute(c, "r"); %#ok<AGROW> a few cells at most
        end
    end
end
end

function tf = time_formats(folder)
% For each cell format of xl/styles.xml, in order: true when it shows a date
% or a time. Excel's built-in formats 14 to 22 and 45 to 47 do, and so does
% a custom format with h, m, s, d, or y outside quotes and brackets
tf = false(1, 0);
styles_file = fullfile(folder, "xl", "styles.xml");
if ~isfile(styles_file)
    return
end
styles = string(fileread(styles_file));
xfs = extractBetween(styles, "<cellXfs", "</cellXfs>");
if isempty(xfs)
    return
end
id = str2double(arrayfun(@(x) attribute(x, "numFmtId"), string(regexp(xfs(1), "<xf\s[^>]*>", "match"))));
custom_time = [];
for tag = string(regexp(styles, "<numFmt\s[^>]*>", "match"))       % custom formats, if any
    code = regexprep(attribute(tag, "formatCode"), "(&quot;.*?&quot;|\[[^\]]*\]|\\.)", "");
    if ~isempty(regexp(code, "[hmsdyHMSDY]", "once"))
        custom_time(end + 1) = str2double(attribute(tag, "numFmtId")); %#ok<AGROW> a few formats
    end
end
tf = ismember(id, [14:22, 45:47, custom_time]);
end

function v = attribute(tag, name)
% The value of an attribute of an XML tag, or "" without it
v = string(regexp(tag, "\s" + name + "=""([^""]*)""", "tokens", "once"));
if isempty(v)
    v = "";
end
end
