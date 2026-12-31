function agg_dbm = mc_aggregate_power_rev2(app, P, S, off)
%MC_AGGREGATE_POWER_REV2 Aggregate power of every tower still on, for each turnoff list.
%   agg_dbm = MC_AGGREGATE_POWER_REV2(app, P, S, off) returns J iterations
%   by D lists by A antennas, in dBm. P is from mc_received_power_rev2. off
%   is N-by-D: true where the list turns the tower off. It is -Inf when no
%   tower is on.
%
%   Built-ins: cumsum. See mc_turnoff_count_rev2 for why sum isn't used.
%
%   Rev2 checks its inputs and gives the same results as
%   mc_aggregate_power_rev1. With a list that has fewer rows
%   than there are towers, rev1 leaves out the last towers and gives no error.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app %#ok<INUSA> app keeps the shared call signature
    P (:, :, :) double {mustBeNonNan}                                  % mW
    S (1, 1) struct %#ok<INUSA> mc_run_step_rev2 passes it to every statistic
    off (:, :) logical {mustHaveRows(off, P)}
end
agg_dbm = -Inf(size(P, 2), size(off, 2), size(P, 3));
for d = 1:size(off, 2)
    on = ~off(:, d);
    if any(on)
        for a = 1:size(P, 3)
            total = cumsum(P(on, :, a), 1);
            % EQ: aggregate (dBm) = 10*log10(sum of the powers in mW of the towers that are on)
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
