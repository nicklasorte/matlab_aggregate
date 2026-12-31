function must_have_columns_rev1(t, names)
%MUST_HAVE_COLUMNS_REV1 Argument check: a table has every column that the function reads.
%   MUST_HAVE_COLUMNS_REV1(t, names) stops when t isn't a table, or doesn't
%   have a column of names. The error lists the missing ones. Other columns
%   are allowed, and so is a table with no rows.
%
%   Error: agg:Input.
%
%   DRAFT//PRE-DECISIONAL.
if ~istable(t)
    error("agg:Input", "Value must be a table. It is a %s.", class(t));
end
lost = names(~ismember(names, string(t.Properties.VariableNames)));
if ~isempty(lost)
    error("agg:Input", "The table has no column %s.", strjoin(lost, ", "));
end
end
