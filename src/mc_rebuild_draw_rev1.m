function r = mc_rebuild_draw_rev1(app, S, key, step, id, iteration)
%MC_REBUILD_DRAW_REV1 What one tower drew in one iteration, for checking by hand.
%   r = MC_REBUILD_DRAW_REV1(app, S, key, step, id, iteration) returns a
%   struct for tower id: loss_percent and clutter_percent (the draws, as
%   reliabilities), and for each antenna loss_db, clutter_db, and
%   received_dbm. step is 1 for the turnoff list and 2 for the aggregate
%   check. received_dbm comes from the core, so it is the value the run
%   used. S is from mc_site_tables_rev1, and key from mc_draw_key_rev2, with
%   the base_seed and draw_rev in the result's record and the set of draws.
%
%   Errors: agg:Draw (no such tower at the site).
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app
    S (1, 1) struct {must_have_fields_rev1(S, ["id", "reliability", "dist_km", "fixed_dbm", "loss_db", "clutter_db"])}
    key (1, 1) struct {must_have_fields_rev1(key, ["seed", "stream_base"])}
    step (1, 1) double {mustBeMember(step, 1:3)}      % 1 turnoff list, 2 aggregate check, 3 fresh draws
    id (1, 1) double
    iteration (1, 1) double
end
k = find(S.id == id);
if isempty(k)
    error("agg:Draw", "Tower %g isn't at this site.", id);
end
one = struct(id=id, reliability=S.reliability, dist_km=S.dist_km(k, :), fixed_dbm=S.fixed_dbm(k, :), ...
    loss_db=S.loss_db(:, k, :), clutter_db=S.clutter_db(:, k, :));
ends = draw_ends_rev1(S, step);
if isfield(S, "draw_percent")
    one.draw_percent = S.draw_percent;
end
percent = @(variable) ends(1) + (ends(2) - ends(1))* ...
    mc_draw_uniform_rev2(app, key, step, variable, iteration, id);
r.loss_percent = percent(1);
r.clutter_percent = percent(2);
r.loss_db = at(one.loss_db, r.loss_percent);
r.clutter_db = at(one.clutter_db, r.clutter_percent);
r.received_dbm = reshape(10*log10(mc_received_power_rev2(app, one, key, step, iteration)), 1, []);

    function x = at(table_db, q)
        % The table (dB) at percentage q, for each antenna
        x = reshape(table_db, numel(S.reliability), []);
        if height(x) > 1
            x = interp1(S.reliability, x, q);
        end
    end
end
