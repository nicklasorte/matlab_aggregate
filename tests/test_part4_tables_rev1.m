classdef test_part4_tables_rev1 < matlab.unittest.TestCase
    %TEST_PART4_TABLES_REV1 The old code's Excel tables, and the count for each protection phase.
    %   Made-up values. DRAFT//PRE-DECISIONAL.
    %   Three sites, 50 km each: A at 98.5 W, B at 97.7 W (70 km east), and C
    %   at 95 W (304 km east). Four tracts: 1 near A only, 2 between A and B
    %   (35 km from each), 3 near C only, and 4 near none.
    %   Run with: runtests('test_part4_tables_rev1')

    properties
        Tmp
        Tracts = [1 38.5 -98.6 100 1 10; 2 38.5 -98.1 200 1 10; 3 38.5 -95 400 2 20; 4 30 -98.5 300 3 30]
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
        function s = sites(~)
            off = [38.6 0; 38.5 0.1; 38.45 -0.05];
            s = struct(label="A", pts=[38.5 -98.5 10], status="protected", zone_km=50, off=off + [0 -98.5]);
            s(2) = struct(label="B", pts=[38.5 -97.7 10], status="protected", zone_km=50, off=off + [0 -97.7]);
            s(3) = struct(label="C", pts=[38.5 -95 10], status="protected", zone_km=50, off=off + [0 -95]);
        end
        function t = book(~, folder, name)
            t = readtable(fullfile(folder, name + ".xlsx"), TextType="string");
        end
    end

    methods (Test)
        function area_tables_have_the_old_columns_and_shares(tc)
            % PEA 10 (tracts 1 and 2, 300 people): 100 under one zone, 200
            % under two. PEA 20: all under one. PEA 30: none. Of the 1,000
            % people, 300 are free
            [rev, csd] = part4_test_folder_rev1(tc.Tmp, tc.sites()); %#ok<ASGLU> used in evalc
            [~, out] = evalc("part4_population_rev1(1, rev, csd, census=part4_test_census_rev1(tc.Tracts), tf_maps=false)");
            folder = fullfile(out.folder, "part2_distance_circle");
            tag = "part2_distance_circle_5";
            t = tc.book(folder, "PEA_2Col_" + tag);
            tc.verifyEqual(string(t.Properties.VariableNames), ["PEA_Name", "PEA_Number", "PEA_Population", "Encumbered", "Unencumbered"]);
            tc.verifyEqual(t.PEA_Name, ["PEA 10"; "PEA 20"; "PEA 30"]);
            tc.verifyEqual(t{:, 2:5}, [10 300 1 0; 20 400 1 0; 30 300 0 1]);
            t = tc.book(folder, "PEA_" + tag);
            tc.verifyEqual(string(t.Properties.VariableNames), ["PEA_Name", "PEA_Number", "PEA_Population", "XOR_Percentage", "Overlap_Percentage", "Available_Percentage"]);
            tc.verifyEqual(t{:, 4:6}, [1/3 2/3 0; 1 0 0; 0 0 1], AbsTol=1e-12);
            t = tc.book(folder, "UrbanArea_2Col_" + tag);
            tc.verifyEqual(string(t.Properties.VariableNames), ["UA_Name", "UA_Number", "UA_Population", "Encumbered", "Unencumbered"]);
            tc.verifyEqual(t{:, 2:5}, [1 300 1 0; 2 400 1 0; 3 300 0 1]);
            t = tc.book(folder, "Zone_PEA_2Col_" + tag);
            tc.verifyEqual(string(t.Properties.VariableNames), ["PEA_Name", "PEA_Number", "Zone_Location"]);
            tc.verifyEqual(t.Zone_Location, ["A, B"; "C"]);                % PEA 30 has no row
            t = tc.book(folder, "FREE_" + tag);
            tc.verifyEqual(string(t.Properties.VariableNames), "Percentage_Unencumbered");
            tc.verifyEqual(t{1, 1}, 0.3, AbsTol=1e-12);
        end

        function site_tables_have_the_old_layout(tc)
            % A: tracts 1 and 2, 300 people. B: tract 2, 200. C: tract 3,
            % 400. D needs no zone, so 0 km and 0 people
            s = tc.sites();
            s(4) = struct(label="D", pts=[45 -98.5 10], status="no_zone_needed", zone_km=0, off=zeros(0, 2));
            [rev, csd] = part4_test_folder_rev1(tc.Tmp, s); %#ok<ASGLU> used in evalc
            [~, out] = evalc("part4_population_rev1(1, rev, csd, census=part4_test_census_rev1(tc.Tracts), tf_maps=false)");
            for set = ["convex", "concave"]
                t = tc.book(out.folder, set + "_Base_Coordination_Dist_Pop_5");
                tc.verifyEqual(t.site, ["A"; "B"; "C"; "D"]);
                tc.verifyEqual(t{:, 2:3}, [50 300; 50 200; 50 400; 0 0]);
                pop = tc.book(out.folder, set + "_Coordination_All_Pop_5");
                tc.verifyEqual(string(pop.Properties.VariableNames), ["site", "part2_distance", "part2_turnoff"]);
                tc.verifyEqual(pop.part2_distance, [300; 200; 400; 0]);
                km = tc.book(out.folder, set + "_All_Miti_Coordination_Dist_5");
                far = distance(38.5, -98.5, 38.6, -98.5, wgs84Ellipsoid("km"));      % the farthest tower, 0.1 degree north
                tc.verifyEqual(km.part2_turnoff, [far; far; far; 0], AbsTol=1e-6);
                both = tc.book(out.folder, set + "_Coordination_Distances__Pop_5");
                tc.verifyEqual(both.site, ["A"; "A"; "B"; "B"; "C"; "C"; "D"; "D"]);
                tc.verifyEqual(both.part2_distance, [50; 300; 50; 200; 50; 400; 0; 0]);
            end
        end

        function phase_revs_is_an_input(tc)
            % Blank: none. A list, or one number
            v = agg_test_case_rev1("values", tc.Tmp);
            for q = {[], [21 22], 21}
                if ~isempty(q{1})
                    v.Run.phase_revs = q{1};
                end
                in = read_aggregate_workbook_rev1(1, agg_test_case_rev1("write", tc.Tmp, v));
                tc.verifyEqual(in.Run.phase_revs(:), q{1}(:));
            end
            % The runner names a folder that isn't there before it does any work
            mse = fileparts(fileparts(which("stable_hash_rev1")));
            tc.applyFixture(matlab.unittest.fixtures.EnvironmentVariableFixture("MATLAB_ITM_TERRAIN_DIR", tc.Tmp));
            run = {"workbook", fullfile(tc.Tmp, "w.xlsx"), "rev_folder", fullfile(tc.Tmp, "Rev9"), "matlab_single_entry", mse, "check_only", false, "stop_after", "part4"};
            tc.verifyError(@() run_aggregate_rev1(run{:}), "aggRun:Settings");
            tc.verifyFalse(isfolder(fullfile(tc.Tmp, "Rev9")));
        end

        function an_unprotected_site_keeps_a_blank_row(tc)
            s = tc.sites();
            s(2).status = "not_protected";
            [rev, csd] = part4_test_folder_rev1(tc.Tmp, s(1:2)); %#ok<ASGLU> used in evalc
            [~, out] = evalc("part4_population_rev1(1, rev, csd, census=part4_test_census_rev1(tc.Tracts), tf_maps=false)");
            t = tc.book(out.folder, "convex_Base_Coordination_Dist_Pop_5");
            tc.verifyEqual(t.site, ["A"; "B"]);
            tc.verifyEqual(t{:, 2:3}, [50 300; NaN NaN]);
        end

        function phases_count_the_sites_that_are_still_protected(tc)
            % A is in all three phases, B in two, and C in the first. C is in
            % another Rev folder. E isn't in either one. Phase 1: tracts 1 to
            % 3, 700. Phase 2: tracts 1 and 2, 300. Phase 3: also 300, now
            % under one zone, not two
            s = tc.sites();
            [a, csd_a] = part4_test_folder_rev1(fullfile(tc.Tmp, "a"), s(1:2));
            [b, csd_b] = part4_test_folder_rev1(fullfile(tc.Tmp, "b"), s(3));
            who = table(["A"; "B"; "C"; "E"], ["A"; "B"; "C"; "E"], [3; 2; 1; 1], VariableNames=["data_label1", "site_id", "last_phase"]);
            to = fullfile(tc.Tmp, "phases");
            census = part4_test_census_rev1(tc.Tracts);
            [~, out] = evalc("part4_phases_rev1(1, [a b], {csd_a, csd_b}, who, to, census=census, tf_maps=false)");
            r = out.summary(out.summary.mitigation == "part2_distance", :);
            tc.verifyEqual(r{:, ["phase", "places", "receivers", "encumbered_population", "overlap_population"]}, [1 3 3 700 200; 2 2 2 300 200; 3 1 1 300 0]);
            tc.verifyEqual(r.missing, ["E"; ""; ""]);
            for p = 1:3
                tc.verifyTrue(isfile(fullfile(to, "part4_phase" + p, "part2_distance_circle", "PEA_2Col_part2_distance_circle_phase" + p + ".xlsx")));
            end
            t = tc.book(to, "phases_summary");
            tc.verifyEqual(t.encumbered_population, out.summary.encumbered_population);
            % A second call reuses each phase, and one folder twice stops
            [~, again] = evalc("part4_phases_rev1(1, [a b], {csd_a, csd_b}, who, to, census=census, tf_maps=false)");
            tc.verifyTrue(all(arrayfun(@(q) q.part4.reused, again.phase)));
            % {} reads each folder's own cell_sim_data
            for q = {a, csd_a; b, csd_b}.'
                cell_sim_data = q{2};
                save(fullfile(q{1}, "cell_sim_data.mat"), "cell_sim_data");
            end
            [~, own] = evalc("part4_phases_rev1(1, [a b], {}, who, to, census=census, tf_maps=false)");
            tc.verifyEqual(own.summary, out.summary);
            tc.verifyError(@() part4_phases_rev1(1, [a a], {csd_a, csd_a}, who, to, census=census, tf_maps=false), "agg:Part4");
        end

        function each_receiver_with_no_place_is_its_own_place(tc)
            % A and B have a blank site_id, and C and D share a place: 3 places
            % for 4 receivers in phase 1. Only A and B are in phase 2
            s = tc.sites();
            s(4) = s(3);
            s(4).label = "D";
            [rev, csd] = part4_test_folder_rev1(tc.Tmp, s); %#ok<ASGLU> used in evalc
            who = table(["A"; "B"; "C"; "D"], [""; missing; "P"; "P"], [2; 2; 1; 1], VariableNames=["data_label1", "site_id", "last_phase"]); %#ok<NASGU>
            to = fullfile(tc.Tmp, "blank"); %#ok<NASGU>
            [~, out] = evalc("part4_phases_rev1(1, rev, {csd}, who, to, census=part4_test_census_rev1(tc.Tracts), tf_maps=false)");
            r = out.summary(out.summary.mitigation == "part2_distance", :);
            tc.verifyEqual([r.phase, r.places, r.receivers], [1 3 4; 2 2 2]);
        end
    end
end
