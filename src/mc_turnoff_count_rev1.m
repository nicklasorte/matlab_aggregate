function need = mc_turnoff_count_rev1(app, P, S, order, distance_km, limit_dbm)
%MC_TURNOFF_COUNT_REV1 How many towers each iteration needs off, at each distance.
%   need = MC_TURNOFF_COUNT_REV1(app, P, S, order, distance_km, limit_dbm)
%   returns J iterations by D distances by A antennas by Q limits. P is
%   from mc_received_power_rev1, and order from mc_turnoff_order_rev1.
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
%   DRAFT//PRE-DECISIONAL.

arguments
    app %#ok<INUSA> app keeps the shared call signature
    P (:, :, :) double
    S (1, 1) struct {must_have_fields_rev1(S, "dist_km")}
    order (:, :) double {must_match_rows_rev1(order, P)}
    distance_km (:, 1) double {mustBeNonnegative}
    limit_dbm (1, :) double {mustBeNonNan}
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
