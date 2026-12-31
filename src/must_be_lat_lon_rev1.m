function must_be_lat_lon_rev1(p)
%MUST_BE_LAT_LON_REV1 Argument check: the first two columns are latitude and longitude, in degrees.
%   MUST_BE_LAT_LON_REV1(p) stops when a latitude is outside -90 to 90, or a
%   longitude outside -180 to 180, the ranges of the workbook
%   (aggregate_input_columns_rev1). It finds many swapped pairs. It lets NaN
%   and an array with no rows pass: the functions have their own rules for them.
%
%   Error: agg:Input.
%
%   DRAFT//PRE-DECISIONAL.
if size(p, 1) == 0
    return
end
if size(p, 2) < 2
    error("agg:Input", "Value needs latitude and longitude, in that order. It has %d column(s).", size(p, 2));
end
bad = find(abs(p(:, 1)) > 90 | abs(p(:, 2)) > 180, 1);
if ~isempty(bad)
    error("agg:Input", "Row %d (%g, %g) isn't a latitude and a longitude in degrees. Are they swapped?", bad, p(bad, 1), p(bad, 2));
end
end
