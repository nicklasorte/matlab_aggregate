function z = mitigation_zone_rev2(app, rx_pts, towers)
%MITIGATION_ZONE_REV2 The zone around a list of towers: hull, azimuth zone, farthest tower, and validity.
%   z = MITIGATION_ZONE_REV2(app, rx_pts, towers) draws the zone of the
%   towers that get one mitigation, for example every tower that Part 3
%   turns off. Part 3 and Part 4 both use it.
%     rx_pts   the site's antennas, one row each: latitude, longitude, and
%              any more columns, which aren't read
%     towers   the towers, one row each: latitude and longitude first
%   z is a struct:
%     n_towers   how many towers
%     max_km     distance from the farthest tower to its nearest antenna, on
%                the WGS84 ellipsoid, as Part 0 measures distance. NaN with
%                no towers
%     hull       [lat lon], closed: the convex hull of the towers and the
%                antennas, in the latitude-longitude plane, as the old
%                Part 3 draws it. Empty with no towers
%     hull_from_azimuth   true when the towers and antennas are one point or
%                one line, so no hull has an area. hull is then the azimuth
%                zone, as in p2_zones_rev2
%     azimuth    [lat lon], closed: for each degree of azimuth from the
%                middle of the antennas, the distance of the farthest tower
%                there, rounded up to a whole km, and 1 km where there is
%                no tower (radial_bound_rev2, with its 1 km floor)
%     hull_simple, hull_contains_rx, azimuth_simple, azimuth_contains_rx
%                p2_zone_checks_rev1: the polygon doesn't cross itself, and
%                every antenna is inside it or on its edge. False with no
%                towers
%   A zone holds the antennas, so a tier whose towers are all on one side of
%   the site still covers the site. A tier with no towers has no zone.
%
%   Errors: agg:Zone (no antenna, or a coordinate that isn't a number).
%
%   Library, used as it is: radial_bound_rev2 (matlab_single_entry lib) and
%   p2_zone_checks_rev1 (matlab_single_entry p2p/src).
%   Built-ins: boundary with a shrink factor of 0 (the convex hull, and
%   empty for points on one line), distance with wgs84Ellipsoid, meanm,
%   polyarea. convhull was considered for the hull: it stops with an error
%   for points on one line, and the old code uses boundary.
%
%   Rev2 checks its inputs and gives the same results as
%   mitigation_zone_rev1.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app
    rx_pts (:, :) double {must_be_lat_lon_rev1(rx_pts)}
    towers (:, :) double {must_be_lat_lon_rev1(towers)}
end
if height(rx_pts) == 0 || width(rx_pts) < 2 || any(~isfinite(rx_pts(:, 1:2)), "all")
    error("agg:Zone", "The site needs one antenna or more, each with a latitude and a longitude that are numbers.");
elseif height(towers) > 0 && (width(towers) < 2 || any(~isfinite(towers(:, 1:2)), "all"))
    error("agg:Zone", "A tower's latitude or longitude isn't a number.");
end
rx = rx_pts(:, 1:2);
n = height(towers);
z = struct(n_towers=n, max_km=NaN, hull=zeros(0, 2), hull_from_azimuth=false, azimuth=zeros(0, 2), ...
    hull_simple=false, hull_contains_rx=false, azimuth_simple=false, azimuth_contains_rx=false);
if n == 0
    return
end
towers = towers(:, 1:2);

% Farthest tower, from its nearest antenna
km = Inf(n, 1);
for p = 1:height(rx)                               % a few antennas
    km = min(km, distance(rx(p, 1), rx(p, 2), towers(:, 1), towers(:, 2), wgs84Ellipsoid("km")));
end
% OUTPUT: from the farthest tower to its nearest antenna, on the WGS84 ellipsoid (km)
z.max_km = max(km);

% Azimuth zone, around the middle of the antennas as the old Part 3 does
middle = rx;
if height(rx) > 1
    [middle(1, 1), middle(1, 2)] = meanm(rx(:, 1), rx(:, 2));
    middle = middle(1, :);
end
pts = [rx; towers];
min_dist_km = 1;                                   % the old Part 3's value (part3_miti_ML_census2020_clutter_rev11_mc_chunks:504)
z.azimuth = radial_bound_rev2(app, middle, pts, min_dist_km);

% Hull. Points on one line give no polygon, or one with no area
w = warning("off", "MATLAB:boundary:CollinearPoints");
restore = onCleanup(@() warning(w));
% ASSUMPTION: the edges of the hull are straight in latitude and longitude, not on the ellipsoid
b = boundary(pts(:, 2), pts(:, 1), 0);
clear restore
extent = max(range(pts(:, 1)), range(pts(:, 2)));
if numel(b) < 4 || polyarea(pts(b, 2), pts(b, 1)) <= 1e-9*extent^2       % the test of p2_zones_rev2: such an area is about 1e-26, not 0
    z.hull = z.azimuth;
    z.hull_from_azimuth = true;
else
    z.hull = pts(b, :);
end

c = p2_zone_checks_rev1(z.hull, rx);
z.hull_simple = c.simple;
z.hull_contains_rx = c.contains_rx;
c = p2_zone_checks_rev1(z.azimuth, rx);
z.azimuth_simple = c.simple;
z.azimuth_contains_rx = c.contains_rx;
end
