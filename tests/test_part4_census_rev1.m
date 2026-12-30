classdef test_part4_census_rev1 < matlab.unittest.TestCase
    %TEST_PART4_CENSUS_REV1 Part 4 with the real census files of census_2020_dataset (tiger2023).
    %   Checks Q1 and Q3 of the plan. The files are
    %   public. The zones here are made up. Filtered when the dataset isn't
    %   beside matlab_single_entry, where setup_p2p_rev1 puts it.
    %   Run with: runtests('test_part4_census_rev1')

    properties
        Tmp
    end

    methods (TestClassSetup)
        function paths(tc)
            p = agg_test_case_rev1("paths");
            tc.assumeNotEmpty(p, "matlab_single_entry not found");
            census = fullfile(fileparts(fileparts(p(3))), "census_2020_dataset", "data", "tiger2023");
            tc.assumeTrue(isfile(fullfile(census, "Cascade_new_full_census_2023_UA.mat")), "census_2020_dataset isn't beside matlab_single_entry");
            for f = [census, p]
                tc.applyFixture(matlab.unittest.fixtures.PathFixture(f));
            end
        end
    end
    methods (TestMethodSetup)
        function temp(tc)
            tc.Tmp = string(tc.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
        end
    end

    methods (Test)
        function census_files_are_the_pinned_ones(tc)
            % Q1. The dataset's published totals: 85,529 tracts, 2,633 urban
            % areas, 416 PEAs, 331,449,281 people in the 50 states and DC
            % (the 2020 Census count), and 335,073,176 with Puerto Rico and
            % the Island Areas
            [c, info] = part4_census_rev1(1);
            tc.verifyEqual(size(c.tracts, 1), 85529);
            tc.verifyEqual([size(c.ua, 1), size(c.pea, 1)], [2633 416]);
            tc.verifyEqual(sum(c.tracts(:, 4)), 335073176);
            tc.verifyEqual(sum(c.tracts(floor(c.tracts(:, 1)/1e9) <= 56, 4)), 331449281);
            tc.verifyEqual(info.release, "tiger2023");
            tc.verifyEqual(height(info.files), 3);
            tc.verifyTrue(all(strlength(info.files.sha256) == 64));
            tc.verifyEqual(info.files.sha256, info.files.expected_sha256);
        end

        function another_file_stops(tc)
            % A census file that isn't the pinned one, first on the path
            copyfile(which("Cascade_new_full_census_2023_UA.mat"), tc.Tmp);
            f = fullfile(tc.Tmp, "Cascade_new_full_census_2023_UA.mat");
            x = load(f);
            x.new_full_census_2020(1, 4) = x.new_full_census_2020(1, 4) + 1;
            save(f, "-struct", "x");
            tc.applyFixture(matlab.unittest.fixtures.PathFixture(tc.Tmp));
            tc.verifyError(@() part4_census_rev1(1), "agg:Part4Census");
        end

        function same_people_as_the_old_step(tc)
            % Q3. Three made-up zones of 80 km: two that overlap, in Kansas,
            % and one apart, in Missouri. The old step's own functions make
            % the union, the overlap, and the part under one zone only as
            % polygons (polymerge_multi_miti_rev1), then list the tracts in
            % each (census2020_xor_poly_miti_rev2), then add up each urban
            % area and PEA. Part 4 counts the zones over each tract center.
            % The lists and the people are the same
            s = struct(label="Z1", pts=[38.5 -98.5 10], status="protected", zone_km=80, off=[38.6 -98.5; 38.5 -98.4; 38.45 -98.55]);
            s(2) = struct(label="Z2", pts=[38.8 -97.4 10], status="protected", zone_km=80, off=[38.9 -97.4; 38.8 -97.3; 38.75 -97.45]);
            s(3) = struct(label="Z3", pts=[38.6 -92.2 10], status="protected", zone_km=80, off=[38.7 -92.2; 38.6 -92.1; 38.55 -92.25]);
            [rev, csd] = part4_test_folder_rev1(tc.Tmp, s);
            [~, out] = evalc("part4_population_rev1(1, rev, csd, tf_maps=false)");
            t = aggregate_zone_table_rev1(1, rev, csd);
            t = t(t.shape == "circle", :);
            zones = cell(3, 2);
            for k = 1:3
                zones{k, 2} = {NaN, t.polygon{k}};
            end
            [~, old] = evalc("old_step(zones)");
            folder = fullfile(out.folder, "part2_distance_circle");
            tract = readtable(fullfile(folder, "tract_encumbrance.csv"));
            tc.verifyGreaterThan(nnz(tract.zone_count >= 2), 5);           % the zones do overlap
            tc.verifyEqual(sort(tract.tract_geoid(tract.zone_count == 1)), sort(old.one));
            tc.verifyEqual(sort(tract.tract_geoid(tract.zone_count >= 2)), sort(old.more));
            ua = readtable(fullfile(folder, "urban_area_encumbrance.csv"));
            pea = readtable(fullfile(folder, "pea_encumbrance.csv"));
            tc.verifyEqual([ua.exclusive_population, ua.overlap_population], old.ua(:, 1:2));
            tc.verifyEqual([pea.exclusive_population, pea.overlap_population], old.pea(:, 1:2));
            % The old files give shares of each area's people
            tc.verifyEqual(ua.exclusive_population./ua.population, old.ua(:, 4), AbsTol=1e-12);
            tc.verifyEqual(pea.overlap_population./pea.population, old.pea(:, 5), AbsTol=1e-12);
            tc.verifyGreaterThan(nnz(pea.encumbered_population), 2);
            r = out.summary(out.summary.mitigation == "part2_distance", :);
            tc.verifyEqual(r.total_population, 335073176);
            tc.verifyEqual(r.uncovered_population, 335073176 - sum(tract.population));
        end
    end
end

function old = old_step(zones)
% The old step's functions, as they are in matlab_single_entry's lib
[~, ~, overlap, one] = polymerge_multi_miti_rev1(1, zones, 0);
lists = census2020_xor_poly_miti_rev2(1, 0, one, overlap);
old.one = lists{1, 1};
old.more = lists{1, 2};
old.ua = cell2mat(reshape(urban_area_impact_overlap_xor_2020_rev2(1, 0, lists), [], 6));
old.pea = cell2mat(reshape(pea_impact_overlap_xor_2020_rev2(1, 0, lists), [], 6));
end
