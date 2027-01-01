function file = make_aggregate_template_rev1(file, values)
%MAKE_AGGREGATE_TEMPLATE_REV1 Write the aggregate input workbook, blank or filled.
%   file = MAKE_AGGREGATE_TEMPLATE_REV1(file) writes a blank workbook with
%   the sheets Locations, Run, Points, Satellites, Selectivity, and README. Optional run
%   values show their defaults.
%   file = MAKE_AGGREGATE_TEMPLATE_REV1(file, values) fills it: values is a
%   struct with any of Run (struct; a list can be a vector) and Locations,
%   Points, Satellites, Selectivity (tables with those sheets' columns).
%
%   The mitigation_dB cell is in Excel's Text format, so that Excel keeps a
%   typed range such as 0:10:30 as text. In a General cell, Excel turns it
%   into a time of day.
%
%   Errors: agg:Template (the file exists, a name that isn't an input, or
%   the Text format can't be set).
%
%   Built-ins: writecell (it also fits the column widths), and unzip and
%   zip for the Text format, which writecell has no option for.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    file (1, 1) string
    values (1, 1) struct = struct()
end
if isfile(file)
    error("agg:Template", "%s exists; choose a new name.", file);
end
cols = aggregate_input_columns_rev1();
sheets = unique(cols.sheet, "stable").';
stop_on_unknown(string(fieldnames(values)), sheets, "sheet");
for sheet = string(fieldnames(values)).'         % every name, before anything is written
    if sheet == "Run"
        given_names = string(fieldnames(values.Run));
    else
        given_names = string(values.(sheet).Properties.VariableNames);
    end
    stop_on_unknown(given_names, cols.name(cols.sheet == sheet), "column or value of " + sheet);
end

% README: what each sheet is for, then every input
limits = strings(height(cols), 1);
ranged = ismember(cols.type, ["number", "list"]);
limits(ranged) = compose("%.10g to %.10g", cols.min(ranged), cols.max(ranged));
limits(cols.type == "yesno") = "yes or no";
limits(cols.type == "choice") = replace(cols.choices(cols.type == "choice"), " ", " or ");
blank = repmat("uses the default", height(cols), 1);
blank(cols.required) = "not allowed";
blank(~cols.required & isnan(cols.default)) = "allowed";
blank(cols.if_blank ~= "") = cols.if_blank(cols.if_blank ~= "");
top = [
    "Aggregate interference inputs. DRAFT//PRE-DECISIONAL", ""
    "Fill in Run, Locations, and Selectivity. Points is optional, and Satellites is needed only for rx_gain_model s580.", ""
    "Run", "One value per row, in column B. Separate a list with spaces. mitigation_dB also takes a range, such as 0:10:30."
    "Locations", "One site per row. A filled cell under a column that is also on Run replaces the Run value for that site."
    "Points", "One antenna per row, for a site with several. They replace the Locations coordinates and height. sat_id says which satellite a dish points at."
    "Satellites", "Geostationary satellites the dishes point at. Needed when rx_gain_model is s580."
    "Selectivity", "Receiver selectivity curves, one point per row."
    ];
top(:, 3:6) = "";

% Run
r = cols(cols.sheet == "Run", :);
given = struct();
if isfield(values, "Run")
    given = values.Run;
end
vals = repmat({''}, height(r), 1);
for k = 1:height(r)
    if isfield(given, r.name(k))
        vals{k} = as_cell(given.(r.name(k)), r.type(k));
    elseif r.type(k) == "choice" && ~isnan(r.default(k))
        words = split(r.choices(k));
        vals{k} = as_cell(words(r.default(k)), "choice");
    elseif ~isnan(r.default(k))
        vals{k} = r.default(k);
    end
end

% Sheets in tab order: the sites, the run values, the other tables, then README
for sheet = ["Locations", "Run", setdiff(sheets, ["Locations", "Run"], "stable")]
    if sheet == "Run"
        writecell([{'name', 'value', 'unit', 'what it is'}; cellstr(r.name), vals, cellstr(r.unit), cellstr(r.help)], file, Sheet="Run");
        continue
    end
    w = cols(cols.sheet == sheet, :);
    out = cellstr(w.name).';
    if isfield(values, sheet)
        t = values.(sheet);
        have = string(t.Properties.VariableNames);
        data = repmat({''}, height(t), height(w));
        for k = find(ismember(w.name, have)).'
            data(:, k) = as_cells(t.(w.name(k)), w.type(k));
        end
        out = [out; data]; %#ok<AGROW> four sheets
    end
    writecell(out, file, Sheet=sheet);
end
writecell(cellstr([top; repmat("", 1, 6); "sheet", "name", "what it is", "unit", "allowed", "if blank"; ...
    cols.sheet, cols.name, cols.help, cols.unit, limits, blank]), file, Sheet="README");
for name = ["mitigation_dB", "phase_revs", "single_reliability", "ue_single_reliability", "move_list_reliability", "agg_check_reliability"]
    text_format(file, "Run", "B" + (find(r.name == name) + 1));
end
end

function text_format(file, sheet, ref)
% Puts one cell in Excel's Text format: built-in number format 49, "@".
% The workbook is a zip of XML files. This adds one cell format to
% xl/styles.xml, points the cell at it, and zips the files again.
folder = string(tempname);
unzip(file, folder);
done = onCleanup(@() rmdir(folder, "s"));
tag = regexp(fileread(fullfile(folder, "xl", "workbook.xml")), "<sheet\s[^>]*name=""" + sheet + """[^>]*>", "match", "once");
id = string(regexp(tag, "r:id=""([^""]*)""", "tokens", "once"));
link = regexp(fileread(fullfile(folder, "xl", "_rels", "workbook.xml.rels")), "<Relationship\s[^>]*Id=""" + id + """[^>]*>", "match", "once");
part = fullfile(folder, "xl", string(regexp(link, "Target=""([^""]*)""", "tokens", "once")));
styles_file = fullfile(folder, "xl", "styles.xml");
if isempty(id) || ~isfile(part) || ~isfile(styles_file)
    error("agg:Template", "Can't set the Text format: the workbook's parts for sheet %s weren't found.", sheet);
