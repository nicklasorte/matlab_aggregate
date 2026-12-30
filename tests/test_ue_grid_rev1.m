classdef test_ue_grid_rev1 < matlab.unittest.TestCase
    %TEST_UE_GRID_REV1 The handset grid, part0_ue_grid_rev1 (U1, U2, U5, U10, and U12).
    %   Made-up places. Terrain is an injected function, except in the last
    %   two tests, which are filtered when it isn't there. The US boundary is
    %   the real file, from census_2020_dataset beside matlab_single_entry.
    %   Run with: runtests('test_ue_grid_rev1')

    properties (Constant)
        Site = [38.5 -98.5 12]
    end

    methods (TestClassSetup)
        function paths(tc)
            p = agg_test_case_rev1("paths");
            tc.assumeNotEmpty(p, "matlab_single_entry not found");
            for f = [p, fullfile(fileparts(p(3)), "ext", "matlab_itm")]
                tc.applyFixture(matlab.unittest.fixtures.PathFixture(f));
            end
        end
    end

    methods (Static)
        function [z, info] = land(lat, ~)
            % 300 m everywhere, from a tile
            z = 300*ones(size(lat));
            info = struct(source_code=ones(size(lat), "uint8"));
        end
        function [z, info] = sea_east_of(~, lon, edge, code)
            % East of edge: 0 m, with the source code given. West of it: 5 m under 0
            sea = lon > edge;
            z = -5*double(~sea);
            info = struct(source_code=uint8(double(~sea) + code*double(sea)));
        end
        function [z, info] = no_tile(~, ~) %#ok<STOUT>
            error("itm:terrain:TileMissing", "Terrain tile USGS_1_n39w099.tif is not in the folder and download is off.");
        end
        function [z, info] = not_a_number(lat, ~)
            z = NaN(size(lat));
            info = struct(source_code=ones(size(lat), "uint8"));
        end
        function [z, info] = never(~, ~) %#ok<STOUT>
            error("test:Called", "The terrain was read.");
        end
    end

    methods
        function msg = message_of(tc, fn)
            msg = "";
            try
                fn();
                tc.verifyFail("no error");
            catch e
                tc.verifyEqual(string(e.identifier), "agg:UeGrid");
                msg = string(e.message);
            end
        end
    end

    methods (Test)
        function small_circle_has_the_points_counted_by_hand(tc)
            % U1. Points x, y in whole km with x^2 + y^2 <= 2.5^2 = 6.25:
            %   y = 0:  x = -2 to 2, 5
            %   y = 1 or -1: x^2 <= 5.25, 5 each
            %   y = 2 or -2: x^2 <= 2.25, 3 each        5 + 10 + 6 = 21
            [t, info] = part0_ue_grid_rev1(1, tc.Site, 1, 2.5, 2, elevation_fn=@tc.land);
            tc.verifyEqual(height(t), 21);
            tc.verifyEqual([info.n_full, info.n_sea, info.n_outside_us], [21 0 0]);
            tc.verifyEqual(t.id, (1:21).');
            tc.verifyEqual(t.height_m, repmat(2, 21, 1));
            tc.verifyEqual(t.azimuth_deg, zeros(21, 1));
            tc.verifyEqual(t.area_code, ones(21, 1));
            tc.verifyEqual(string(t.Properties.VariableNames), ["latitude", "longitude", "height_m", "azimuth_deg", "id", "area_code"]);
            % Centered on the site: one handset is exactly there, and the
            % farthest are (1, 2) and the like, sqrt(5) = 2.236 km away
            d = distance(tc.Site(1), tc.Site(2), t.latitude, t.longitude, wgs84Ellipsoid("km"));
            tc.verifyEqual(nnz(d == 0), 1);
            tc.verifyEqual(max(d), sqrt(5), RelTol=1e-6);
            % North, south, east, and west neighbors: 4 at 1 km, on bearings 0, 90, 180, 270
            near = abs(d - 1) < 1e-5;
            az = azimuth(tc.Site(1), tc.Site(2), t.latitude(near), t.longitude(near), wgs84Ellipsoid);
            tc.verifyEqual(sort(mod(az + 1, 360)), [1; 91; 181; 271], AbsTol=0.01);
        end

        function large_circles_have_the_lattice_count(tc)
            % Whole-number points in a circle (Gauss): 12,853 for 64 and
            % 51,433 for 128. Four of them are on the circle, at (64, 0) and
            % so on. On a sphere, a plane distance of 64 km is
            % 64 km*(64/6371)^2/24 = 0.27 m more on the ground, so they would
            % be outside. The earth's flattening moves the north and south
            % points by 0.35 m at 64 km and 1.4 m at 128 km, four times as
            % much, against 2.14 m there. So at 64 km the south point is 0.08 m
            % inside: 12,853 - 3. At 128 km all four are outside: 51,433 - 4.
            % The next points in are 63.98 and 127.99 km out
            t = part0_ue_grid_rev1(1, tc.Site, 1, 64, 2, elevation_fn=@tc.land);
            tc.verifyEqual(height(t), 12853 - 3);
            t = part0_ue_grid_rev1(1, tc.Site, 1, 128, 2, elevation_fn=@tc.land);
            tc.verifyEqual(height(t), 51433 - 4);
            d = distance(tc.Site(1), tc.Site(2), t.latitude, t.longitude, wgs84Ellipsoid("km"));
            tc.verifyLessThanOrEqual(max(d), 128);
            tc.verifyGreaterThan(max(d), 127.98);
        end

        function spacing_is_even_to_a_tenth_of_a_percent(tc)
            % U2. At 512 km, in Alaska's latitudes and at the 180th
            % meridian: every point more than two steps inside the circle has
            % 4 neighbors 32 km away, within 0.1%, and no fifth one nearer
            % than the diagonal, 45 km. 32 km keeps the test short
            for site = [61 -150 5; 55 179.5 5; 20 -156 5].'
                t = part0_ue_grid_rev1(1, site.', 32, 512, 2, drop=false);
                n = height(t);
                tc.verifyEqual(n, pi*16^2, RelTol=0.02);
                tc.verifyTrue(all(abs(t.longitude) <= 180));
                r = distance(site(1), site(2), t.latitude, t.longitude, wgs84Ellipsoid("km"));
                inner = find(r < 512 - 64);
                m = numel(inner);
                d = distance(repmat(t.latitude(inner).', n, 1), repmat(t.longitude(inner).', n, 1), ...
                    repmat(t.latitude, 1, m), repmat(t.longitude, 1, m), wgs84Ellipsoid("km"));
                d = sort(d, 1);
                tc.verifyEqual(d(2:5, :), repmat(32, 4, m), RelTol=1e-3);
                tc.verifyGreaterThan(min(d(6, :)), 44);
            end
        end

        function circle_is_around_each_antenna(tc)
            % A second antenna 3 km east. Its own circle has 21 points too.
            % In both circles: x = 1 and 2, y = -1, 0, 1 (4 + 1 <= 6.25, and
            % 4 + 4 isn't): 6. Together 21 + 21 - 6 = 36
            [lat, lon] = reckon(tc.Site(1), tc.Site(2), 3, 90, wgs84Ellipsoid("km"));
            t = part0_ue_grid_rev1(1, [tc.Site; lat lon 20], 1, 2.5, 2, elevation_fn=@tc.land);
            tc.verifyEqual(height(t), 36);
            tc.verifyEqual(t.id, (1:36).');
        end

        function sea_is_dropped_and_ids_stay(tc)
            % U5. The sea is east of the site. x = 0 has 5 points (y = -2 to
            % 2), so 16 are off it, 8 on each side: 8 dropped, 13 kept. The sea
            % comes as 0 m from a tile (code 1), and as no data (code 0). Land
            % under 0 m stays
            full = part0_ue_grid_rev1(1, tc.Site, 1, 2.5, 2, elevation_fn=@tc.land);
            edge = tc.Site(2) + 1e-4;
            want = full(full.longitude <= edge, :);
            tc.assertEqual(height(want), 13);
            for code = [0 1]
                [t, info] = part0_ue_grid_rev1(1, tc.Site, 1, 2.5, 2, elevation_fn=@(a, b) tc.sea_east_of(a, b, edge, code));
                tc.verifyEqual(t, want);
                tc.verifyEqual([info.n_full, info.n_sea, info.n_no_data], [21 8 8*(code == 0)]);
                tc.verifyEqual(info.n_below_zero, 13);
            end
            msg = tc.message_of(@() part0_ue_grid_rev1(1, tc.Site, 1, 2.5, 2, elevation_fn=@(a, b) tc.sea_east_of(a, b, -180, 1)));
            tc.verifySubstring(msg, "sea");
        end

        function handsets_across_a_border_are_dropped(tc)
            % U12. None in Canada or Mexico. Each made-up
            % site is about 0.5 km inside the United States, so the border runs
            % between the line of points through the site and the next one.
            % Rows of the circle: y = 0 and 1 have 5 points, and y = 2 has 3.
            % So 5 + 5 + 3 = 13 are on the site's side and 8 are across.
            %   North Dakota: the border is 49 N. A row 0.5 km south is at 49 -
            %     0.5/111.2 = 48.9955
            %   New Mexico: the border is 31.7836 N (31 deg 47 min). 0.5 km
            %     north is 31.7836 + 0.5/110.9 = 31.7881
            %   Alaska: the border with Yukon is 141 W. At 64 N a degree is
            %     48.9 km, so 0.5 km west is 141.0102 W
            place = [48.9955 -100; 31.7881 -107; 64 -141.0102];
            side = {@(t) t.latitude < 49; @(t) t.latitude > 31.7836; @(t) t.longitude < -141};
            for k = 1:3
                full = part0_ue_grid_rev1(1, place(k, :), 1, 2.5, 2, drop=false);
                want = full(side{k}(full), :);
                tc.assertEqual(height(want), 13);
                [t, info] = part0_ue_grid_rev1(1, place(k, :), 1, 2.5, 2, elevation_fn=@tc.land);
                tc.verifyEqual(t, want);                       % with the IDs of the full grid
                tc.verifyEqual([info.n_full, info.n_sea, info.n_outside_us], [21 0 8]);
            end
        end

        function states_and_territories_off_the_mainland_stay(tc)
            % U12. Inland places in Hawaii, Puerto Rico, Alaska, and Guam: us_cont.mat holds none
            for place = [19.7 -155.5; 18.2 -66.5; 64.8 -148; 13.45 144.78].'
                [t, info] = part0_ue_grid_rev1(1, place.', 1, 2.5, 2, elevation_fn=@tc.land);
                tc.verifyEqual([height(t), info.n_outside_us], [21 0]);
            end
        end

        function sea_is_counted_before_the_border(tc)
            % U12. The North Dakota site, with a made-up sea east of it: 8 of
            % the 21 are in the sea. Of the other 13 (x = -2, -1, 0), those
            % across the border are y = 1: 3, and y = 2: 2 (x = -1 and 0).
            % 13 - 5 = 8 stay
            site = [48.9955 -100];
            [t, info] = part0_ue_grid_rev1(1, site, 1, 2.5, 2, elevation_fn=@(a, b) tc.sea_east_of(a, b, site(2) + 1e-4, 1));
            tc.verifyEqual([height(t), info.n_sea, info.n_outside_us], [8 8 5]);
        end

        function open_water_past_the_shoreline_is_outside(tc)
            % U12. The boundary stops at the shoreline, so the middle of Lake
            % Michigan, with an elevation of its own (land here), is outside. So
            % is the Atlantic 100 km out, and the Gulf at 28 N, which is PEA 416
            % of the boundary file. Lake Okeechobee is inside
            for place = [43.5 -87; 38 -74; 28 -90].'
                msg = tc.message_of(@() part0_ue_grid_rev1(1, place.', 1, 2.5, 2, elevation_fn=@tc.land));
                tc.verifySubstring(msg, "outside the United States");
            end
            t = part0_ue_grid_rev1(1, [27 -80.8], 1, 2.5, 2, elevation_fn=@tc.land);
            tc.verifyEqual(height(t), 21);
        end

        function blocks_give_the_answer_of_one_call(tc)
            % U12. 20,000 made-up points around the Chesapeake Bay and on
            % the North Dakota border, against inpolygon on the whole lines
            s = RandStream("mt19937ar", Seed=3);
            u = rand(s, 20000, 2);
            lat = [36.5 + 3*u(1:1e4, 1); 48.5 + u(1e4 + 1:end, 1)];
            lon = [-77.5 + 3*u(1:1e4, 2); -101 + 2*u(1e4 + 1:end, 2)];
            in_us = part0_us_boundary_rev1();
            got = in_us(lat, lon);
            pea = load(which("cell_pea_census_data_2020_2023.mat")).cell_pea_census_data_2020;
            want = false(size(got));
            for k = find([pea{:, 2}] ~= 416)
                q = pea{k, 3};
                if min(q(:, 2)) < -70 && max(q(:, 2)) > -102 && max(q(:, 1)) > 36      % the ones that can matter
                    want = want | inpolygon(lon, lat, q(:, 2), q(:, 1));
                end
            end
            tc.verifyEqual(got, want);
            tc.verifyGreaterThan(nnz(got), 5000);
            tc.verifyGreaterThan(nnz(~got), 5000);
        end

        function missing_boundary_stops(tc)
            % U12. A file that isn't there, and no file on the path
            msg = tc.message_of(@() part0_ue_grid_rev1(1, tc.Site, 1, 2.5, 2, elevation_fn=@tc.land, boundary_file=fullfile(tempdir, "none.mat")));
            tc.verifySubstring(msg, "none.mat");
            was = path;
            tc.addTeardown(@() path(was));
            rmpath(fileparts(which("cell_pea_census_data_2020_2023.mat")));
            msg = tc.message_of(@() part0_ue_grid_rev1(1, tc.Site, 1, 2.5, 2, elevation_fn=@tc.land));
            for s = ["cell_pea_census_data_2020_2023.mat", "census_2020_dataset"]
                tc.verifySubstring(msg, s);
            end
        end

        function hash_follows_the_kept_points(tc)
            [~, a] = part0_ue_grid_rev1(1, tc.Site, 1, 2.5, 2, elevation_fn=@tc.land);
            [~, b] = part0_ue_grid_rev1(1, tc.Site, 1, 2.5, 2, elevation_fn=@tc.land);
            [~, c] = part0_ue_grid_rev1(1, tc.Site, 1, 2.5, 2, elevation_fn=@(x, y) tc.sea_east_of(x, y, tc.Site(2) + 1e-4, 1));
            [~, d] = part0_ue_grid_rev1(1, tc.Site, 1, 2.5, 3, elevation_fn=@tc.land);
            tc.verifyEqual(strlength(a.sha256), 64);
            tc.verifyEqual(b.sha256, a.sha256);
            tc.verifyNotEqual(c.sha256, a.sha256);
            tc.verifyNotEqual(d.sha256, a.sha256);
            % Another boundary file with the same points is another hash
            pea = load(which("cell_pea_census_data_2020_2023.mat"), "cell_pea_census_data_2020");
            pea.cell_pea_census_data_2020(:, 4) = {0};             % the populations, which nothing here reads
            file = fullfile(string(tc.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder), "b.mat");
            save(file, "-struct", "pea");
            [t, e] = part0_ue_grid_rev1(1, tc.Site, 1, 2.5, 2, elevation_fn=@tc.land, boundary_file=file);
            tc.verifyEqual(height(t), 21);
            tc.verifyNotEqual(e.us_boundary_sha256, a.us_boundary_sha256);
            tc.verifyNotEqual(e.sha256, a.sha256);
        end

        function no_drop_reads_no_terrain_and_no_boundary(tc)
            [t, info] = part0_ue_grid_rev1(1, tc.Site, 1, 2.5, 2, elevation_fn=@tc.never, boundary_file="none.mat", drop=false);
            tc.verifyEqual(height(t), 21);
            tc.verifyEqual([info.n_sea, info.n_outside_us], [NaN NaN]);
        end

        function too_many_handsets_stop(tc)
            % pi*1024^2 = 3.3 million IDs. Part 2 takes 1,000,000. The stop
            % comes before the terrain, and before a grid is made
            t0 = tic;
            msg = tc.message_of(@() part0_ue_grid_rev1(1, tc.Site, 1, 1024, 2, elevation_fn=@tc.never));
            tc.verifySubstring(msg, "1,000,000");
            tc.verifySubstring(msg, "ue_grid_km");
            tc.message_of(@() part0_ue_grid_rev1(1, tc.Site, 0.1, 2048, 2, elevation_fn=@tc.never));
            tc.verifyLessThan(toc(t0), 10);
            % A little over: circles of 512 km (0.82 million) around two antennas 300 km apart
            [lat, lon] = reckon(tc.Site(1), tc.Site(2), 300, 90, wgs84Ellipsoid("km"));
            msg = tc.message_of(@() part0_ue_grid_rev1(1, [tc.Site; lat lon 20], 1, 512, 2, elevation_fn=@tc.never));
            tc.verifySubstring(msg, "1,000,000");
        end

        function missing_terrain_stops(tc)
            % U10. A missing tile, a value that isn't a number, no folder in
            % the environment, and a folder that isn't there
            msg = tc.message_of(@() part0_ue_grid_rev1(1, tc.Site, 1, 2.5, 2, elevation_fn=@tc.no_tile));
            for s = ["USGS_1_n39w099.tif", "itm_setup_rev1"]
                tc.verifySubstring(msg, s);
            end
            tc.message_of(@() part0_ue_grid_rev1(1, tc.Site, 1, 2.5, 2, elevation_fn=@tc.not_a_number));
            for folder = ["", fullfile(tempdir, "no_such_terrain")]
                tc.applyFixture(matlab.unittest.fixtures.EnvironmentVariableFixture("MATLAB_ITM_TERRAIN_DIR", folder));
                msg = tc.message_of(@() part0_ue_grid_rev1(1, tc.Site, 1, 2.5, 2));
                tc.verifySubstring(msg, "MATLAB_ITM_TERRAIN_DIR");
            end
        end

        function an_empty_terrain_folder_stops_and_downloads_nothing(tc)
            % matlab_itm downloads by default. Part 0 must not. The tile
            % cache of itu_p2001 is turned off, so only the folder counts
            tc.assumeNotEmpty(which("itm_terrain_elevation_rev1"), "matlab_itm not found");
            folder = string(tc.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
            tc.applyFixture(matlab.unittest.fixtures.EnvironmentVariableFixture("MATLAB_ITM_TERRAIN_DIR", folder));
            tc.applyFixture(matlab.unittest.fixtures.EnvironmentVariableFixture("MATLAB_ITM_SHARE_P2001_CACHE", "0"));
            msg = tc.message_of(@() part0_ue_grid_rev1(1, tc.Site, 1, 2.5, 2));
            tc.verifySubstring(msg, "tile");
            d = dir(fullfile(folder, "**", "*"));
            tc.verifyEmpty(d(~[d.isdir]));
        end

        function a_real_coast_splits_into_three(tc)
            % U5 and U12, with the real tiles: the Virginia coast, 16 km
            % around a made-up place. The parts add up, nothing kept is at 0 m,
            % and land and sea are both there
            terrain = string(getenv("MATLAB_ITM_TERRAIN_DIR"));
            tc.assumeTrue(terrain ~= "" && isfolder(terrain) && ~isempty(which("itm_terrain_elevation_rev1")), "no terrain tiles");
            [t, info] = part0_ue_grid_rev1(1, [36.9 -76], 1, 16, 2);
            tc.verifyEqual(height(t) + info.n_sea + info.n_outside_us, info.n_full);
            tc.verifyGreaterThan(height(t), 200);
            tc.verifyGreaterThan(info.n_sea, 200);
            z = itm_terrain_elevation_rev1(t.latitude, t.longitude, download=false);
            tc.verifyTrue(all(z ~= 0));
            tc.verifyEqual(info.n_below_zero, nnz(z < 0));
        end
    end
end
