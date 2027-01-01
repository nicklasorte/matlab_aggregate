classdef test_union_zones_rev1 < matlab.unittest.TestCase
    %TEST_UNION_ZONES_REV1 KML files by location and PEA tables of the union, with values worked out by hand.
    %   Run with: runtests('test_union_zones_rev1')

    properties
        Tmp
        % As in test_merge_zones_rev1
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

    methods (Static)
        function c = areas()
            % One PEA over everything, one urban area, and one tract
            all = [30 -110; 50 -110; 50 -90; 30 -90; 30 -110];
            c = struct(tracts=[1 38.5 -98.5 100 10 1]);
            c.ua = {};
            c.pea = {'All', 1, all, 100, [40 -100]};
            c.ua_boundary = {'Town', 10, all, 100, [40 -100], [38.5 -98.5], 100};
            c.tract_boundary = {all};
        end
        function p = box(lat, lon)
            p = [lat([1 2 2 1 1]).', lon([1 1 2 2 1]).'];
        end
    end

    methods (Test)
        function kml_and_people_by_hand(tc)
            % A and C are at one location, "Hill", and B is at another one. The
            % boundaries of the towers that turn off: A holds tract 1, C is the
            % same as A, and B holds tract 3. Single entry: A's box, 38.4 to
            % 40.6 N by 98.6 to 98.4 W, holds 1, 4, and 5. B and C have none.
            %   Phase 1 (all): 1, 3, 4, 5 = 100 + 400 + 800 + 1600 = 2900
            %   Phase 2 (C): 1 = 100
            % PEA 1 has tracts 1, 2, and 5 (1900 people), and PEA 2 has 3, 4,
            % and 6 (4400). In phase 1, 1700 and 1200 are inside
            off = [38.6 -98.5; 38.5 -98.4; 38.45 -98.55];
            s = struct(label="A", pts=[38.5 -98.5 10], status="protected", zone_km=50, off=off);
            s(2) = struct(label="B", pts=[38.5 -97.7 10], status="protected", zone_km=50, off=[38.6 -97.7; 38.4 -97.7]);
            s(3) = struct(label="C", pts=[38.5 -98.5 10], status="protected", zone_km=50, off=off);
            [rev, csd] = part4_test_folder_rev1(tc.Tmp, s);
            save_csd(rev, csd);
            one = csd;
            one(2:4, 3) = {512};
            single = fullfile(tc.Tmp, "single_entry", "Rev5");
            b = tc.box([38.4 40.6], [-98.6 -98.4]);
            for k = 1:3
                label = string(one{k + 1, 1});
                mkdir(fullfile(single, label));
                zones = table(0, 50, 4*(k == 1), {b(1:4, :)}, VariableNames=["mitigation_dB", "reliability", "n_kept", "convex"]);
                part2_digest = "made up"; 
                save(fullfile(single, label, label + "_ITM_5_zones.mat"), "zones", "part2_digest");
            end
            save_csd(single, one);
            single_entry_record_rev1(1, single, one);
            who = table(["A"; "B"; "C"], ["hill"; ""; "hill"], ["Hill"; "Lake"; "Hill"], ["X"; "Y"; "Z"], [1; 1; 2], ...
                VariableNames=["data_label1", "site_id", "location_name", "service", "last_phase"]);
            [~, u] = evalc("union_zones_rev1(1, rev, single, who, 50, census=part4_test_census_rev1(tc.Tracts), area_census=tc.areas(), tf_maps=false)");
            tc.verifyEqual(u.summary{:, ["phase", "places", "receivers", "encumbered_population"]}, [1 2 3 2900; 2 1 1 100]);
            tc.verifyEqual(unique(u.zones.shape), "hull");      % the boundary, no circle
            pea = readtable(fullfile(rev, "union", "part4_phase1", "part2_turnoff_hull", "pea_encumbrance.csv"));
            pea = sortrows(pea, "pea_number");
            tc.verifyEqual(pea.encumbered_population.', [1700 1200]);

            % The workbook of each phase: Hill and Lake are over the PEA in
            % phase 1, and only Hill in phase 2
            tc.verifyEqual([u.areas.phase], [1 2]);
            t = readtable(u.areas(1).file, Sheet="PEAs", TextType="string", VariableNamingRule="preserve");
            tc.verifyEqual(t.("Zone names"), "Hill; Lake");
            t = readtable(u.areas(2).file, Sheet="PEAs", TextType="string", VariableNamingRule="preserve");
            tc.verifyEqual(t.("Zone names"), "Hill");

            [~, name, ext] = fileparts(u.kml);
            tc.verifyEqual(name + ext, ["phase1_part2_turnoff.kml"; "phase2_part2_turnoff.kml"]);
            g = readgeotable(u.kml(1));
            tc.verifyEqual(sort(string(g.Name)), ["Hill"; "Lake"]);
            h = g(string(g.Name) == "Hill", :);
            tc.verifyTrue(all(isinterior(h.Shape, geopointshape([38.5 40.5 38.8], [-98.5 -98.5 -98.5]))));
            tc.verifyFalse(any(isinterior(h.Shape, geopointshape([38.5 38.5], [-98.1 -97.7]))));
            tc.verifySubstring(string(h.Description), "Receivers: X, Z. Farthest edge: 233 km");
            tc.verifyEqual(string(readgeotable(u.kml(2)).Name), "Hill");
        end

        function names_and_unfinished_receivers(tc)
            % Two locations with one name get their site_id. A receiver with no
            % finished result is left out with a warning
            z = tc.box([38 39], [-100 -99]);
            T = table(["A"; "B"; "C"], ["protected"; "protected"; "incomplete"], [50; 60; NaN], [50; 10; NaN], [20; 60; NaN], {z; z + [2 0]; zeros(0, 2)}, ...
                VariableNames=["data_label1", "status", "distance_km", "aggregate_km", "single_km", "polygon"]);
            who = table(["A"; "B"; "C"], ["s1"; "s2"; "s3"], ["Town"; "Town"; "Farm"], VariableNames=["data_label1", "site_id", "location_name"]);
            t = tc.verifyWarning(@() location_zones_rev1(1, T, who), "agg:Merge");
            tc.verifyEqual(t.zone_id, ["Town (s1)"; "Town (s2)"]);
            tc.verifyEqual(t.polygon, {z; z + [2 0]});
            tc.verifyEqual(t.description(2), "Farthest edge: 60 km (aggregate 10 km, single entry 60 km)");
            tc.verifyError(@() location_zones_rev1(1, T([1 1], :), who), "agg:Merge");
        end

        function a_finished_union_doesnt_stop_the_next_run(tc)
            % The results folders of an earlier run stay out of the report. A
            % folder that nobody knows is in it, once
            rev = fullfile(tc.Tmp, "Rev1");
            for name = ["union", "part4_population", "part4_phases", "mystery"]
                mkdir(fullfile(rev, name));
            end
            r = check_rev_folder_ready_rev1(1, rev, tf_error=false);
            tc.verifyEqual(r.where(contains(r.problem, "isn't a site")), "mystery");
        end

        function runner_asks_for_what_the_union_needs(tc)
            % An aggregate workbook, a part that stops too early, and a
            % percentage that single entry doesn't have: all stop before a file
            % is written
            mse = fileparts(fileparts(which("stable_hash_rev1")));
            tc.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(fileparts(fileparts(mfilename("fullpath"))), "examples")));
            alone = make_example_workbook_rev1(fullfile(tc.Tmp, "a"));
            both = make_example_workbook_rev1(fullfile(tc.Tmp, "b"), "both");
            go = @(book, varargin) run_aggregate_rev1("workbook", book, "rev_folder", fullfile(tc.Tmp, "r", "Rev1"), "terrain_folder", tc.Tmp, ...
                "matlab_single_entry", mse, "tf_union", true, varargin{:});
            tc.verifyError(@() quiet(go, alone, "stop_after", "part4"), "aggRun:Settings");
            tc.verifyError(@() quiet(go, both, "stop_after", "part2"), "aggRun:Settings");
            tc.verifyError(@() quiet(go, both, "stop_after", "part4", "union_reliability", 20), "aggRun:Settings");
            quiet(go, both, "stop_after", "part4");              % check_only is the default
            tc.verifyFalse(isfolder(fullfile(tc.Tmp, "r")));
        end
    end
end

function save_csd(folder, cell_sim_data) %#ok<INUSD> saved
save(fullfile(folder, "cell_sim_data.mat"), "cell_sim_data");
end

function quiet(f, varargin) %#ok<INUSD> used in evalc
evalc("f(varargin{:})");
end
