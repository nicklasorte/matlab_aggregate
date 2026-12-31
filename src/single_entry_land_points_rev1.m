function bs = single_entry_land_points_rev1(app, bs, info, opts)
%SINGLE_ENTRY_LAND_POINTS_REV1 Part 0's point filter for single entry: only the grid points on land in the United States.
%   bs = SINGLE_ENTRY_LAND_POINTS_REV1(app, bs, info) takes
%   sim_array_list_bs (latitude, longitude, height, EIRP, ID) and drops the
%   points in the sea and those outside the United States, by the rules of
%   the handset grid (part0_ue_grid_rev1). The tower file has no tower there
%   either, so a zone doesn't reach out to sea for a tower that can't be
%   built. The rest are numbered again. info is part0_grid_site_rev1's struct.
%
%   It first checks that the grid is around the site. Part 0 clips its grid to
%   the lower 48 states plus 50 km whenever the circle touches them, so a site
%   outside them with a long radius would keep only its far points (RT-301).
%
%   Name-value option
%     elevation_fn  passed to part0_on_the_sea_rev1; for tests
%
%   Errors: agg:SingleEntry (no point near the site, or none left), agg:UeGrid (no terrain tile).
%
%   Library: part0_on_the_sea_rev1 and part0_us_boundary_rev1
%   (matlab_single_entry).
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app
    bs (:, 5) double {must_be_lat_lon_rev1(bs)}
    info (1, 1) struct {must_have_fields_rev1(info, ["base_protection_pts", "spacing_km", "label"])}
    opts.elevation_fn function_handle {mustBeScalarOrEmpty} = function_handle.empty
end
rx = info.base_protection_pts;
for p = 1:size(rx, 1)
    d = min(distance(rx(p, 1), rx(p, 2), bs(:, 1), bs(:, 2), wgs84Ellipsoid("km")));
    if isempty(d) || d > max(1, info.spacing_km) + info.spacing_km
        error("agg:SingleEntry", "%s: no grid point near antenna %d. The grid is cut at the lower 48 states plus 50 km. For a site outside them, " + ...
            "use a sim_radius_km that doesn't reach them.", info.label, p);
    end
end
in_us = part0_us_boundary_rev1();
% ASSUMPTION: no tower is in the sea or outside the United States
keep = ~part0_on_the_sea_rev1(app, bs(:, 1), bs(:, 2), opts.elevation_fn);
keep(keep) = in_us(bs(keep, 1), bs(keep, 2));
if ~any(keep)
    error("agg:SingleEntry", "%s: no grid point is on land in the United States. Check the site's coordinates.", info.label);
end
bs = bs(keep, :);
bs(:, 5) = 1:size(bs, 1);
end
