classdef test_part4_with_part3_rev1 < matlab.unittest.TestCase
    %TEST_PART4_WITH_PART3_REV1 Part 4 with Part 3's zones: one count for each mitigation tier.
    %   Checks Q6, Q7, and Q8 of the plan with Part 3
    %   results: first written by hand, with the six tracts of
    %   test_part4_population_rev1, then from Part 3 itself on the made-up
    %   towers of mc_test_folder_rev1. Needs matlab_single_entry.
    %   Run with: runtests('test_part4_with_part3_rev1')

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
        function [rev, csd] = hand_folder(tc)
            % Site A, 50 km: tracts 1, 2, and 5 are inside its circle (1900
            % people). Part 3, written by hand:
            %   off    a triangle 0.1 degree around the antenna: tract 1 (100)
            %   10 dB  a box from 38.4 to 38.9 N and 98.6 to 98.4 W: tracts
            %          1 and 5 (1700)
            %   3 dB   no towers, so no zone
            s = struct(label="A", pts=[38.5 -98.5 10], status="protected", zone_km=50, off=[38.6 -98.5; 38.5 -98.4; 38.45 -98.55]);
            [rev, csd] = part4_test_folder_rev1(tc.Tmp, s);
            tc.write_part3(rev, "mitigated", "made up A 50 3");
        end
        function write_part3(~, rev, status, part2_key)
            triangle = [38.6 -98.5; 38.4 -98.4; 38.4 -98.6; 38.6 -98.5];
            box = [38.4 -98.6; 38.4 -98.4; 38.9 -98.4; 38.9 -98.6; 38.4 -98.6];
            zones = table(["off"; "10dB"; "3dB"], [Inf; 10; 3], [2; 7; 7], [2; 5; 0], [11; 45; 45], {triangle; box; zeros(0, 2)}, ...
                {triangle; box; zeros(0, 2)}, VariableNames=["name", "mitigation_db", "n_towers", "n_tier", "max_km", "hull", "azimuth"]);
            if status == "skipped"
                zones = table();
            end
            part3_result = struct(site_label="A", status=status, zones=zones, record=struct(key="made up", part2_key=part2_key));
            save(fullfile(rev, "A", "A_part3_result.mat"), "part3_result");
        end
        function out = count(tc, rev, csd, census) %#ok<INUSD> used in evalc
            if nargin < 4
                census = part4_test_census_rev1(tc.Tracts); %#ok<NASGU> used in evalc
            end
            [~, out] = evalc("part4_population_rev1(1, rev, csd, census=census, tf_maps=false)");
        end
        function r = row(tc, t, mitigation, shape)
            r = t(t.mitigation == mitigation & t.shape == shape, :);
            tc.assertEqual(height(r), 1, "rows for " + mitigation + ", " + shape);
        end
    end

    methods (Test)
        function tiers_by_hand(tc)
            [rev, csd] = tc.hand_folder();
            out = tc.count(rev, csd);
            s = out.summary;
            tc.verifyEqual(s.mitigation + "_" + s.shape, ["part2_distance_circle"; "part2_turnoff_hull"; "part2_turnoff_azimuth"; ...
                "off_hull"; "off_azimuth"; "10dB_hull"; "10dB_azimuth"; "3dB_hull"; "3dB_azimuth"]);     % Part 2's distance leads
            tc.verifyEqual(s.source, [repmat("part2", 3, 1); repmat("part3", 6, 1)]);
            tc.verifyEqual(tc.row(s, "part2_distance", "circle").encumbered_population, 1900);
            tc.verifyEqual(tc.row(s, "off", "hull").encumbered_population, 100);
            tc.verifyEqual(tc.row(s, "10dB", "hull").encumbered_population, 1700);
            tc.verifyEqual(tc.row(s, "10dB", "azimuth").encumbered_population, 1700);
            % A tier with no towers: no zone, and nobody
            empty = tc.row(s, "3dB", "hull");
            tc.verifyEqual([empty.encumbered_population, empty.zones, empty.sites], [0 0 1]);
            % Q6: a larger reduction never covers more people than a smaller
            % one with towers, and none more than Part 2's circle
            tc.verifyLessThanOrEqual(tc.row(s, "off", "hull").encumbered_population, tc.row(s, "10dB", "hull").encumbered_population);
            tc.verifyLessThanOrEqual(tc.row(s, "10dB", "hull").encumbered_population, tc.row(s, "part2_distance", "circle").encumbered_population);
            z = out.zones(out.zones.source == "part3" & out.zones.shape == "hull", :);
            tc.verifyEqual(z.mitigation, ["off"; "10dB"; "3dB"]);
            tc.verifyEqual(z.mitigation_db, [Inf; 10; 3]);
            tc.verifyEqual(z.population, [100; 1700; 0]);
            tc.verifyEqual(z.n_towers, [2; 7; 7]);
            tc.verifyEqual(z.distance_km, [11; 45; 45]);
            for name = ["off_hull", "10dB_azimuth"]
                tc.verifyTrue(isfile(fullfile(out.folder, name, "pea_encumbrance.csv")), name);
                tc.verifyTrue(isfile(fullfile(out.folder, name + ".kml")), name);
            end
            tc.verifyFalse(isfile(fullfile(out.folder, "3dB_hull.kml")));  % nothing to draw
        end

        function part3_result_of_another_part2_is_left_out(tc)
            % Q7 and Q8. Part 2 ran again and Part 3 didn't: Part 3's zones
            % belong to the old distance, so they aren't counted, and the
            % note says what to do
            [rev, csd] = tc.hand_folder();
            first = tc.count(rev, csd);
            tc.write_part3(rev, "mitigated", "an older Part 2 result");
            out = tc.count(rev, csd);
            tc.verifyFalse(out.reused);
            tc.verifyEqual(unique(out.summary.source), "part2");
            tc.verifySubstring(out.zones.note(out.zones.mitigation == "part2_distance"), "run Part 3 again");
            tc.verifyFalse(isfolder(fullfile(out.folder, "off_hull")));    % the old count's files are gone
            tc.verifyEqual(height(first.summary), 9);
            % A skipped Part 3 (only 0 dB) has no zones, and needs no note
            tc.write_part3(rev, "skipped", "");
            out = tc.count(rev, csd);
            tc.verifyEqual(unique(out.summary.source), "part2");
            tc.verifyEqual(out.zones.note(out.zones.mitigation == "part2_distance"), "");
            % No Part 3 result at all
            delete(fullfile(rev, "A", "A_part3_result.mat"));
            tc.verifyEqual(tc.count(rev, csd).summary, out.summary);
        end

        function part3_zones_from_the_made_up_towers(tc)
            % Q6 and Q8 on Part 3's own result. Part 4 first counts Part 2's
            % zones. After Part 3 it counts again, with a row for each tier.
            % The tracts under a tier's hull are under the next tier's hull
            % too, and all are inside Part 2's distance plus 3 km
            [rev, csd] = mc_test_folder_rev1(tc.Tmp, "Rev3", sites="K1", run=struct(mitigation_dB=[0 10 20 30]));
            part2 = part2_aggregate_rev1(1, rev, 0, 0, csd);
            census = part4_test_census_rev1("grid");
            before = tc.count(rev, csd, census);
            tc.verifyEqual(unique(before.summary.source), "part2");
            part3 = part3_mitigation_rev1(1, rev, 0, 0, csd);
            tc.assertEqual(part3.status, "mitigated");
            out = tc.count(rev, csd, census);
            tc.verifyFalse(out.reused);
            tc.verifyEqual(out.summary(out.summary.source == "part2", :), before.summary);
            r = load(fullfile(rev, "K1", "K1_part3_result.mat")).part3_result;
            names = r.zones.name;
            tc.verifyEqual(out.summary.mitigation(out.summary.shape == "hull" & out.summary.source == "part3"), names);
            km = distance(38.5, -98.5, census.tracts(:, 2), census.tracts(:, 3), wgs84Ellipsoid("km"));
            previous = zeros(0, 1);
            people = zeros(numel(names), 1);
            for k = 1:numel(names)
                z = out.zones(out.zones.mitigation == names(k) & out.zones.shape == "hull", :);
                tc.verifyEqual([z.n_towers, z.distance_km], [r.zones.n_towers(k), r.zones.max_km(k)]);
                people(k) = tc.row(out.summary, names(k), "hull").encumbered_population;
                tc.verifyEqual(z.population, people(k));
                tract = readtable(fullfile(out.folder, names(k) + "_hull", "tract_encumbrance.csv"));
                [~, at] = ismember(tract.tract_geoid, census.tracts(:, 1));
                tc.verifyTrue(all(km(at) <= part2.zone_km + 3));           % also true for a hull that holds no tract center
                if ~r.zones.hull_from_azimuth(k)
                    tc.verifyTrue(all(ismember(previous, tract.tract_geoid)), names(k));
                    previous = tract.tract_geoid;
                end
            end
            tc.verifyGreaterThan(people(end), 0);
            tc.verifyTrue(tc.count(rev, csd, census).reused);
            % Part 4's folder isn't taken for a site: the next run's checks pass
            tc.verifyEmpty(check_rev_folder_ready_rev1(1, rev, stage="part2", tf_error=false));
            mkdir(fullfile(rev, "part4_population_tmp_0000"));             % as another server leaves it while it counts
            tc.verifyEmpty(check_rev_folder_ready_rev1(1, rev, stage="part1", tf_error=false));
        end
    end
end