end
styles = fileread(styles_file);
count = str2double(regexp(styles, "<cellXfs count=""(\d+)""", "tokens", "once"));
xml = fileread(part);
cell_tag = "<c r=""" + ref + """ s=""\d+""";
if ~isscalar(count) || isnan(count) || numel(regexp(styles, "</cellXfs>", "match")) ~= 1 || numel(regexp(xml, cell_tag, "match")) ~= 1
    error("agg:Template", "Can't set the Text format of %s!%s: the workbook isn't laid out as writecell writes it.", sheet, ref);
end
styles = regexprep(styles, "<cellXfs count=""\d+""", "<cellXfs count=""" + (count + 1) + """", "once");
styles = replace(styles, "</cellXfs>", "<xf numFmtId=""49"" fontId=""0"" fillId=""0"" borderId=""0"" xfId=""0"" applyNumberFormat=""true""/></cellXfs>");
xml = regexprep(xml, cell_tag, "<c r=""" + ref + """ s=""" + count + """", "once");      % formats count from 0: the new one is number count
put(styles_file, styles);
put(part, xml);
d = dir(folder);
names = setdiff(string({d.name}), [".", ".."]);
zipped = string(tempname) + ".zip";
zip(zipped, cellstr(names), folder);
movefile(zipped, file, "f");
end

function put(file, text)
% Write one UTF-8 text file
id = fopen(file, "w", "n", "UTF-8");
if id < 0
    error("agg:Template", "Can't write %s.", file);
end
fwrite(id, unicode2native(char(text), "UTF-8"));
fclose(id);
end

function stop_on_unknown(given, known, what)
% Stop on a name that isn't an input
lost = setdiff(given, known);
if ~isempty(lost)
    error("agg:Template", "Not a %s: %s.", what, strjoin(lost, ", "));
end
end

function x = as_cell(v, type)
% One run value as Excel should show it
if isnumeric(v) && ~isscalar(v)
    x = char(strjoin(compose("%.15g", v(:)), " "));
else
    x = as_cells(v, type);
    x = x{1};
end
end

function x = as_cells(v, type)
% A column of values as Excel should show them
if type == "yesno" && (isnumeric(v) || islogical(v))
    words = {'no'; 'yes'};
    x = words(1 + (v ~= 0));
elseif isnumeric(v)
    x = num2cell(v);
    x(isnan(v)) = {''};
else
    x = cellstr(fillmissing(string(v), "constant", ""));
    if type == "choice"
        number = str2double(x);
        x(~isnan(number)) = num2cell(number(~isnan(number)));       % 0, 1, 3: a number in Excel
    end
end
end
