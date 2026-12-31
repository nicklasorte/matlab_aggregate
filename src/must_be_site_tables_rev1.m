function must_be_site_tables_rev1(S, need)
%MUST_BE_SITE_TABLES_REV1 Validator: S has the site tables that the Monte Carlo core reads.
%   MUST_BE_SITE_TABLES_REV1(S) stops when S (mc_site_tables_rev1) lacks a
%   table, when the sizes don't agree, or when a value isn't finite. A path
%   loss that isn't a number would count as a tower with no power over the
%   limit, so the turnoff list would come out short with no error.
%   MUST_BE_SITE_TABLES_REV1(S, need) checks only the tables in need, for a
%   function that doesn't read them all. need has to hold fixed_dbm and
%   reliability, which set the sizes. The tables:
%     id           N-by-1 whole numbers, 1 or more
%     reliability  K-by-1, rising (percent)
%     fixed_dbm    N-by-A (dBm), dist_km N-by-A (km, 0 or more)
%     loss_db, clutter_db   K-by-N-by-A (dB)
%
%   For an arguments block. Errors: agg:SiteTables.
%
%   DRAFT//PRE-DECISIONAL.

all_tables = ["id", "reliability", "fixed_dbm", "dist_km", "loss_db", "clutter_db"];
if nargin < 2
    need = all_tables;
end
lost = need(~isfield(S, need));
if ~isempty(lost)
    error("agg:SiteTables", "The site struct has no %s.", strjoin(lost, ", "));
end
for name = need
    x = S.(name);
    if ~isnumeric(x) || ~isreal(x) || ~all(isfinite(x), "all")
        error("agg:SiteTables", "%s holds a value that isn't a finite real number.", name);
    end
end
[n, a] = size(S.fixed_dbm);
k = numel(S.reliability);
if n == 0 || a == 0 || k == 0
    error("agg:SiteTables", "The site needs a tower, an antenna, and a reliability. It has %d, %d, and %d.", n, a, k);
end
sizes = {[n 1 1], [k 1 1], [n a 1], [n a 1], [k n a], [k n a]};       % in the order of all_tables
for name = need
    if ~isequal(size(S.(name), 1:3), sizes{all_tables == name})
        error("agg:SiteTables", "The size of %s doesn't go with %d towers, %d antennas, and %d reliabilities.", name, n, a, k);
    end
end
if any(diff(S.reliability) <= 0)
    error("agg:SiteTables", "The reliabilities must rise.");
elseif any(need == "id") && any(S.id < 1 | S.id ~= round(S.id))
    error("agg:SiteTables", "Tower IDs must be whole numbers, 1 or more.");
elseif any(need == "dist_km") && any(S.dist_km < 0, "all")
    error("agg:SiteTables", "Distances must be 0 km or more.");
end
end
