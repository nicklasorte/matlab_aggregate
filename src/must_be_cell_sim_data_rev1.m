function must_be_cell_sim_data_rev1(c, names)
%MUST_BE_CELL_SIM_DATA_REV1 Argument check: a cell array with a header row, one row or more for the sites, and the columns that the function reads.
%   MUST_BE_CELL_SIM_DATA_REV1(c) checks that c is a cell matrix with two
%   rows or more, that every cell of the first row is text, and that no
%   name in it repeats. A repeated name would make a lookup return two
%   columns, or the wrong one.
%   MUST_BE_CELL_SIM_DATA_REV1(c, names) also checks that the header has
%   every one of names.
%
%   Error: agg:Input.
%
%   DRAFT//PRE-DECISIONAL.
if ~iscell(c) || ~ismatrix(c) || size(c, 1) < 2 || size(c, 2) < 1
    error("agg:Input", "cell_sim_data must be a cell array with a header row and one site or more. It is a %s %s.", ...
        strjoin(string(size(c)), "-by-"), class(c));
end
is_text = cellfun(@(x) ischar(x) || (isstring(x) && isscalar(x)), c(1, :));
if ~all(is_text)
    error("agg:Input", "The first row of cell_sim_data must hold the column names. Column %d has no text.", find(~is_text, 1));
end
header = string(c(1, :));
if numel(unique(header)) < numel(header)
    [~, first] = unique(header, "stable");
    error("agg:Input", "cell_sim_data has a column twice: %s.", strjoin(unique(header(setdiff(1:numel(header), first))), ", "));
end
if nargin > 1
    lost = names(~ismember(names, header));
    if ~isempty(lost)
        error("agg:Input", "cell_sim_data has no column %s.", strjoin(lost, ", "));
    end
end
end
