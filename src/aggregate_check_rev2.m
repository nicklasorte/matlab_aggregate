function C = aggregate_check_rev2(app, S, key, R, off, varargin)
%AGGREGATE_CHECK_REV2 Does the site meet its limit with each turnoff list?
%   C = AGGREGATE_CHECK_REV2(app, S, key, R, off) runs Monte Carlo step 2,
%   with its own draws, over every tower still on, inside or outside the
%   distance. off is N towers by D lists (aggregate_turnoff_list_rev2).
%   C is a struct:
%     level_dbm  D by A antennas by Q criteria: the percentile of the
%                aggregate, -Inf when every tower is off
%     pass       D-by-1: true when every antenna and criterion is at or
%                under its limit plus margin
%     agg_dbm    mc_size by D by A: the aggregate of each iteration
%   R holds the run values: mc_size, percentile and limit_dbm (one or two
%   criteria), and margin. A margin above 0 relaxes the test.
%
%   Name-value options are those of mc_run_step_rev2, and change no result.
%   With a folder, the file name holds a hash of the lists, so a chunk is
%   never used with another list.
%
%   Errors: agg:Part2 (an aggregate that isn't a number).
%
%   Library: mc_run_step_rev2, stable_hash_rev1 (matlab_single_entry).
%   Built-ins: prctile.
%
%   Rev2 checks its inputs and gives the same results as
%   aggregate_check_rev1.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app                                                                % not checked
    S (1, 1) struct {must_be_site_tables_rev1}
    key (1, 1) struct {must_be_draw_key_rev1}
    R (1, 1) struct {must_be_run_values_rev1(R, ["mc_size", "limit_dbm", "percentile", "margin"])}
    off {mustBeNumericOrLogical, mustBeMatrix, mustBeMember(off, [0 1]), mustHaveRows(off, S)}    % not converted: its hash names the chunk files
end
arguments (Repeating)
    varargin                                                           % mc_run_step_rev2 checks them
end
[num_d, p, num_q] = deal(size(off, 2), size(S.dist_km, 2), numel(R.limit_dbm));
C.agg_dbm = mc_run_step_rev2(app, S, key, 2, R.mc_size, @mc_aggregate_power_rev2, {off}, varargin{:}, ...
    name="aggcheck_" + stable_hash_rev1(off));
C.level_dbm = zeros(num_d, p, num_q);
for q = 1:num_q
    % OUTPUT: the percentile, over the iterations, of the power sum. prctile interpolates between two iterations
    C.level_dbm(:, :, q) = reshape(prctile(C.agg_dbm, R.percentile(q), 1), num_d, p);
end
if any(isnan(C.level_dbm), "all")
    error("agg:Part2", "An aggregate isn't a number.");
end
% EQ: pass when level (dBm) <= limit (dBm) + margin (dB), at every antenna and criterion
C.pass = all(C.level_dbm <= reshape(R.limit_dbm, 1, 1, num_q) + R.margin, [2 3]);
end

% ------------------------------------------------------------------------
function mustHaveRows(off, S)
if size(off, 1) ~= size(S.dist_km, 1)
    error("agg:Towers", "The list has %d rows, and the site has %d towers.", size(off, 1), size(S.dist_km, 1));
end
end
