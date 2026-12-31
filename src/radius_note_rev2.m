function note = radius_note_rev2(zone_km, radius_km, tx_source, ue_grid_km)
%RADIUS_NOTE_REV2 What to run next when a site's zone comes too close to the search radius.
%   note = RADIUS_NOTE_REV2(zone_km, radius_km, tx_source, ue_grid_km)
%   returns one sentence when the zone is more than 90% of the search radius
%   (2026-12-29), or when there is none inside it (NaN), and an empty
%   string array otherwise. The sentence names the radius to run next, twice
%   this one, when the workbook and the handset grid can take it. ue_grid_km
%   is used for handsets only.
%
%   Why. The aggregate at a distance is the transmitters between that
%   distance and the search radius. When the zone is near the radius, few are
%   left in the sum, and the zone comes out short.
%
%   No note isn't proof that the radius is large enough. High ground past
%   the radius can still see the site: one stress case went from 110 km at a
%   128 km radius, 86% of it, to 123 km at 256 km (RT-241). To check a final
%   number, run the site once at twice the radius.
%
%   Rev2 checks its inputs and gives the same results as
%   radius_note_rev1. Rev1 takes a misspelled tx_source
%   and reads it as towers or handsets.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    zone_km (1, 1) double {mustBeNonnegativeOrNan}                     % km. NaN: no zone inside the radius
    radius_km (1, 1) double {mustBePositive, mustBeFinite}             % km
    tx_source (1, 1) string {mustBeMember(tx_source, ["base_stations", "ue_grid", "ue_per_sector"])}      % the choices of aggregate_input_columns_rev1
    ue_grid_km (1, 1) double {mustBePositiveOrNan} = NaN               % km. NaN: not known
end
note = strings(0, 1);
% ASSUMPTION: a zone up to 90% of the search radius is far enough from it. The help says when that fails
if zone_km <= 0.9*radius_km
    return
end
handsets = startsWith(tx_source, "ue_");
name = "sim_radius_km";
who = "towers";
if handsets
    name = "ue_sim_radius_km";
    who = "handsets";
end
what = sprintf("the zone is more than 90%% of the %g km radius, so %s past the radius could make it longer", radius_km, who);
if isnan(zone_km)
    what = sprintf("there is no zone inside the %g km radius", radius_km);
end
largest_km = 2048;                                 % the most that aggregate_input_columns_rev1 takes. Not read from there: this file is in Part 2's code hash
next_km = 2*radius_km;
next = sprintf("Run again with %s = %g, until the zone stops moving", name, next_km);
if next_km > largest_km
    next = sprintf("The workbook takes %g km at most, so the zone may be too short", largest_km);
elseif tx_source == "ue_grid" && pi*(next_km/ue_grid_km)^2 > 1e6      % part0_ue_grid_rev1 stops there
    next = sprintf("Run again with twice the radius, and with ue_grid_km larger than %.3g, because the grid takes 1,000,000 handsets at most", ...
        next_km*sqrt(pi/1e6));
end
note = string(what) + ". " + next;
end

% ------------------------------------------------------------------------
function mustBeNonnegativeOrNan(x)
mustBeNonnegative(x(~isnan(x)))
end

function mustBePositiveOrNan(x)
mustBePositive(x(~isnan(x)))
end
