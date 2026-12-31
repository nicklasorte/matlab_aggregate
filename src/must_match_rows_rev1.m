function must_match_rows_rev1(x, y)
%MUST_MATCH_ROWS_REV1 Argument check: x has one row for each transmitter of y.
%   MUST_MATCH_ROWS_REV1(x, y) stops when x and y have different numbers of
%   rows. y is an array, or the struct S of mc_site_tables_rev1, whose
%   dist_km has one row for each transmitter. MATLAB takes a list that is too
%   short without an error, and leaves out the last transmitters.
%
%   Error: agg:Input.
%
%   DRAFT//PRE-DECISIONAL.
if isstruct(y)
    y = y.dist_km;
end
if size(x, 1) ~= size(y, 1)
    error("agg:Input", "Value must have one row for each of the %d transmitters. It has %d.", size(y, 1), size(x, 1));
end
end
