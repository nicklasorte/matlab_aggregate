function agg_dbm = mc_tier_power_rev2(app, P, S, factor)
%MC_TIER_POWER_REV2 Aggregate power of every tower at its new EIRP, for each mitigation list.
%   agg_dbm = MC_TIER_POWER_REV2(app, P, S, factor) returns J iterations by
%   D lists by A antennas, in dBm. P is from mc_received_power_rev2. factor
%   is N towers by D lists: the power factor of each tower, 1 for no
%   change, 10^(-dB/10) for a reduction, and 0 for off. It is -Inf when
%   every tower is off.
%
%   With factors of 0 and 1 only, the result equals
%   mc_aggregate_power_rev2's to the last bit: the towers that are on are
%   added in the same order.
%
%   Part 3 checks its lists with this, and names the chunk files by a hash
%   of factor. aggregate_check_rev2 names them by the towers that are off,
%   so two lists with other reductions would share a file (RT-112).
%
%   Built-ins: cumsum. See mc_turnoff_count_rev2 for why sum isn't used.
%
%   Rev2 checks its inputs and gives the same results as
%   mc_tier_power_rev1. With a list that has fewer rows
%   than there are towers, rev1 leaves out the last towers and gives no error.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app %#ok<INUSA> app keeps the shared call signature
    P (:, :, :) double {mustBeNonNan}                                  % mW
    S (1, 1) struct %#ok<INUSA> mc_run_step_rev2 passes it to every statistic
    factor (:, :) double {mustBeInRange(factor, 0, 1), mustHaveRows(factor, P)}
end
agg_dbm = -Inf(size(P, 2), size(factor, 2), size(P, 3));
for d = 1:size(factor, 2)
    on = factor(:, d) > 0;
    if any(on)
        for a = 1:size(P, 3)
            total = cumsum(factor(on, d).*P(on, :, a), 1);
            % EQ: aggregate (dBm) = 10*log10(sum of factor*power in mW)
            agg_dbm(:, d, a) = 10*log10(total(end, :));
        end
    end
end
end

% ------------------------------------------------------------------------
function mustHaveRows(x, P)
if size(x, 1) ~= size(P, 1)
    error("agg:Towers", "The list has %d rows, and there are %d towers.", size(x, 1), size(P, 1));
end
end
