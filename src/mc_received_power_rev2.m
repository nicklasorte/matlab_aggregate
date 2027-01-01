function P = mc_received_power_rev2(app, S, key, step, iterations)
%MC_RECEIVED_POWER_REV2 Received power of every tower at every antenna, for given Monte Carlo iterations.
%   P = MC_RECEIVED_POWER_REV2(app, S, key, step, iterations) returns N
%   towers by J iterations by A antennas, in mW (per MHz for base
%   stations). S is from mc_site_tables_rev1.
%
%   Each tower and iteration draws one path loss percentage and one clutter
%   percentage, each uniform between the ends of S.draw_percent (row 1 for
%   the turnoff list, step 1, and row 2 for the checks, steps 2 and 3), or
%   between the first and last reliability when S doesn't have it, and
%   reads its loss from its own row by linear interpolation (not a spline,
%   which overshoots). Every antenna at the site shares the draws.
%     power (dBm) = S.fixed_dbm - path loss - clutter
%   Power is in double, because it can span more than 200 dB at one site.
%
%   The turnoff list and the aggregate check both get their power here.
%
%   Library: mc_draw_uniform_rev2. Built-ins: discretize for the table
%   interval of each draw. When every reliability is a whole number,
%   discretize runs once, on the whole percentages, and each draw looks its
%   interval up by its whole part. The numbers are the same, bit for bit.
%   interp1 was considered: it interpolates every row at the same points,
%   and here each row has its own.
%
%   Rev2 checks its inputs and gives the same results as
%   mc_received_power_rev1.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app
    S (1, 1) struct {must_be_site_tables_rev1(S, ["id", "reliability", "fixed_dbm", "loss_db", "clutter_db"])}
    key (1, 1) struct {must_be_draw_key_rev1}
    step (1, 1) double {mustBeMember(step, 1:3)}
    iterations (1, :) double {mustBeInteger, mustBePositive}
end
% RANDOM: one path loss percentage and one clutter percentage for each tower and iteration,
% independent of each other and of the other towers. Every antenna at the site shares them
ends = draw_ends_rev1(S, step);
loss = look_up(S.loss_db, S.reliability, ends, mc_draw_uniform_rev2(app, key, step, 1, iterations, S.id));
loss = loss + look_up(S.clutter_db, S.reliability, ends, mc_draw_uniform_rev2(app, key, step, 2, iterations, S.id));
[n, p] = size(S.fixed_dbm);
% EQ: power (mW) = 10^((fixed_dbm - path loss - clutter)/10), with fixed_dbm = EIRP + tower gain +
% receive gain, in dBm for handsets and dBm/MHz for base stations
P = 10.^((reshape(S.fixed_dbm, n, 1, p) - loss)/10);
end

function x = look_up(table_db, reliability, ends, u)
% The table's value at each draw u (N towers by J iterations), for every
% antenna: N by J by A. table_db is K reliabilities by N towers by A
[k, n, p] = size(table_db);
tower = k*((0:n - 1).' + n*reshape(0:p - 1, 1, 1, p));                  % table values before each tower's own
if k == 1
    x = repmat(reshape(table_db, n, 1, p), 1, width(u));
    return
end
u = min(ends(1) + (ends(2) - ends(1))*u, ends(2));      % now a percentage
if all(reliability == round(reliability))
    part = floor(u);                           % between the same two whole numbers as the percentage
    left = max(discretize((1:reliability(end)).', reliability), 1);     % NaN under the first reliability: no draw is there
else
    part = discretize(u, reliability);
    left = (1:k - 1).';
end
low = reliability(left);
gap = reliability(left + 1) - low;
w = (u - reshape(low(part), size(u)))./reshape(gap(part), size(u));     % weight of the value to the right
clear u                                        % as large as the power: a worker's memory matters
at = reshape(left(part), size(w)) + tower;     % linear index of the value to the left
% EQ: loss (dB) = (1 - w)*left + w*right, linear in dB between the two nearest percentages of the table
x = (1 - w).*reshape(table_db(at), size(at)) + w.*reshape(table_db(at + 1), size(at));
end
