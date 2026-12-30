function out = agg_test_xlsx_cell_rev1(action, file, sheet, ref, value)
%AGG_TEST_XLSX_CELL_REV1 Read a cell's number format in a workbook, or store an Excel time in it, for the tests.
%   id = AGG_TEST_XLSX_CELL_REV1("format", file, sheet, ref) returns the
%   number format ID of cell ref ("B5") on sheet: 0 is General, 49 is Text,
%   and 21 is h:mm:ss.
%   AGG_TEST_XLSX_CELL_REV1("time", file, sheet, ref, value) rewrites the
%   cell as Excel does when someone types 0:10:30 in a General cell: the
%   number value (a fraction of a day) with the format h:mm:ss.
%
%   Built-ins: unzip, zip, regexprep. writecell can't write a time of day:
%   it writes a duration as text (checked in R2025b).
%
%   DRAFT//PRE-DECISIONAL.

arguments
    action (1, 1) string {mustBeMember(action, ["format", "time"])}
    file (1, 1) string {mustBeFile}
    sheet (1, 1) string
    ref (1, 1) string
    value (1, 1) double = NaN
end
folder = string(tempname);
unzip(file, folder);
done = onCleanup(@() rmdir(folder, "s"));
book = fileread(fullfile(folder, "xl", "workbook.xml"));
rels = fileread(fullfile(folder, "xl", "_rels", "workbook.xml.rels"));
id = string(regexp(book, "<sheet\s[^>]*name=""" + sheet + """[^>]*r:id=""([^""]*)""", "tokens", "once"));
assert(isscalar(id), "No sheet %s.", sheet);
target = string(regexp(rels, "<Relationship\s[^>]*Id=""" + id + """[^>]*Target=""([^""]*)""", "tokens", "once"));
if isempty(target)
    target = string(regexp(rels, "<Relationship\s[^>]*Target=""([^""]*)""[^>]*Id=""" + id + """", "tokens", "once"));
end
part = fullfile(folder, "xl", target);
styles_file = fullfile(folder, "xl", "styles.xml");
xml = fileread(part);
styles = fileread(styles_file);
cell_tag = string(regexp(xml, "<c r=""" + ref + """[^>]*>", "match", "once"));
assert(cell_tag ~= "", "No cell %s on %s.", ref, sheet);
xfs = string(regexp(extractBetween(string(styles), "<cellXfs", "</cellXfs>"), "<xf\s[^>]*>", "match"));
switch action
    case "format"
        s = str2double(regexp(cell_tag, "\ss=""(\d+)""", "tokens", "once"));
        out = str2double(regexp(xfs(s + 1), "numFmtId=""(\d+)""", "tokens", "once"));
    case "time"
        new_xf = "<xf numFmtId=""21"" fontId=""0"" fillId=""0"" borderId=""0"" xfId=""0"" applyNumberFormat=""true""/>";
        [styles, n] = replace_once(styles, "(<cellXfs count="")\d+(""[^>]*>.*?)(</cellXfs>)", "$1" + (numel(xfs) + 1) + "$2" + new_xf + "$3");
        assert(n == 1, "styles.xml has no cellXfs.");
        [xml, n] = replace_once(xml, "<c r=""" + ref + """[^>]*>.*?</c>", ...
            "<c r=""" + ref + """ s=""" + numel(xfs) + """><v>" + compose("%.17g", value) + "</v></c>");
        assert(n == 1, "Cell %s wasn't replaced.", ref);
        put(styles_file, styles);
        put(part, xml);
        d = dir(folder);
        names = setdiff(string({d.name}), [".", ".."]);
        zip(file + ".zip", cellstr(names), folder);
        movefile(file + ".zip", file, "f");
        out = file;
end
end

function [text, n] = replace_once(text, pattern, with)
n = numel(regexp(text, pattern, "match"));
text = regexprep(text, pattern, with, "once");
end

function put(file, text)
id = fopen(file, "w", "n", "UTF-8");
fwrite(id, unicode2native(char(text), "UTF-8"));
fclose(id);
end
