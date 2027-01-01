function key = pathloss_library_key_rev1(app, towers, rx, settings)
%PATHLOSS_LIBRARY_KEY_REV1 The name that one path loss calculation has in the library.
%   Two runs share path loss only when this key is the same. It covers what
%   sets the loss: the towers, the receive points, and the ITM settings. It
%   leaves out the protection level, the tower power, and the site's label,
%   because none of them changes the loss.
%
%   Inputs:
%     towers    Part 0's sim_array_list_bs, N-by-3 or wider: latitude (deg), longitude (deg), height (m),
%               and the area code in column 9
%     rx        receive points, A-by-3 or wider: latitude (deg), longitude (deg), height (m)
%     settings  struct: FreqMHz (MHz), reliability (percent of time), confidence (percent),
%               Tpol (0 or 1), tf_clutter (0, 1, or 3)
%
%   Output:
%     key       16 hex digits (string)
%
%   Limits:  the key doesn't cover the code or the terrain tiles. Part 1 checks the code itself, with its
%            own digest, before it uses a file.
%
%   See also pathloss_library_copy_rev1, stable_hash_rev1

arguments
    app %#ok<INUSA> app keeps the shared call signature
    towers (:, :) double {mustBeReal, mustHaveAtLeastColumns(towers, 3)}
    rx (:, :) double {mustBeReal, mustBeNonempty, mustHaveAtLeastColumns(rx, 3), mustBeFinite}
    settings (1, 1) struct {must_have_fields_rev1(settings, ["FreqMHz", "reliability", "confidence", "Tpol", "tf_clutter"])}
end
% The order of the towers counts: a path loss file has one row for each tower, in this order
parts = {towers(:, 1:3), rx(:, 1:3), double(settings.FreqMHz), double(settings.reliability(:)), ...
    double(settings.confidence), double(settings.Tpol), double(settings.tf_clutter)};
% BRANCH: tf_clutter 3 gives clutter to urban and suburban towers only, so the area code changes the loss
if settings.tf_clutter == 3
    mustHaveAtLeastColumns(towers, 9)
    parts{end + 1} = towers(:, 9);
end
key = string(stable_hash_rev1(parts));
end

function mustHaveAtLeastColumns(x, n)
% Validator: x is a matrix with n columns or more
if ~ismatrix(x) || width(x) < n
    error("agg:Library", "The value needs %d columns or more. Its size is %s.", n, strjoin(string(size(x)), " by "));
end
end
