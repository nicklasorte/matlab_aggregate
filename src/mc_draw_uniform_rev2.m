function u = mc_draw_uniform_rev2(app, key, step, variable, iterations, id)
%MC_DRAW_UNIFORM_REV2 The random numbers of given towers and iterations, 0 to 1.
%   u = MC_DRAW_UNIFORM_REV2(app, key, step, variable, iterations, id)
%   returns one row per tower ID and one column per iteration.
%   Iteration k is substream k, and tower n takes the nth number in it. So a
%   tower's draw doesn't depend on which other towers or iterations are
%   asked for, or in what order.
%
%   Inputs
%     key         one element of mc_draw_key_rev2 (seed and stream_base)
%     step        1 turnoff list, 2 aggregate check, 3 reserved
%     variable    1 path loss, 2 clutter, 3 and 4 reserved (EIRP)
%     iterations  whole numbers, 1 or more
%     id          tower IDs, column 5 of sim_array_list_bs: whole numbers
%                 from 1 to 1,000,000, because each iteration draws up to
%                 the largest ID
%
%   This is the only Part 2 function that draws random numbers.
%
%   Errors: agg:Draw.
%
%   Built-ins: RandStream.create with philox4x32_10, which jumps to any
%   substream at no cost. mrg32k3a would also work and takes twice as long.
%
%   Rev2 checks its inputs and gives the same results as
%   mc_draw_uniform_rev1.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app %#ok<INUSA> app keeps the shared call signature
    key (1, 1) struct {must_be_draw_key_rev1}
    step (1, 1) double {mustBeMember(step, 1:3)}
    variable (1, 1) double {mustBeMember(variable, 1:4)}
    iterations (1, :) double {mustBeFinite}
    id (:, 1) double {mustBeFinite}
end
top = 1e6;
if isempty(id) || any(id < 1 | id > top | id ~= round(id))
    error("agg:Draw", "Tower IDs must be whole numbers from 1 to %d.", top);
elseif any(iterations < 1 | iterations ~= round(iterations))
    error("agg:Draw", "Iterations must be whole numbers, 1 or more.");
end
% RANDOM: uniform from 0 to 1. The stream sets the site, step, and variable, the substream
% the iteration, and the place in the substream the tower ID
s = RandStream.create("philox4x32_10", NumStreams=2^36, StreamIndices=key.stream_base + 4*(step - 1) + variable, Seed=key.seed);
last = max(id);
u = zeros(numel(id), numel(iterations));
for j = 1:numel(iterations)                   % a stream is set to one substream at a time
    s.Substream = iterations(j);
    % Don't draw only the towers asked for: a tower's number is the one at its ID, and saved results depend on it
    x = rand(s, last, 1);
    u(:, j) = x(id);
end
end
