function t = read_base_stations_rev1(app, file, opts)
%READ_BASE_STATIONS_REV1 Read and check the Excel file of base stations.
%   t = READ_BASE_STATIONS_REV1(app, file) reads the first sheet, which has
%   the columns Latitude, Longitude, Height_M, AZI, and ID (the layout of
%   Rand_Table_RSU_HIAK.xlsx), and returns a table, one row per sector:
%     latitude, longitude, height_m, azimuth_deg, id
%     area_code   1 urban, 2 suburban, 3 rural, from the height
%
%   Name-value option
%     area_height_m  heights of urban, suburban, and rural towers. Default
%                    [20 25 35], as the older script sets them. Any other
%                    height is an error, so no tower gets a guessed area.
%
%   Every value is checked; a blank, text, or out-of-range cell stops the
%   read and the error says which Excel rows.
%
%   Errors: agg:BaseStations.
%
%   Built-ins: readcell (readtable would turn text into NaN), cellfun with
%   its fast text options for the type check on mixed cells, ismember for
%   the area code.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app %#ok<INUSA> app keeps the shared call signature
    file (1, 1) string {mustBeFile}
    opts.area_height_m (1, 3) double {mustBePositive} = [20 25 35]
end
want = ["Latitude", "Longitude", "Height_M", "AZI", "ID"];
c = readcell(file, Sheet=1, Range="A1");
head = strings(1, size(c, 2));
is_text = cellfun(@(x) ischar(x) || isstring(x), c(1, :));
head(is_text) = strip(string(c(1, is_text)));
[found, col] = ismember(want, head);
if ~all(found)
    error("agg:BaseStations", "%s has no column %s.", file, strjoin(want(~found), ", "));
elseif size(c, 1) < 2
    error("agg:BaseStations", "%s has no towers.", file);
end
c = c(2:end, col);
is_number = cellfun("isclass", c, "double") & cellfun("prodofsize", c) == 1;       % readcell returns numbers as double
v = NaN(size(c));
v(is_number) = [c{is_number}];
stop_on(~all(isfinite(v), 2), "a blank or a cell that isn't a number");
t = array2table(v, VariableNames=["latitude", "longitude", "height_m", "azimuth_deg", "id"]);
stop_on(abs(t.latitude) > 90 | abs(t.longitude) > 180, "a latitude or longitude out of range");
stop_on(t.azimuth_deg < 0 | t.azimuth_deg > 360, "an azimuth outside 0 to 360");
stop_on(t.id < 1 | t.id > 1e6 | t.id ~= round(t.id), "an ID that isn't a whole number from 1 to 1,000,000");    % mc_draw_uniform_rev1 draws by ID
[~, first] = unique(t.id);
again = true(height(t), 1);
again(first) = false;
stop_on(again, "an ID used before");
% ASSUMPTION: a tower's height says what area it is in. The file has no area column
[known, t.area_code] = ismember(t.height_m, opts.area_height_m);
stop_on(~known, "a height that isn't " + strjoin(compose("%g", opts.area_height_m), ", ") + " m");

    function stop_on(bad, what)
        % Stop when any row is bad, and give the first Excel rows
        if any(bad)
            rows = find(bad, 5) + 1;                 % Excel row numbers, after the header
            error("agg:BaseStations", "%s: %d row(s) have %s. First Excel rows: %s.", file, nnz(bad), what, strjoin(string(rows), ", "));
        end
    end
end
