function need = mc_turnoff_count_rev2(app, P, S, order, distance_km, limit_dbm)
%MC_TURNOFF_COUNT_REV2 How many towers each iteration needs off, at each distance.
%   need = MC_TURNOFF_COUNT_REV2(app, P, S, order, distance_km, limit_dbm)
%   returns J iterations by D distances by A antennas by Q limits. P is
%   from mc_received_power_rev2, and order from mc_turnoff_order_rev2.
%
%   Only the towers inside a distance count. need is the smallest number to
%   turn off, strongest first, that leaves the rest at or under the limit.
%   Towers are added up from the weakest: the running total is over the
%   limit exactly as many times as there are towers to turn off. Adding from
%   the weakest keeps the small powers exact.
%
%   Built-ins: cumsum. sum isn't used, because in R2025b its last bits depend
%   on the size of the matrix and the number of threads.
%
%   Rev2 checks its inputs and gives the same results as
%   mc_turnoff_count_rev1. With a power, distance, or limit
%   that isn't a number, rev1 counts too few towers and gives no error.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app %#ok<INUSA> app keeps the shared call signature
    P (:, :, :) double {mustBeNonNan}                                  % mW
    S (1, 1) struct
    order (:, :) double {mustOrderTowers(order, S, P)}
    distance_km (:, 1) double {mustBeNonNan, mustBeNonnegative}        % km
    limit_dbm (1, :) double {mustBeNonNan}                             % dBm
end
limit_mw = 10.^(limit_dbm/10);
need = zeros(size(P, 2), numel(distance_km), size(order, 2), numel(limit_mw));
for a = 1:size(order, 2)
    weakest_first = flip(order(:, a));
    away_km = S.dist_km(weakest_first, a);
    for d = 1:numel(distance_km)
        total = cumsum(P(weakest_first(away_km <= distance_km(d)), :, a), 1);
        for q = 1:numel(limit_mw)
            % EQ: need = number of running sums (mW), weakest tower first, that are over the limit
            need(:, d, a, q) = sum(total > limit_mw(q), 1);      % whole numbers: sum is exact
        end
    end
end
end

% ------------------------------------------------------------------------
function mustOrderTowers(order, S, P)
n = size(P, 1);
if ~isfield(S, "dist_km") || size(S.dist_km, 1) ~= n || size(S.dist_km, 2) < size(order, 2) || size(P, 3) < size(order, 2)
    error("agg:Towers", "P, order, and S.dist_km don't have the same towers and antennas.");
elseif any(isnan(S.dist_km), "all")
    error("agg:Towers", "A distance in S.dist_km isn't a number.");
elseif ~isequal(sort(order, 1), repmat((1:n).', 1, size(order, 2)))
    error("agg:Towers", "Each column of order must hold every tower, 1 to %d, once.", n);
end
end
