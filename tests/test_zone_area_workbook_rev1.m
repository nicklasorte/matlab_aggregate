classdef test_zone_area_workbook_rev1 < matlab.unittest.TestCase
    %TEST_ZONE_AREA_WORKBOOK_REV1 The workbook of zones over PEAs, urban areas, and tracts, with values worked out by hand.
    %   Every area and zone is a box of latitude and longitude.
    %   Run with: runtests('test_zone_area_workbook_rev1')

    properties
        Tmp
    end

    methods (TestClassSetup)
        function paths(tc)
            p = agg_test_case_rev1("paths");
            tc.assumeNotEmpty(p, "matlab_single_entry not found");
            for f = p
                tc.applyFixture(matlab.unittest.fixtures.PathFixture(f));
            end
            tc.assumeNotEmpty(which("p7_touch_rev1"), "matlab_single_entry is older than part 7's boundary rule");
        end
    end
    methods (TestMethodSetup)
        function temp(tc)
            tc.Tmp = string(tc.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
        end
    end

    methods (Static)
        function p = box(lat, lon)
            p = [lat([1 2 2 1 1]).', lon([1 1 2 2 1]).'];
        end
        function c = census()
            % PEA 1 is 100 to 99 W, and PEA 2 is 99 to 98 W, both 38 to 39 N.
            % Tracts 1 and 2 are the halves of PEA 1, and 3 and 4 the halves of
            % PEA 2. Tract 5 is water in PEA 2: no boundary, only a center
            b = @test_zone_area_workbook_rev1.box;
            c.tracts = [1 38.5 -99.75 100 NaN 1; 2 38.5 -99.25 200 10 1; 3 38.5 -98.75 400 NaN 2; 4 38.5 -98.25 800 20 2; 5 38.2 -98.1 50 NaN 2];
            c.ua = {};
            c.pea = {'West', 1, b([38 39], [-100 -99]), 300, [38.5 -99.5]; 'East', 2, b([38 39], [-99 -98]), 1250, [38.5 -98.5]};
            c.ua_boundary = {'Town', 10, b([38.4 38.6], [-99.2 -99.0]), 150, [38.5 -99.1], [38.5 -99.1], 150
                'City', 20, b([38.4 38.6], [-98.4 -98.2]), 700, [38.5 -98.3], [38.5 -98.3], 700};
            c.tract_boundary = {b([38 39], [-100 -99.5]); b([38 39], [-99.5 -99]); b([38 39], [-99 -98.5]); b([38 39], [-98.5 -98]); zeros(0, 2)};
        end
        function z = zones()
            % Hill crosses both PEAs. Lake is in the southeast corner. Dry has no zone
            b = @test_zone_area_workbook_rev1.box;
            z = table(["Hill"; "Lake"; "Dry"], {b([38 39], [-99.6 -98.9]); b([38 38.3], [-98.2 -98]); zeros(0, 2)}, ["X"; "Y, Z"; "X"], ...
                [31.4; 20; 0], [31.4; 10; 0], [12; 20; 0], VariableNames=["zone_id", "polygon", "services", "distance_km", "aggregate_km", "single_km"]);
        end
    end

    methods (Test)
        function areas_by_hand(tc)
            % Hill: 0.6 of PEA 1, 0.1 of PEA 2, all of Town, 0.1/0.5 of tracts 1
            % and 3, and all of tract 2. It holds only the center of tract 2.
            % Lake: PEA 2, tract 4, and the center of tract 5
            %   People: PEA 1 200/300, PEA 2 50/1250, Town all, City none
            % By the centers alone, Hill wouldn't be over PEA 2 or tracts 1 and 3
            file = fullfile(tc.Tmp, "new", "areas.xlsx");
            out = zone_area_workbook_rev1(1, tc.zones(), file, census=tc.census(), tf_maps=false);
            read = @(sheet) readtable(file, Sheet=sheet, TextType="string", VariableNamingRule="preserve");
            p = read("PEAs");
            tc.verifyEqual(p.("PEA number"), [2; 1]);            % the most people first
            tc.verifyEqual(p.Zones, [2; 1]);
            tc.verifyEqual(p.("Zone names"), ["Hill; Lake"; "Hill"]);
            tc.verifyEqual(p.("People encumbered"), [50/1250; 200/300], AbsTol=1e-12);
            tc.verifyEqual(p.("Land encumbered")(2), 0.6, AbsTol=1e-9);
            % PEA 2: Hill's 0.1, and Lake's 0.2 of the width between 38 and
            % 38.3 N, by the sine of the latitude
            lake = 0.2*(sind(38.3) - sind(38))/(sind(39) - sind(38));
            tc.verifyEqual(p.("Land encumbered")(1), 0.1 + lake, AbsTol=1e-9);
            u = read("Urban areas");
            tc.verifyEqual(u.("Urban area"), ["City"; "Town"]);
            tc.verifyEqual(u.Zones, [0; 1]);
            tc.verifyEqual(u.("People encumbered"), [0; 1]);
            t = out.tracts;
            tc.verifyEqual(t.("Census tract"), compose("%011d", (1:5).'));
            tc.verifyEqual(t.("Zone names"), ["Hill"; "Hill"; "Hill"; "Lake"; "Lake"]);
            tc.verifyEqual(t.("Land encumbered")([1 2 3 5]), [0.2; 1; 0.2; NaN], AbsTol=1e-9);
            tc.verifyEqual(t.("Urban area"), [""; "Town"; ""; "City"; ""]);
            tc.verifyEqual(height(read("Census tracts")), 5);
        end

        function several_overlaps_by_hand(tc)
            % PEA 2 is under two zones. Hill is over 2 PEAs and 3 tracts, and
            % Lake is over 1 PEA and 2 tracts
            file = fullfile(tc.Tmp, "areas.xlsx");
            out = zone_area_workbook_rev1(1, tc.zones(), file, census=tc.census(), tf_maps=false);
            tc.verifyEqual(out.summary{:, 2:6}, [2 1 2 1 2; 1 0 1 0 1; 5 0 1 2 3]);
            m = readtable(file, Sheet="Multi-overlap zones", Range="A6", TextType="string", VariableNamingRule="preserve");
            tc.verifyEqual(m.Zone, ["Hill"; "Lake"]);
            tc.verifyEqual(m{:, ["PEAs", "Urban areas", "Census tracts"]}, [2 1 3; 1 0 2]);
            tc.verifyEqual(m.Receivers, ["X"; "Y, Z"]);
            tc.verifyEqual(m.("Farthest edge (km)"), [31; 20]);
            tc.verifyEqual(out.multi.("PEA numbers"), ["2; 1"; "2"]);
            tc.verifyEqual(out.multi.("Census tract numbers")(2), "00000000004; 00000000005");
            r = readcell(file, Sheet="Read me");
            tc.verifyEqual(string(r{find(string(r(:, 1)) == "Zones that encumber nothing"), 2}), "Dry");
        end

        function long_lists_go_on_in_the_next_column(tc)
            % 2,600 tracts under one zone: 2,500 numbers, then 100
            c = tc.census();
            n = 2600;
            c.tracts = [(1:n).', repmat([38.5 -99.25 1 NaN 1], n, 1)];
            c.tract_boundary = repmat({zeros(0, 2)}, n, 1);
            z = tc.zones();
            out = zone_area_workbook_rev1(1, z(1, :), fullfile(tc.Tmp, "a.xlsx"), census=c, tf_maps=false);
            list = [out.multi.("Census tract numbers"), out.multi.("Census tract numbers, continued 1")];
            tc.verifyEqual(count(list, ";") + 1, [2500 100]);
            tc.verifyLessThan(strlength(list), 32767);
        end

        function maps_show_the_zone_over_the_most_peas(tc)
            out = zone_area_workbook_rev1(1, tc.zones(), fullfile(tc.Tmp, "a.xlsx"), census=tc.census());
            [~, name] = fileparts(out.maps);
            tc.verifyEqual(name, ["a_most_PEAs"; "a_most_PEAs_urban_areas"; "a_top_zones"]);
            for f = out.maps.'
                tc.verifyGreaterThan(size(imread(f), 1), 500);
            end
            % No zone over anything: a workbook of zeros, and no map
            z = tc.zones();
            out = zone_area_workbook_rev1(1, z(3, :), fullfile(tc.Tmp, "b.xlsx"), census=tc.census());
            tc.verifyEmpty(out.maps);
            tc.verifyEqual(out.peas.Zones, [0; 0]);
            tc.verifyEqual(height(out.multi), 0);
        end

        function names_have_to_tell_zones_apart(tc)
            z = tc.zones();
            z.zone_id(2) = "Hill";
            tc.verifyError(@() zone_area_workbook_rev1(1, z, fullfile(tc.Tmp, "a.xlsx"), census=tc.census(), tf_maps=false), "agg:Areas");
            z.zone_id(2) = "Hill; Lake";
            tc.verifyError(@() zone_area_workbook_rev1(1, z, fullfile(tc.Tmp, "a.xlsx"), census=tc.census(), tf_maps=false), "agg:Areas");
        end
    end
end
