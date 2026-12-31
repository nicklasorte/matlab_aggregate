function agg_dbm = mc_aggregate_power_rev1(app, P, S, off)
%MC_AGGREGATE_POWER_REV1 Aggregate power of every tower still on, for each turnoff list.
%   agg_dbm = MC_AGGREGATE_POWER_REV1(app, P, S, off) returns J iterations
%   by D lists by A antennas, in dBm. P is from mc_received_power_rev1. off
%   is N-by-D: true where the list turns the tower off. It is -Inf when no
%   tower is on.
%
%   Built-ins: cumsum. See mc_turnoff_count_rev1 for why sum isn't used.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app %#ok<INUSA> app keeps the shared call signature
    P (:, :, :) double
    S (1, 1) struct %#ok<INUSA> mc_run_step_rev1 passes it to every statistic
    off (:, :) logical {must_match_rows_rev1(off, P)}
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
