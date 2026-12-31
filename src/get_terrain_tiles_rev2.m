function n = get_terrain_tiles_rev2(app, points, radius_km, get_fn)
%GET_TERRAIN_TILES_REV2 Download the terrain tiles around each receiver, before Part 0 needs them.
%   n = GET_TERRAIN_TILES_REV2(app, points, radius_km) downloads every tile of
%   1 by 1 degree that has a part within radius_km of a point, and returns how
%   many were new. points has latitude and longitude first. The folder is
%   the MATLAB_ITM_TERRAIN_DIR environment variable.
%   Single entry and handsets look up the elevation of each grid point, to
%   leave out the sea, and they don't download tiles themselves. Part 1 does.
%   tiles_done.txt in the folder lists the finished tiles, so a second run
%   doesn't read them again. A tile that fails isn't on the list.
%
%   get_fn, @(region), gets one tile. Leave it out for matlab_itm's
%   itm_setup_rev1. It is there for tests.
%
%   Errors: agg:Terrain. Library: itm_setup_rev1 (matlab_itm).
%   Built-ins: scircle1, distance, readlines, writelines.
%
%   Rev2 checks its inputs and gives the same results as
%   get_terrain_tiles_rev1.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app %#ok<INUSA> app keeps the shared call signature
    points (:, :) double {mustBeFinite, must_be_lat_lon_rev1(points)}
    radius_km (1, 1) double {mustBePositive, mustBeFinite}
    get_fn (1, 1) function_handle = @(region) itm_setup_rev1(region=region)
end
folder = string(getenv("MATLAB_ITM_TERRAIN_DIR"));
if folder == "" || ~isfolder(folder)
    error("agg:Terrain", "MATLAB_ITM_TERRAIN_DIR isn't a folder: ""%s"".", folder);
end
wgs84 = wgs84Ellipsoid("km");
reach = radius_km + 10;                            % a margin: the closest point of a meridian isn't exactly at the same latitude
tiles = zeros(0, 2);                               % south and west edges
for k = 1:height(points)
    [lat, lon] = scircle1(points(k, 1), points(k, 2), reach, [], wgs84);
    lon = points(k, 2) + mod(lon - points(k, 2) + 180, 360) - 180;       % no jump at 180 degrees
    [s, w] = ndgrid(floor(min(lat)):floor(max(lat)), floor(min(lon)):floor(max(lon)));
    s = s(:);
    w = w(:);
    near_lat = min(max(points(k, 1), s), s + 1);
    near_lon = min(max(points(k, 2), w), w + 1);                   % the closest corner or edge, or the point itself
    d = distance(points(k, 1), points(k, 2), near_lat, near_lon, wgs84);
    in = d <= reach;
    tiles = [tiles; s(in), mod(w(in) + 180, 360) - 180]; %#ok<AGROW> a few receivers
end
tiles = unique(tiles, "rows");
name = compose("%d %d", tiles);
file = fullfile(folder, "tiles_done.txt");
done = strings(0, 1);
if isfile(file)
    done = readlines(file, EmptyLineRule="skip");
end
new = find(~ismember(name, done));
n = numel(new);
if n > 0
    fprintf("Terrain: %d tiles around the receivers, %d to get. Each one is about 45 MB.\n", size(tiles, 1), n);
end
for k = new.'
    get_fn([tiles(k, 1), tiles(k, 1) + 1, tiles(k, 2), tiles(k, 2) + 1]);
    writelines(name(k), file, WriteMode="append");
end
end
