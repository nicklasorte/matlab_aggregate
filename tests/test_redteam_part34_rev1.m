classdef test_redteam_part34_rev1 < matlab.unittest.TestCase
    %TEST_REDTEAM_PART34_REV1 Findings RT-210 to RT-217. Made-up values only.
    %   DRAFT//PRE-DECISIONAL.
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
        end
    end
    methods (TestMethodSetup)
        function temp(tc)
            tc.Tmp = string(tc.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
        end
    end
    methods (Test)
        function kml_covers_the_zone_not_the_rest_of_the_earth(tc)
            % RT-210. A 1 by 1 degree box, corners in either direction. It
            % is about 111 km by 87 km = 9.6e9 m^2. The Earth is 5.1e14 m^2
            ccw = [38 -98; 38 -97; 39 -97; 39 -98; 38 -98];
            for p = {ccw, flipud(ccw)}
                file = fullfile(tc.Tmp, "z.kml");
                aggregate_zone_kml_rev1(1, table("z", p, VariableNames=["zone_id", "polygon"]), file);
                s = readgeotable(file).Shape;
                tc.verifyTrue(isinterior(s, geopointshape(38.5, -97.5)), "the middle of the box is inside");
                tc.verifyFalse(isinterior(s, geopointshape(0, 0)), "0 N, 0 E is outside");
                tc.verifyFalse(contains(fileread(file), "innerBoundaryIs"));
            end
        end
        function changed_reductions_replace_the_kml_and_the_map(tc)
            % RT-211. The list goes from 0 10 20 30 to 0 5 15: tiers off, 15dB, 5dB
            [rev, csd] = mc_test_folder_rev1(tc.Tmp, "Rev3", sites="K1", run=struct(mitigation_dB=[0 10 20 30], bs_eirp_dbm_mhz=18));
            part2_aggregate_rev1(1, rev, 0, 0, csd);
            part3_mitigation_rev1(1, rev, 0, 0, csd, tf_maps=true);
            stamp = dir(fullfile(rev, "K1", "K1_part3_map.png")).datenum;
            csd{2, string(csd(1, :)) == "array_mitigation"} = [0 5 15];
            pause(1.1);
            part3_mitigation_rev1(1, rev, 0, 0, csd, tf_maps=true);
            r = load(fullfile(rev, "K1", "K1_part3_result.mat")).part3_result;
            has = r.zones.name(r.zones.n_towers > 0);
            names = string(readgeotable(fullfile(rev, "K1", "K1_part3_zones.kml")).Name);
            tc.verifyEqual(sort(names(endsWith(names, " hull"))), sort("K1 " + has + " hull"));
            tc.verifyGreaterThan(dir(fullfile(rev, "K1", "K1_part3_map.png")).datenum, stamp);
        end
        function a_site_without_part3_is_named_in_the_tier_rows(tc)
            % RT-213. Sites A and B have Part 2 zones. Only A has a Part 3
            % result, and B's Part 3 stopped
            s = struct(label="A", pts=[38.5 -98.5 10], status="protected", zone_km=50, off=[38.6 -98.5; 38.5 -98.4; 38.45 -98.55]);
            s(2) = struct(label="B", pts=[38.5 -97.7 10], status="protected", zone_km=50, off=[38.6 -97.7; 38.4 -97.7]);
            [rev, csd] = part4_test_folder_rev1(tc.Tmp, s); %#ok<ASGLU,NASGU> used in evalc
            box = {[38.4 -98.6; 38.4 -98.4; 38.9 -98.4; 38.9 -98.6; 38.4 -98.6]};
            zones = table("10dB", 10, 7, 7, 45, box, box, VariableNames=["name", "mitigation_db", "n_towers", "n_tier", "max_km", "hull", "azimuth"]);
            part3_result = struct(site_label="A", status="mitigated", zones=zones, record=struct(key="x", part2_key="made up A 50 3"));
            save(fullfile(rev, "A", "A_part3_result.mat"), "part3_result");
            part3_error = 'stopped';
            save(fullfile(rev, "B", "B_part3_error.mat"), "part3_error");
            [~, out] = evalc("part4_population_rev1(1, rev, csd, census=part4_test_census_rev1([1 38.5 -98.5 100 10 1; 2 38.5 -97.7 400 20 2]), tf_maps=false)");
            tier = out.summary(out.summary.mitigation == "10dB" & out.summary.shape == "hull", :);
            tc.verifySubstring(tier.sites_left_out, "B");
        end
        function changed_list_of_reductions_is_named(tc)
            % RT-213. The result is from 0 10, and the run file holds 0 20
            s = struct(label="A", pts=[38.5 -98.5 10], status="protected", zone_km=50, off=[38.6 -98.5; 38.5 -98.4; 38.45 -98.55]);
            [rev, csd] = part4_test_folder_rev1(tc.Tmp, s);
            box = {[38.4 -98.6; 38.4 -98.4; 38.9 -98.4; 38.9 -98.6; 38.4 -98.6]};
            zones = table("10dB", 10, 7, 7, 45, box, box, VariableNames=["name", "mitigation_db", "n_towers", "n_tier", "max_km", "hull", "azimuth"]);
            part3_result = struct(site_label="A", status="mitigated", reductions_db=[10; 0], zones=zones, record=struct(key="x", part2_key="made up A 50 3"));
            save(fullfile(rev, "A", "A_part3_result.mat"), "part3_result");
            for list = {[0 10], [0 20]}
                mitigation_dB = list{1};
                save(fullfile(rev, "mitigation_dB.mat"), "mitigation_dB");
                t = aggregate_zone_table_rev1(1, rev, csd);
                same = isequal(list{1}, [0 10]);
                tc.verifyEqual(any(t.mitigation == "10dB"), same);
                tc.verifyEqual(any(contains(t.note, "another list of reductions")), ~same);
            end
        end

        function mitigation_is_set_for_each_site(tc)
            % 2026-12-29: array_mitigation of cell_sim_data. K1 has
            % 0:10:30, not the run's 0 10 20, and K2 has 0, so it is skipped. In Part 4's tier rows, K2 is
            % counted in the note and isn't named as missing
            [rev, csd] = mc_test_folder_rev1(tc.Tmp, "Rev3", run=struct(mitigation_dB=[0 10 20], bs_eirp_dbm_mhz=18), array_mitigation=["0:10:30"; "0"; ""]);
            tc.verifyEqual(string(csd{1, end}), "array_mitigation");
            tc.verifyEqual(csd(2:end, end), {[0 10 20 30]; 0});
            tc.verifyEqual(sort(site_reductions_rev1(1, rev, csd, "K1")), [0 10 20 30]);
            tc.verifyEqual(site_reductions_rev1(1, rev, csd, "K2"), 0);
            part2_aggregate_rev1(1, rev, 0, 0, csd);
            t = part3_mitigation_rev1(1, rev, 0, 0, csd);
            tc.verifyEqual(t.status, ["mitigated"; "skipped"]);
            tc.verifySubstring(t.note(2), "array_mitigation");
            s = struct(label="A", pts=[38.5 -98.5 10], status="protected", zone_km=50, off=[38.6 -98.5; 38.5 -98.4; 38.45 -98.55]);
            s(2) = struct(label="B", pts=[38.5 -97.7 10], status="protected", zone_km=50, off=[38.6 -97.7; 38.4 -97.7; 38.5 -97.6]);
            [rev, csd] = part4_test_folder_rev1(tc.Tmp, s);
            csd(:, end + 1) = {'array_mitigation'; [0 10]; 0}; %#ok<NASGU> used in evalc
            box = {[38.4 -98.6; 38.4 -98.4; 38.9 -98.4; 38.9 -98.6; 38.4 -98.6]};
            zones = table("10dB", 10, 7, 7, 45, box, box, VariableNames=["name", "mitigation_db", "n_towers", "n_tier", "max_km", "hull", "azimuth"]);
            part3_result = struct(site_label="A", status="mitigated", reductions_db=[10; 0], zones=zones, record=struct(key="x", part2_key="made up A 50 3"));
            save(fullfile(rev, "A", "A_part3_result.mat"), "part3_result");
            [~, out] = evalc("part4_population_rev1(1, rev, csd, census=part4_test_census_rev1([1 38.5 -98.5 100 10 1; 2 38.5 -97.7 400 20 2]), tf_maps=false)");
            tier = out.summary(out.summary.mitigation == "10dB" & out.summary.shape == "hull", :);
            tc.verifyEqual(tier.sites_left_out, "");
            tc.verifySubstring(tier.note, "only the 1 site(s) with mitigation. 1 more");
            % By phase: both sites in phase 1, so it is at 0 dB. Phase 2 has
            % only A, so it has A's 10 dB zone, with a PEA table for it
            who = table(["A"; "B"], ["A"; "B"], [2; 1], VariableNames=["data_label1", "site_id", "last_phase"]); %#ok<NASGU> used in evalc
            to = fullfile(tc.Tmp, "phases");
            [~, p] = evalc("part4_phases_rev1(1, rev, {csd}, who, to, census=part4_test_census_rev1([1 38.5 -98.5 100 10 1; 2 38.5 -97.7 400 20 2]), tf_maps=false)");
            tc.verifyFalse(any(p.summary.phase == 1 & p.summary.source == "part3"));
            tc.verifyTrue(any(p.summary.phase == 2 & p.summary.mitigation == "10dB"));
            tc.verifyTrue(isfile(fullfile(to, "part4_phase2", "10dB_hull", "PEA_2Col_10dB_hull_phase2.xlsx")));
        end

        function a_changed_list_keeps_parts_0_to_2(tc)
            [rev, csd] = mc_test_folder_rev1(tc.Tmp, "Rev3", sites="K1", array_mitigation=["0"; ""; ""]);
            r = part2_aggregate_site_rev1(1, rev, csd, "K1");
            csd{2, end} = [0 10];
            again = part2_aggregate_site_rev1(1, rev, csd, "K1");
            tc.verifyEqual(again.record, r.record);
        end

        function handsets_skip_part3(tc)
            % RT-214. The row says ue_grid, and nothing else changes
            [rev, csd] = mc_test_folder_rev1(tc.Tmp, "Rev3", sites="K1", run=struct(mitigation_dB=[0 10]));
            csd{2, string(csd(1, :)) == "tx_source"} = 'ue_grid';
            r = part3_mitigation_site_rev1(1, rev, csd, "K1", save_result=false);
            tc.verifyEqual(r.status, "skipped");
            tc.verifySubstring(r.notes, "handsets");
        end

        function circle_across_180_degrees_stops(tc)
            % RT-215. 200 km around 52 N, 179 W reaches 178 E
            s = struct(label="A", pts=[52 -179 10], status="protected", zone_km=200, off=[52.1 -179; 52 -178.9; 51.9 -179.1]);
            [rev, csd] = part4_test_folder_rev1(tc.Tmp, s);
            tc.verifyError(@() aggregate_zone_table_rev1(1, rev, csd), "agg:Part4");
        end

        function towers_near_either_antenna_are_inside(tc)
            % RT-216. Two antennas 0.4 degree apart. A tower is inside when
            % either antenna is close enough, and its distance is to the
            % nearest one
            [rev, csd] = mc_test_folder_rev1(tc.Tmp, "Rev3", sites="K1", points=[38.5 -98.5 10; 38.9 -98.5 10], run=struct(mitigation_dB=[0 10 20 30], bs_eirp_dbm_mhz=18));
            part2 = part2_aggregate_rev1(1, rev, 0, 0, csd);
            r = part3_mitigation_site_rev1(1, rev, csd, "K1");
            S = mc_site_tables_rev1(1, rev, csd, "K1");
            in = S.dist_km <= part2.zone_km;
            tc.assertGreaterThan(nnz(any(in, 2)), nnz(all(in, 2)));       % the case tells the two rules apart
            tc.verifyEqual(r.n_inside, nnz(any(in, 2)));
            [~, k] = ismember(r.reduction.id, S.id);
            tc.verifyEqual(r.reduction.dist_km, min(S.dist_km(k, :), [], 2));
            % A changed function never meets an old chunk: the code is in the key
            p2 = load(fullfile(rev, "K1", "K1_part2_result.mat")).part2_result;
            expected = arrayfun(@(k) string(stable_hash_rev1({char(k), char(r.record.code_sha256)})), p2.record.set_key);
            tc.verifyEqual(r.record.set_key, expected);
        end

        function farthest_tower_is_from_its_nearest_antenna(tc)
            % RT-216. Antennas at 98.5 W and 97.5 W, and three towers 0.1
            % degree or less from the second one: 11.1 km at most, not 87
            z = mitigation_zone_rev1(1, [38.5 -98.5 10; 38.5 -97.5 10], [38.6 -97.5; 38.5 -97.45; 38.45 -97.5]);
            tc.verifyEqual(z.max_km, distance(38.5, -97.5, 38.6, -97.5, wgs84Ellipsoid("km")), AbsTol=1e-9);
        end

        function a_place_has_the_zones_of_all_its_receivers(tc)
            % RT-216. At one place, the first receiver has 5 km and the
            % second 50 km. The tract 0.3 degree north, 33 km away, is
            % inside the second one only
            off = [38.6 -98.5; 38.5 -98.4; 38.45 -98.55];
            s = struct(label="A_DCS", pts=[38.5 -98.5 10], status="protected", zone_km=5, off=off);
            s(2) = struct(label="A_GRB", pts=[38.5 -98.5 10], status="protected", zone_km=50, off=off);
            [rev, csd] = part4_test_folder_rev1(tc.Tmp, s); %#ok<ASGLU,NASGU> used in evalc
            place = table(["A_DCS"; "A_GRB"], ["A"; "A"], VariableNames=["data_label1", "site_id"]); %#ok<ASGLU,NASGU> used in evalc
            [~, out] = evalc("part4_population_rev1(1, rev, csd, site_id=place, census=part4_test_census_rev1([1 38.5 -98.5 100 10 1; 2 38.8 -98.5 400 20 2]), tf_maps=false)");
            tc.verifyEqual(out.summary.encumbered_population(1), 500);
        end

        function an_old_temporary_folder_is_removed(tc)
            % RT-217. Two days old goes; a new one might be another server's
            s = struct(label="A", pts=[38.5 -98.5 10], status="protected", zone_km=50, off=[38.6 -98.5; 38.5 -98.4; 38.45 -98.55]);
            [rev, csd] = part4_test_folder_rev1(tc.Tmp, s); %#ok<ASGLU,NASGU> used in evalc
            name = fullfile(rev, "part4_population_tmp_" + ["old", "new"]);
            for f = name
                mkdir(f);
            end
            java.io.File(char(name(1))).setLastModified(java.lang.System.currentTimeMillis() - 2*86400*1000);
            evalc("part4_population_rev1(1, rev, csd, census=part4_test_census_rev1([1 38.5 -98.5 100 10 1]), tf_maps=false)");
            tc.verifyEqual(isfolder(name), [false true]);
        end

        function a_hole_stays_a_hole(tc)
            % RT-210. A 2 by 2 degree box with a 1 by 1 hole, in either direction
            box = [38 -99; 38 -97; 40 -97; 40 -99; 38 -99];
            hole = [38.5 -98.5; 38.5 -97.5; 39.5 -97.5; 39.5 -98.5; 38.5 -98.5];
            for h = {hole, flipud(hole)}
                file = fullfile(tc.Tmp, "h.kml");
                aggregate_zone_kml_rev1(1, table("z", {[box; NaN NaN; h{1}]}, VariableNames=["zone_id", "polygon"]), file);
                s = readgeotable(file).Shape;
                tc.verifyEqual([isinterior(s, geopointshape(39, -98)), isinterior(s, geopointshape(38.2, -98)), isinterior(s, geopointshape(0, 0))], [false true false]);
            end
        end
    end
end
