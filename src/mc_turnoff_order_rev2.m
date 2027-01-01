function order = mc_turnoff_order_rev2(app, S)
%MC_TURNOFF_ORDER_REV2 The order towers are turned off in, for each antenna.
%   order = MC_TURNOFF_ORDER_REV2(app, S) returns N-by-A: each column lists
%   the rows of S, strongest median received power first, receive gain
%   included. Ties go to the lower tower ID (S is sorted by ID).
%   The median power uses path loss and clutter at 50%, by linear
%   interpolation, or the nearest end of the turnoff list's percentages when 50% isn't
%   inside them.
%
%   With one pointing, the old near-optimal loop (near_opt_sort_idx_man_azi_rev6)
%   also turns off the strongest tower left each time, so tf_opt 0 and 1 give
%   this same order.
%
%   Built-ins: interp1, sort (it keeps the order of equal values).
%
%   Rev2 checks its inputs and gives the same results as
%   mc_turnoff_order_rev1.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app %#ok<INUSA> app keeps the shared call signature
    S (1, 1) struct {must_be_site_tables_rev1(S, ["reliability", "fixed_dbm", "loss_db", "clutter_db"])}
end
[n, p] = size(S.fixed_dbm);
loss = S.loss_db + S.clutter_db;
if numel(S.reliability) > 1
    % ASSUMPTION: towers are ranked by their power at 50% path loss and 50% clutter, so the order doesn't
    % change from one iteration to the next
    ends = draw_ends_rev1(S, 1);
    middle = min(max(50, ends(1)), ends(2));
    loss = interp1(S.reliability, loss(:, :), middle);
end
% EQ: median power (dBm) = fixed_dbm - path loss at 50% - clutter at 50%
[~, order] = sort(S.fixed_dbm - reshape(loss, n, p), 1, "descend");
end
