classdef test_get_terrain_tiles_rev1 < matlab.unittest.TestCase
    %TEST_GET_TERRAIN_TILES_REV1 Which terrain tiles are asked for, with a stand-in for the download.
    %   Run with: runtests('test_get_terrain_tiles_rev1')

    methods (TestMethodSetup)
        function folder(tc)
            f = tc.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            tc.applyFixture(matlab.unittest.fixtures.EnvironmentVariableFixture("MATLAB_ITM_TERRAIN_DIR", f));
        end
    end

    methods (Test)
        function tiles_by_hand(tc)
            % 38.5 N, 98.5 W is the middle of its tile: 55 km to the north and
            % south edges, and 43.6 km to the east and west ones. With 20 km,
            % and the margin of 10, one tile. With 50 km, five: the corners
            % are 70 km away
            got = zeros(0, 4);
            function get(region)
                got(end + 1, :) = region;
            end
            tc.verifyEqual(get_terrain_tiles_rev2(1, [38.5 -98.5 10], 20, @get), 1);
            tc.verifyEqual(got, [38 39 -99 -98]);
            tc.verifyEqual(get_terrain_tiles_rev2(1, [38.5 -98.5 10], 50, @get), 4);       % the first one is there
            tc.verifyEqual(sortrows(got(2:end, [1 3])), [37 -99; 38 -100; 38 -98; 39 -99]);
            tc.verifyEqual(get_terrain_tiles_rev2(1, [38.5 -98.5 10], 50, @get), 0);
            tc.verifySize(got, [5 4]);
        end

        function a_failed_tile_is_tried_again(tc)
            tc.verifyError(@() get_terrain_tiles_rev2(1, [38.5 -98.5], 20, @(r) error("a:b", "no network")), "a:b");
            tc.verifyEqual(get_terrain_tiles_rev2(1, [38.5 -98.5], 20, @(r) disp(r)), 1);
        end

        function across_180_degrees(tc)
            % 51.5 N, 179.9 E with 20 km reaches the tile at 180 W
            west = [];
            function get(region)
                west(end + 1) = region(3);
            end
            get_terrain_tiles_rev2(1, [51.5 179.9], 20, @get);
            tc.verifyEqual(sort(west), [-180 179]);
        end
    end
end
