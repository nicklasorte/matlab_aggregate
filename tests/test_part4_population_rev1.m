classdef test_part4_population_rev1 < matlab.unittest.TestCase
    %TEST_PART4_POPULATION_REV1 Part 4: the people inside each zone, with a made-up census.
    %   Checks Q2 and Q5 to Q8 of the plan. Most tests
    %   use a Rev folder whose Part 2 results are written by hand
    %   (part4_test_folder_rev1) and a census of six tracts, so every number
    %   is worked out by hand. The last ones use Part 2's own results on the
    %   made-up towers of mc_test_folder_rev1. Needs matlab_single_entry.
    %   Run with: runtests('test_part4_population_rev1')
    %
    %   The six tracts, with sites A at 38.5 N, 98.5 W and B at 38.5 N,
    %   97.7 W. At 38.5 N, 0.1 degree of longitude is 8.71 km and 0.1 degree
    %   of latitude is 11.1 km, so A and B are 69.7 km apart.
    %     tract  place            people  from A    from B    urban area  PEA
    %     1      38.5 N,  98.5 W     100   0 km     69.7 km   10          1
    %     2      38.5 N,  98.1 W     200  34.8 km   34.8 km   10          1
    %     3      38.5 N,  97.7 W     400  69.7 km    0 km     20          2
    %     4      40.5 N,  98.5 W     800  222 km    233 km    10          2
    %     5      38.8 N,  98.5 W    1600  33.3 km   77.3 km   none        1
    %     6      38.5 N,  97.3 W    3200  104.5 km  34.8 km   20          2
    %   With 50 km circles: A holds tracts 1, 2, 5 (1900 people), B holds
    %   2, 3, 6 (3800). One zone only: 1, 3, 5, 6 (5300). Both: 2 (200).
    %   Neither: 4 (800). In all: 6300.

    properties
        Tmp
        Tracts = [1 38.5 -98.5 100 10 1; 2 38.5 -98.1 200 10 1; 3 38.5 -97.7 400 20 2; ...
            4 40.5 -98.5 800 10 2; 5 38.8 -98.5 1600 NaN 1; 6 38.5 -97.3 3200 20 2]
    end

    methods (TestClassSetup)
        function paths(tc)
            p = agg_test_case_rev1("paths");
            tc.assumeNotEmpty(p, "matlab_single_entry not found");
            for f = p
                tc.applyFixture(matlab.unittest.fixtures.PathFixture(f));
            end
        end
    end
    methods (TestMethodSetup)
        function temp(tc)
            tc.Tmp = string(tc.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
        end
    end

    methods
        function s = two_sites(~)
            % A turns off three towers around it: tract 1, at the antenna,
            % is inside their hull. B turns off two towers in line with its
            % antenna, so its hull is the azimuth zone: 1 km wide, and 12 km
            % north and south. Only tract 3, at the antenna, is inside
            s = struct(label="A", pts=[38.5 -98.5 10], status="protected", zone_km=50, off=[38.6 -98.5; 38.5 -98.4; 38.45 -98.55]);
            s(2) = struct(label="B", pts=[38.5 -97.7 10], status="protected", zone_km=50, off=[38.6 -97.7; 38.4 -97.7]);
        end
        function out = count(tc, rev, csd, varargin) %#ok<INUSD> used in evalc
            [~, out] = evalc("part4_population_rev1(1, rev, csd, ""census"", part4_test_census_rev1(tc.Tracts), ""tf_maps"", false, varargin{:})");
        end
        function r = row(tc, t, mitigation, shape)
            r = t(t.mitigation == mitigation & t.shape == shape, :);
            tc.assertEqual(height(r), 1, "rows for " + mitigation + ", " + shape);
        end
    end

    methods (Test)
        function six_tracts_by_hand(tc)
            % Q2 and Q5: the numbers of the table above
            [rev, csd] = part4_test_folder_rev1(tc.Tmp, tc.two_sites());
            out = tc.count(rev, csd);
            r = tc.row(out.summary, "part2_distance", "circle");
            tc.verifyEqual([r.total_population, r.encumbered_population, r.exclusive_population, r.overlap_population, r.uncovered_population], ...
                [6300 5500 5300 200 800]);
            tc.verifyEqual([r.zones, r.sites], [2 2]);
            tc.verifyTrue(r.in_total);
            tc.verifyEqual(r.sites_left_out, "");
            z = out.zones(out.zones.mitigation == "part2_distance", :);
            tc.verifyEqual(z.data_label1, ["A"; "B"]);
            tc.verifyEqual(z.population, [1900; 3800]);
            tc.verifyEqual(z.tracts, [3; 3]);
            tc.verifyEqual(z.distance_km, [50; 50]);
            % The turnoff-list hull: tract 1 for A, tract 3 for B
            r = tc.row(out.summary, "part2_turnoff", "hull");
            tc.verifyEqual([r.encumbered_population, r.exclusive_population, r.overlap_population, r.uncovered_population], [500 500 0 5800]);
            z = out.zones(out.zones.mitigation == "part2_turnoff" & out.zones.shape == "hull", :);
            tc.verifyEqual(z.population, [100; 400]);
            tc.verifyEqual(z.n_towers, [3; 2]);
            % Farthest tower turned off. A: 0.1 degree of latitude, 11.1 km
            tc.verifyEqual(z.distance_km(1), 11.1, AbsTol=0.05);
            r = tc.row(out.summary, "part2_turnoff", "azimuth");
            tc.verifyEqual(r.encumbered_population, 500);

            % The files of the circle: urban areas and PEAs by hand
            folder = fullfile(rev, "part4_population");
            tc.verifyEqual(out.folder, folder);
            ua = readtable(fullfile(folder, "part2_distance_circle", "urban_area_encumbrance.csv"), TextType="string");
            ua = sortrows(ua, "ua_number");
            tc.verifyEqual(ua.ua_number, [10; 20]);
            tc.verifyEqual(ua.population, [1100; 3600]);
            tc.verifyEqual(ua.encumbered_population, [300; 3600]);        % area 10: tracts 1 and 2. Area 20: tracts 3 and 6
            tc.verifyEqual(ua.exclusive_population, [100; 3600]);
            tc.verifyEqual(ua.overlap_population, [200; 0]);
            pea = sortrows(readtable(fullfile(folder, "part2_distance_circle", "pea_encumbrance.csv"), TextType="string"), "pea_number");
            tc.verifyEqual(pea.population, [1900; 4400]);
            tc.verifyEqual(pea.encumbered_population, [1900; 3600]);      % PEA 1: tracts 1, 2, 5. PEA 2: tracts 3 and 6
            tc.verifyEqual(pea.exclusive_population, [1700; 3600]);
            tc.verifyEqual(pea.overlap_population, [200; 0]);
            tc.verifyEqual(pea.zone_ids, ["A;B"; "B"]);
            % Q5: one zone, plus two or more, plus uncovered, is the total
            for t = {ua, pea}
                tc.verifyEqual(t{1}.exclusive_population + t{1}.overlap_population, t{1}.encumbered_population);
                tc.verifyLessThanOrEqual(t{1}.encumbered_population, t{1}.population);
            end
            for k = 1:height(out.summary)
                r = out.summary(k, :);
                tc.verifyEqual(r.exclusive_population + r.overlap_population + r.uncovered_population, r.total_population);
            end
            tract = readtable(fullfile(folder, "part2_distance_circle", "tract_encumbrance.csv"), TextType="string");
            tc.verifyEqual(sort(tract.tract_geoid), [1; 2; 3; 5; 6]);
        end

        function files_are_written(tc)
            [rev, csd] = part4_test_folder_rev1(tc.Tmp, tc.two_sites()); %#ok<ASGLU> csd is used in evalc
            [~, out] = evalc("part4_population_rev1(1, rev, csd, census=part4_test_census_rev1(tc.Tracts))");     % with the maps
            folder = fullfile(rev, "part4_population");
            groups = ["part2_distance_circle", "part2_turnoff_hull", "part2_turnoff_azimuth"];
            tc.verifyEqual(sort(out.summary.folder), sort(groups.'));
            for g = groups
                for f = ["zone_population", "tract_encumbrance", "urban_area_encumbrance", "pea_encumbrance", "encumbrance_summary"]
                    tc.verifyTrue(isfile(fullfile(folder, g, f + ".csv")), g + "/" + f);
                end
                kml = readgeotable(fullfile(folder, g + ".kml"));
                tc.verifyEqual(height(kml), 2, g);                         % one shape for each site
            end
            for f = ["zones.csv", "summary.csv", "part4_record.mat", "zone_map.png", "pea_map.png"]
                tc.verifyTrue(isfile(fullfile(folder, f)), f);
                tc.verifyGreaterThan(dir(fullfile(folder, f)).bytes, 100, f);
            end
            for f = ["zone_map.png", "pea_map.png"]                        % a white page, also when MATLAB's theme is dark
                page = imread(fullfile(folder, f));
                tc.verifyEqual(squeeze(page(1, 1, :)).', uint8([255 255 255]), f);
            end
            z = readtable(fullfile(folder, "zones.csv"), TextType="string");
            tc.verifyFalse(ismember("polygon", string(z.Properties.VariableNames)));
            tc.verifyEqual(z.population, out.zones.population);
            s = readtable(fullfile(folder, "summary.csv"), TextType="string");
            tc.verifyEqual(s.encumbered_population, out.summary.encumbered_population);
            tc.verifyEmpty(dir(fullfile(rev, "part4_population*tmp*")));
            tc.verifyTrue(all(isfield(load(fullfile(folder, "part4_record.mat")).part4_record, ["key", "census", "code_sha256", "finished"])));
        end

        function two_column_pea_file_is_in_the_old_format(tc)
            % PEA 10 has 100 people inside and 300 outside: 0.25 and 0.75.
            % PEA 20 has 400 inside: 1 and 0. PEA 30 has none: 0 and 1. The
            % names, their order, and the shares are the old PEA_2Col file's
            s = struct(label="A", pts=[38.5 -98.5 10], status="protected", zone_km=50, off=[38.6 -98.5; 38.5 -98.4; 38.45 -98.55]);
            [rev, csd] = part4_test_folder_rev1(tc.Tmp, s);
            census = part4_test_census_rev1([1 38.5 -98.5 100 1 10; 2 45 -98.5 300 1 10; 3 38.6 -98.5 400 2 20; 4 30 -98.5 500 2 30]);
            out = tc.count(rev, csd, "census", census);
            for name = ["part2_distance_circle", "part2_turnoff_hull"]
                for old = ["PEA_2Col_", "PEA_", "UrbanArea_2Col_", "Zone_PEA_2Col_", "FREE_"]
                    tc.verifyTrue(isfile(fullfile(out.folder, name, old + name + "_5.xlsx")), old + name);
                end
            end
            t = readtable(fullfile(out.folder, "part2_distance_circle", "PEA_2Col_part2_distance_circle_5.xlsx"), TextType="string");
            tc.verifyEqual(string(t.Properties.VariableNames), ["PEA_Name", "PEA_Number", "PEA_Population", "Encumbered", "Unencumbered"]);
            tc.verifyEqual(t{:, 2:5}, [10 400 0.25 0.75; 20 400 1 0; 30 500 0 1]);
            tc.verifyEqual(t.PEA_Name, ["PEA 10"; "PEA 20"; "PEA 30"]);
        end

        function circle_is_on_the_ellipsoid(tc)
            % RT-124: the circle is 50 km from the antenna as Part 0
            % measures distance, on WGS84, at every point
            [rev, csd] = part4_test_folder_rev1(tc.Tmp, tc.two_sites());
            t = aggregate_zone_table_rev1(1, rev, csd);
            p = t.polygon{t.data_label1 == "A" & t.shape == "circle"};
            tc.verifyEqual(distance(38.5, -98.5, p(:, 1), p(:, 2), wgs84Ellipsoid("km")), repmat(50, height(p), 1), AbsTol=1e-6);
            tc.verifyGreaterThanOrEqual(height(p), 361);
            tc.verifyEqual(p(1, :), p(end, :), AbsTol=1e-9);
        end

        function several_antennas_take_the_hull_of_their_circles(tc)
            % Two antennas 0.2 degree of latitude apart (22.2 km), 50 km
            % each: the zone holds a point 60 km north of the south antenna
            % and none 60 km south of it
            s = tc.two_sites();
            s(1).pts = [38.5 -98.5 10; 38.7 -98.5 10];
            [rev, csd] = part4_test_folder_rev1(tc.Tmp, s);
            t = aggregate_zone_table_rev1(1, rev, csd);
            p = t.polygon{t.data_label1 == "A" & t.shape == "circle"};
            zone = polyshape(p(:, 2), p(:, 1));
            [north, ~] = reckon(38.5, -98.5, 60, 0, wgs84Ellipsoid("km"));
            [south, ~] = reckon(38.5, -98.5, 60, 180, wgs84Ellipsoid("km"));
            tc.verifyTrue(isinterior(zone, -98.5, north));
            tc.verifyFalse(isinterior(zone, -98.5, south));
            tc.verifyTrue(all(isinterior(zone, [-98.5; -98.5], [38.5; 38.7])));
        end

        function receivers_at_one_place_count_once(tc)
            % E6. A_DCS (50 km) and A_GRB (40 km) are at one place. Tracts
            % 1, 2, and 5 are inside both. Each receiver keeps its own row
            % and its own people. With the place named, the two count as
            % one zone, and the numbers are those of the first test. Without
            % it, tracts 1, 2, and 5 are under two zones or more: 1900
            s = tc.two_sites();
            s(3) = s(1);
            s(1).label = "A_DCS";
            s(3).label = "A_GRB";
            s(3).zone_km = 40;
            [rev, csd] = part4_test_folder_rev1(tc.Tmp, s);
            place = table(["A_DCS"; "B"; "A_GRB"], ["A"; "B"; "A"], VariableNames=["data_label1", "site_id"]);
            out = tc.count(rev, csd, "site_id", place);
            r = tc.row(out.summary, "part2_distance", "circle");
            tc.verifyEqual([r.encumbered_population, r.exclusive_population, r.overlap_population, r.uncovered_population], [5500 5300 200 800]);
            tc.verifyEqual([r.zones, r.sites], [2 3]);
            z = out.zones(out.zones.mitigation == "part2_distance", :);
            tc.verifyEqual(z.data_label1, ["A_DCS"; "B"; "A_GRB"]);
            tc.verifyEqual(z.site_id, ["A"; "B"; "A"]);
            tc.verifyEqual(z.population, [1900; 3800; 1900]);
            pea = sortrows(readtable(fullfile(out.folder, "part2_distance_circle", "pea_encumbrance.csv"), TextType="string"), "pea_number");
            tc.verifyEqual(pea.zone_ids, ["A;B"; "B"]);
            out = tc.count(rev, csd);                                        % no places: each receiver is its own
            r = tc.row(out.summary, "part2_distance", "circle");
            tc.verifyEqual([r.encumbered_population, r.exclusive_population, r.overlap_population, r.zones], [5500 3600 1900 3]);
            tc.verifyFalse(out.reused);                                    % the places are part of the key
        end

        function sites_without_a_zone_are_named(tc)
            % Q7 and E5. C isn't protected at the longest distance: its
            % search circle (64 km around 40.5 N, 98.5 W) holds tract 4, 800
            % people, as a lower bound in a row of its own. D failed in Part
            % 2, and E has no result. None of them is in the main total, and
            % each is named. F needs no zone: 0 people, and it is in the total
            s = tc.two_sites();
            s(3) = struct(label="C", pts=[40.5 -98.5 10], status="not_protected", zone_km=NaN, off=zeros(0, 2));
            s(4) = struct(label="D", pts=[39 -98 10], status="failed", zone_km=NaN, off=zeros(0, 2));
            s(5) = struct(label="E", pts=[39 -99 10], status="none", zone_km=NaN, off=zeros(0, 2));
            s(6) = struct(label="F", pts=[38.5 -98.1 10], status="no_zone_needed", zone_km=0, off=zeros(0, 2));
            [rev, csd] = part4_test_folder_rev1(tc.Tmp, s);
            out = tc.count(rev, csd);
            r = tc.row(out.summary, "part2_distance", "circle");
            tc.verifyEqual([r.encumbered_population, r.exclusive_population, r.overlap_population, r.uncovered_population], [5500 5300 200 800]);
            tc.verifyEqual(r.sites, 3);                                    % A, B, and F
            for name = ["C (not_protected)", "D (failed)", "E (no_result)"]
                tc.verifySubstring(r.sites_left_out, name);
            end
            low = tc.row(out.summary, "not_protected", "circle");
            tc.verifyFalse(low.in_total);
            tc.verifyEqual([low.encumbered_population, low.zones], [800 1]);
            tc.verifySubstring(low.note, "lower bound");
            z = out.zones;
            tc.verifyEqual(sort(unique(z.data_label1)), ["A"; "B"; "C"; "D"; "E"; "F"]);
            c = z(z.data_label1 == "C", :);
            tc.verifyEqual([c.mitigation, c.shape, c.status], ["not_protected", "circle", "not_protected"]);
            tc.verifyEqual([c.distance_km, c.population], [64 800]);
            tc.verifyFalse(c.in_total);
            tc.verifyEqual(z.status(z.data_label1 == "D"), "failed");
            tc.verifySubstring(z.note(z.data_label1 == "D"), "made-up error");
            tc.verifyEqual(z.status(z.data_label1 == "E"), "no_result");
            tc.verifyTrue(all(isnan(z.population(ismember(z.data_label1, ["D", "E"])))));       % not 0 people: unknown
            f = z(z.data_label1 == "F", :);
            tc.verifyEqual(f.population, zeros(height(f), 1));
            tc.verifyTrue(all(f.in_total));
            tc.verifyEqual(f.status(1), "no_zone_needed");
            text = string(fileread(fullfile(out.folder, "summary.csv")));
            tc.verifySubstring(text, "C (not_protected)");
        end

        function every_site_without_a_zone(tc)
            % Nothing to count in the main total, and no error
            s = struct(label="C", pts=[40.5 -98.5 10], status="not_protected", zone_km=NaN, off=zeros(0, 2));
            [rev, csd] = part4_test_folder_rev1(tc.Tmp, s);
            out = tc.count(rev, csd);
            tc.verifyEqual(out.summary.mitigation, "not_protected");
            tc.verifyEqual(out.summary.encumbered_population, 800);
        end

        function unchanged_zones_are_skipped(tc)
            % Q8. A second call reads the saved tables. A changed zone, or
            % tf_recalc, counts again
            [rev, csd] = part4_test_folder_rev1(tc.Tmp, tc.two_sites());
            first = tc.count(rev, csd);
            tc.verifyFalse(first.reused);
            file = fullfile(rev, "part4_population", "summary.csv");
            stamp = dir(file).datenum;
            pause(1.1);
            again = tc.count(rev, csd);
            tc.verifyTrue(again.reused);
            tc.verifyEqual(dir(file).datenum, stamp);
            tc.verifyEqual(again.summary, first.summary);
            tc.verifyEqual(again.zones, first.zones);
            redo = tc.count(rev, csd, "tf_recalc", true);
            tc.verifyFalse(redo.reused);
            tc.verifyEqual(redo.summary, first.summary);
            % A tower on A's turnoff list moves 0.02 degree. The number of
            % towers and the farthest one stay, and only the hull changes
            f = fullfile(rev, "A", "A_part2_result.mat");
            x = load(f);
            x.part2_result.turnoff_list_bs(2, 2) = -98.42;
            save(f, "-struct", "x");
            moved = tc.count(rev, csd);
            tc.verifyFalse(moved.reused);
            tc.verifyEqual(moved.zones(:, ["distance_km", "n_towers", "population"]), first.zones(:, ["distance_km", "n_towers", "population"]));
            % A's distance goes from 50 to 30 km: tracts 2 (34.8 km) and 5
            % (33.3 km) leave its zone. A holds 100, and one zone only is
            % 100 + 200 + 400 + 3200 = 3900
            f = fullfile(rev, "A", "A_part2_result.mat");
            x = load(f);
            x.part2_result.zone_km = 30;
            save(f, "-struct", "x");
            changed = tc.count(rev, csd);
            tc.verifyFalse(changed.reused);
            r = tc.row(changed.summary, "part2_distance", "circle");
            tc.verifyEqual([r.encumbered_population, r.exclusive_population, r.overlap_population], [3900 3900 0]);
            % A deleted output file: counted again
            delete(fullfile(rev, "part4_population", "part2_distance_circle", "pea_encumbrance.csv"));
            tc.verifyFalse(tc.count(rev, csd).reused);
            % Another census: counted again
            other = part4_test_census_rev1(tc.Tracts.*[1 1 1 2 1 1]); %#ok<NASGU> used in evalc
            [~, out] = evalc("part4_population_rev1(1, rev, csd, census=other, tf_maps=false)");
            tc.verifyFalse(out.reused);
            tc.verifyEqual(tc.row(out.summary, "part2_distance", "circle").encumbered_population, 7800);
        end

        function old_groups_do_not_stay(tc)
            % A file of an earlier count isn't left beside the new ones
            [rev, csd] = part4_test_folder_rev1(tc.Tmp, tc.two_sites());
            tc.count(rev, csd);
            stale = fullfile(rev, "part4_population", "30dB_hull");
            mkdir(stale);
            writelines("old", fullfile(stale, "zone_population.csv"));
            tc.count(rev, csd, "tf_recalc", true);
            tc.verifyFalse(isfolder(stale));
        end

        function bad_inputs_stop(tc)
            [rev, csd] = part4_test_folder_rev1(tc.Tmp, tc.two_sites());
            place = table(["A"; "B"; "Z"], ["A"; "B"; "Z"], VariableNames=["data_label1", "site_id"]);
            tc.verifyError(@() part4_population_rev1(1, rev, csd, census=part4_test_census_rev1(tc.Tracts), site_id=place(1, :)), "agg:Part4");   % B has no place
            f = fullfile(rev, "A", "A_part2_result.mat");
            x = load(f);
            x.part2_result.zone_km = NaN;                                  % protected, with no distance
            save(f, "-struct", "x");
            tc.verifyError(@() aggregate_zone_table_rev1(1, rev, csd), "agg:Part4");
            writelines("not a MAT-file", f);
            t = aggregate_zone_table_rev1(1, rev, csd);                    % a result that won't load: named, not counted
            tc.verifyEqual(t.status(t.data_label1 == "A"), "no_result");
        end

        function two_servers_on_one_folder(tc)
            pool = agg_test_pool_rev1(tc);
            [rev, csd] = part4_test_folder_rev1(tc.Tmp, tc.two_sites());
            census = part4_test_census_rev1(tc.Tracts);
            f = [parfeval(pool, @part4_population_rev1, 1, 1, rev, csd, census=census, tf_maps=false), ...
                parfeval(pool, @part4_population_rev1, 1, 1, rev, csd, census=census, tf_maps=false)];
            tc.addTeardown(@() cancel(f));
            a = fetchOutputs(f(1));
            b = fetchOutputs(f(2));
            tc.verifyEqual(a.summary, b.summary);
            tc.verifyEqual(tc.row(a.summary, "part2_distance", "circle").encumbered_population, 5500);
            tc.verifyEmpty(dir(fullfile(rev, "part4_population*tmp*")));
            tc.verifyTrue(tc.count(rev, csd).reused);                        % the folder is whole
        end

        % ---- On Part 2's own results
        function part2_zones_from_the_made_up_towers(tc)
            % Q6 and Q7. Part 2 runs on the made-up towers, then Part 4
            % counts a grid of made-up tracts, with no Part 3 result. The
            % circle's people equal a separate count by distance, and the
            % turnoff hull is inside the circle
            [rev, csd] = mc_test_folder_rev1(tc.Tmp, "Rev3", sites="K1");
            part2 = part2_aggregate_rev1(1, rev, 0, 0, csd);
            census = part4_test_census_rev1("grid");
            [~, out] = evalc("part4_population_rev1(1, rev, csd, census=census, tf_maps=false)");
            tc.verifyEqual(sort(out.summary.folder), ["part2_distance_circle"; "part2_turnoff_azimuth"; "part2_turnoff_hull"]);
            km = distance(38.5, -98.5, census.tracts(:, 2), census.tracts(:, 3), wgs84Ellipsoid("km"));
            near_edge = abs(km - part2.zone_km) < 0.05;                    % the polygon has a point for each degree: 0.002 km inside the true circle at 64 km
            circle = tc.row(out.summary, "part2_distance", "circle");
            in_circle = readtable(fullfile(out.folder, "part2_distance_circle", "tract_encumbrance.csv"));
            covered = ismember(census.tracts(:, 1), in_circle.tract_geoid);
            tc.verifyEqual(covered(~near_edge), km(~near_edge) <= part2.zone_km);
            tc.verifyLessThan(nnz(near_edge), 10);
            tc.verifyEqual(circle.encumbered_population, sum(census.tracts(covered, 4)));
            tc.verifyGreaterThan(circle.encumbered_population, 0);
            hull = tc.row(out.summary, "part2_turnoff", "hull");
            tc.verifyLessThanOrEqual(hull.encumbered_population, circle.encumbered_population);
            in_hull = readtable(fullfile(out.folder, "part2_turnoff_hull", "tract_encumbrance.csv"));
            tc.verifyTrue(all(ismember(in_hull.tract_geoid, in_circle.tract_geoid)));
            z = out.zones(out.zones.mitigation == "part2_turnoff" & out.zones.shape == "hull", :);
            tc.verifyEqual(z.n_towers, part2.n_off);
            tc.verifyLessThanOrEqual(z.distance_km, part2.zone_km);
        end
    end
end
