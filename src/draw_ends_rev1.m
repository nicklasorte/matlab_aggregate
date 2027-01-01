function ends = draw_ends_rev1(S, step)
%DRAW_ENDS_REV1 The lowest and highest ITM percentage that a Monte Carlo step draws.
%   ends = DRAW_ENDS_REV1(S, step) returns [low high], in percent. Step 1, the
%   turnoff list, uses row 1 of S.draw_percent (move_list_reliability). Steps
%   2 and 3, the checks, use row 2 (agg_check_reliability). Without
%   S.draw_percent, it's the whole reliability list. [50 50] draws 50%
%   every time.
%
%   The meaning is the one of subchunk_agg_check_maxazi_rev15
%   (General_Movelist): reliability is the list that path loss is computed
%   for, and the draws fall between min and max of the other two.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    S (1, 1) struct
    step (1, 1) double {mustBeMember(step, 1:3)}
end
ends = S.reliability([1 end]);
if isfield(S, "draw_percent")
    ends = S.draw_percent(min(step, 2), :);
end
if numel(ends) ~= 2 || ~all(isfinite(ends)) || ends(1) > ends(2) || ends(1) < S.reliability(1) || ends(2) > S.reliability(end)
    error("agg:SiteTables", "The percentages to draw must rise, inside the reliability list.");
end
ends = reshape(ends, 1, 2);
end
