classdef test_merge_zones_rev1 < matlab.unittest.TestCase
    %TEST_MERGE_ZONES_REV1 The union of the aggregate and single-entry zones, with values worked out by hand.
    %   Each expected value is worked out by hand.
    %   Every zone is a box of latitude and longitude, so the areas in
    %   square degrees and the points inside are easy to work out.
    %   Run with: runtests('test_merge_zones_rev1')

    properties
        Tmp
        % As in test_part4_population_rev1: site A at 38.5 N, 98.5 W, B at 38.5 N, 97.7 W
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
        function p = box(lat, lon)
            p = [lat([1 2 2 1 1]).', lon([1 1 2 2 1]).'];
        end
        function a = aggregate(varargin)
            % One row for each {source, mitigation, db, shape, status, in_total, km, polygon}, all of site A
            a = cell2table(cell(0, 12), VariableNames=["data_label1", "site_id", "source", "mitigation", "mitigation_db", "shape", ...
                "status", "in_total", "distance_km", "n_towers", "polygon", "note"]);
            for k = 1:nargin
                r = varargin{k};
                a = [a; table("A", "A", string(r{1}), string(r{2}), r{3}, string(r{4}), string(r{5}), r{6}, r{7}, 5, r(8), "", ...
                    VariableNames=a.Properties.VariableNames)]; %#ok<AGROW>
            end
        end
        function s = single(varargin)
            % One row for each {db, status, km, polygon}, all of site A, with a 100 km search radius
            s = table();
            for k = 1:nargin
                r = varargin{k};
                s = [s; table("A", r{1}, string(r{2}), r{3}, 100, r(4), VariableNames=["data_label1", "mitigation_db", "status", "distance_km", "radius_km", "polygon"])]; %#ok<AGROW>
            end
        end
        function s = one_site()
            % Site A of the phases test: 50 km, and three towers off
            s = struct(label="A", pts=[38.5 -98.5 10], status="protected", zone_km=50, off=[38.6 -98.5; 38.5 -98.4; 38.45 -98.55]);
        end
        function z = one_zone(n_kept)
            z = table(0, 50, n_kept, {[38.4 -98.6; 40.6 -98.6; 40.6 -98.4; 38.4 -98.4]}, VariableNames=["mitigation_dB", "reliability", "n_kept", "convex"]);
        end
        function single_folder(rev, csd, zones)
            % zones: {label, table of mitigation_dB, reliability, n_kept, convex}
            [~, leaf] = fileparts(rev);
            for z = zones
                folder = fullfile(rev, z{1}{1});
                mkdir(folder);
                zones = z{1}{2}; % the file's variable name
                part2_digest = "made up " + z{1}{1}; %#ok<NASGU> saved below
                save(fullfile(folder, z{1}{1} + "_ITM_" + erase(leaf, "Rev") + "_zones.mat"), "zones", "part2_digest");
            end
            cell_sim_data = csd;
            save(fullfile(rev, "cell_sim_data.mat"), "cell_sim_data");
            single_entry_record_rev1(1, rev, cell_sim_data);
        end
    end

    methods (Test)
        function union_by_hand(tc)
            % Boxes 38 to 40 N by 100 to 98 W, and 39 to 41 N by 99 to 97 W:
            % 4 + 4 - 1 = 7 square degrees. The second case has one box in
            % the other, and the third the reverse
            none = zeros(0, 2);
            a = tc.box([38 40], [-100 -98]);
            c = {tc.box([39 41], [-99 -97]), 7, "both"; tc.box([38.5 39], [-99.5 -99]), 4, "aggregate"; tc.box([37 42], [-101 -96]), 25, "single_entry"; none, 4, "aggregate"};
            for k = 1:size(c, 1)
                t = merge_zones_rev1(1, tc.aggregate({"part2", "part2_distance", NaN, "circle", "protected", true, 40, a}), tc.single({0, "protected", 60, c{k, 1}}));
                p = t.polygon{1};
                tc.verifyEqual(area(polyshape(p(:, 2), p(:, 1))), c{k, 2}, AbsTol=1e-9);
                tc.verifyEqual(t.set_by, c{k, 3});
            end
            tc.verifyEqual([t.distance_km, t.aggregate_km, t.single_km], [60 40 60]);
        end

        function inside_the_union_is_inside_either_one(tc)
            % 20,000 random points, with a zone in two separate pieces too
            s = RandStream("mt19937ar", Seed=1);
            q = [37 + 6*rand(s, 20000, 1), -103 + 8*rand(s, 20000, 1)];
            a = [39 -99; 41.5 -98; 38.2 -96.4; 39 -99];
            for b = {[40.8 -99.5; 39.5 -97; 38 -101; 40.8 -99.5], tc.box([42 42.8], [-102 -101])}
                t = merge_zones_rev1(1, tc.aggregate({"part2", "part2_distance", NaN, "circle", "protected", true, 40, a}), tc.single({0, "protected", 60, b{1}}));
                in = @(p) inpolygon(q(:, 2), q(:, 1), p(:, 2), p(:, 1));
                tc.verifyEqual(in(t.polygon{1}), in(a) | in(b{1}));
                tc.verifyEqual(t.set_by, "both");
            end
        end

        function steps_line_up_by_need(tc)
            % A place that needs 15 dB still exceeds after 0 and 10 dB, so it
            % is in single entry's 0 and 10 dB zones. Merged, it is in "10 dB
            % or more" and "20 dB or more", and not in "30 dB or more". One
            % that needs 35 dB is in "off". Places: 15 dB at 39.5 N, 35 dB at
            % 38.5 N, both at 99 W. The aggregate's zones are somewhere else
            far = tc.box([44 45], [-90 -89]);
            s = tc.single({0, "protected", 60, tc.box([38 40], [-100 -98])}, {10, "protected", 60, tc.box([38 40], [-100 -98])}, ...
                {20, "protected", 50, tc.box([38 39], [-100 -98])}, {30, "protected", 50, tc.box([38 39], [-100 -98])});
            row = @(name, db) {"part3", name, db, "hull", "protected", true, 40, far};
            t = merge_zones_rev1(1, tc.aggregate(row("off", Inf), row("30dB", 30), row("20dB", 20), row("10dB", 10)), s);
            in = @(lat) cellfun(@(p) inpolygon(-99, lat, p(:, 2), p(:, 1)), t.polygon).';
            tc.verifyEqual(in(39.5), [false false true true]);
            tc.verifyEqual(in(38.5), [true true true true]);
            % A list that isn't even: 0, 3, 20. The 20 dB step takes the 3 dB zone
            s = tc.single({0, "protected", 60, tc.box([38 41], [-100 -98])}, {3, "protected", 60, tc.box([38 40], [-100 -98])}, {20, "protected", 50, tc.box([38 39], [-100 -98])});
            t = merge_zones_rev1(1, tc.aggregate(row("off", Inf), row("20dB", 20), row("3dB", 3)), s);
            tc.verifyEqual(cellfun(@(p) inpolygon(-99, 39.5, p(:, 2), p(:, 1)), t.polygon).', [false true true]);
            % "levels" rows are the towers that have to turn off when M dB is
            % all they can do: the same M dB zone
            t = merge_zones_rev1(1, tc.aggregate({"levels", "3dB", 3, "hull", "protected", true, 40, far}, {"levels", "20dB", 20, "hull", "protected", true, 40, far}), s);
            tc.verifyEqual(cellfun(@(p) inpolygon(-99, 39.5, p(:, 2), p(:, 1)), t.polygon).', [true false]);
            % Lists that differ stop
            tc.verifyError(@() merge_zones_rev1(1, tc.aggregate(row("off", Inf), row("10dB", 10)), s), "agg:Merge");
        end

        function status_by_rule(tc)
            z = tc.box([38 40], [-100 -98]);
            none = zeros(0, 2);
            circle = @(status, on, km, p) tc.aggregate({"part2", "part2_distance", NaN, "circle", status, on, km, p});
            want = @(status, on, by) {status, on, by};
            cases = {
                circle("protected", true, 40, z), tc.single({0, "no_zone_needed", 0, none}), want("protected", true, "aggregate")
                circle("no_zone_needed", true, 0, none), tc.single({0, "protected", 60, z}), want("protected", true, "single_entry")
                circle("no_zone_needed", true, 0, none), tc.single({0, "no_zone_needed", 0, none}), want("no_zone_needed", true, "")
                circle("protected", true, 40, z), tc.single({NaN, "no_result", NaN, none}), want("incomplete", false, "")
                tc.aggregate({"part2", "none", NaN, "none", "failed", false, NaN, none}), tc.single({0, "protected", 60, z}), want("incomplete", false, "")
                circle("not_protected", false, 100, z), tc.single({0, "no_zone_needed", 0, none}), want("radius_too_short", false, "aggregate")
                circle("protected", true, 91, z), tc.single({0, "protected", 60, z}), want("radius_too_short", false, "aggregate")
                circle("protected", true, 40, z), tc.single({0, "radius_too_short", 95, z}), want("radius_too_short", false, "aggregate")
                };
            for k = 1:size(cases, 1)
                t = merge_zones_rev1(1, cases{k, 1}, cases{k, 2});
                tc.verifyEqual({t.status, logical(t.in_total), t.set_by}, cases{k, 3}, "case " + k);
            end
            other = tc.single({0, "protected", 60, z});
            other.data_label1 = "B";
            tc.verifyError(@() merge_zones_rev1(1, circle("protected", true, 40, z), other), "agg:Merge");
            % The aggregate's own radius counts when the table has it: 95 km
            % is past 90% of single entry's 100 km, and not of 512 km
            a = circle("protected", true, 95, z);
            a.radius_km = 512;
            tc.verifyEqual(merge_zones_rev1(1, a, tc.single({0, "protected", 60, z})).status, "protected");
            tc.verifyError(@() merge_zones_rev1(1, circle("protected", true, 40, z), tc.single({0, "protected", 60, tc.box([38 40], [170 175])})), "agg:Merge");
        end

        function phases_count_the_union(tc)
            % A's circle of 50 km holds tracts 1, 2, and 5, and its outline
            % holds tract 1. Single entry's box, 38.4 to 40.6 N by 98.6 to
            % 98.4 W, holds 1, 4, and 5. B has no single-entry zone, and its
            % circle holds 2, 3, and 6.
            %   Phase 1, A and B: circles 1 to 6 = 6300. Outlines: A 1, 4, 5
            %   (2500) and B 3 (400) = 2900.
            %   Phase 2, only A: circle or box 1, 2, 4, 5 = 2700. Outline 2500
            % The box's farthest corner is 2.1 degrees north (2.1*111.03 =
            % 233.2 km) and 0.1 degree east (8.5 km): 233.3 km
            s = struct(label="A", pts=[38.5 -98.5 10], status="protected", zone_km=50, off=[38.6 -98.5; 38.5 -98.4; 38.45 -98.55]);
            s(2) = struct(label="B", pts=[38.5 -97.7 10], status="protected", zone_km=50, off=[38.6 -97.7; 38.4 -97.7]);
            [rev, csd] = part4_test_folder_rev1(tc.Tmp, s);
            one = csd;
            one(2:3, 3) = {512};
            b = tc.box([38.4 40.6], [-98.6 -98.4]);
            zone = @(kept) table([0; 0], [50; 10], [kept; 9], {b(1:4, :); tc.box([20 60], [-120 -70])}, VariableNames=["mitigation_dB", "reliability", "n_kept", "convex"]);
            folder = fullfile(tc.Tmp, "single_entry", "Rev7");
            tc.single_folder(folder, one, {{"A", zone(4)}, {"B", zone(0)}});
            q = zone_table_single_rev1(1, folder, one, 50);
            tc.verifyEqual(q.status, ["protected"; "no_zone_needed"]);
            tc.verifyEqual(q.distance_km, [233.3; 0], AbsTol=0.3);
            tc.verifyError(@() zone_table_single_rev1(1, folder, one, 20), "agg:Merge");

            who = table(["A"; "B"], ["A"; "B"], [2; 1], VariableNames=["data_label1", "site_id", "last_phase"]);
            census = part4_test_census_rev1(tc.Tracts);
            count = @(csd_a, varargin) part4_phases_rev1(1, rev, {csd_a}, who, fullfile(tc.Tmp, "merged"), "census", census, "tf_maps", false, "single_entry", folder, varargin{:});
            [~, out] = evalc("count(csd, single_reliability=50)");
            r = out.summary;
            people = @(shape) r.encumbered_population(r.shape == shape).';
            tc.verifyEqual(people("circle"), [6300 2700]);
            tc.verifyEqual(people("hull"), [2900 2500]);
            z = out.phase(1).part4.zones;
            tc.verifyEqual(z.set_by(z.shape == "circle"), ["both"; "aggregate"]);
            tc.verifyEqual(z.set_by(z.shape == "hull"), ["single_entry"; "aggregate"]);
            tc.verifyEqual(z.distance_km(z.shape == "circle"), [233.3; 50], AbsTol=0.3);
            % The same folder as an aggregate-only count: phase 2 gets the
            % columns of the merge, also where the union is the same (RT-317)
            to = fullfile(tc.Tmp, "same");
            swap = who;
            swap.last_phase = [1; 2];                            % phase 2 has only B, where single entry adds nothing
            [~, x] = evalc("part4_phases_rev1(1, rev, {csd}, swap, to, census=census, tf_maps=false)");
            tc.verifyFalse(ismember("set_by", string(x.phase(2).part4.zones.Properties.VariableNames)));
            [~, x] = evalc("part4_phases_rev1(1, rev, {csd}, swap, to, census=census, tf_maps=false, single_entry=folder, single_reliability=50)");
            tc.verifyTrue(ismember("set_by", string(x.phase(2).part4.zones.Properties.VariableNames)));
            % Without single entry, nothing changes: 1900 + 3800 - 200 = 5500
            [~, alone] = evalc("part4_phases_rev1(1, rev, {csd}, who, fullfile(tc.Tmp, ""alone""), census=census, tf_maps=false)");
            tc.verifyEqual(alone.summary.encumbered_population(alone.summary.shape == "circle").', [5500 1900]);
            % A percentage is needed, and an antenna that moved stops the merge
            tc.verifyError(@() count(csd), "agg:Merge");
            moved = csd;
            moved{2, 2} = [38.5 -98.5 12];
            tc.verifyError(@() count(moved, single_reliability=50), "agg:Merge");
            % Two single-entry folders, one receiver in each, give the same
            % zones, and the same receiver twice stops. So do handsets
            % beside towers
            two = [fullfile(tc.Tmp, "s", "Rev8"), fullfile(tc.Tmp, "s", "Rev9")];
            tc.single_folder(two(1), one([1 2], :), {{"A", zone(4)}});
            tc.single_folder(two(2), one([1 3], :), {{"B", zone(0)}});
            t = aggregate_zone_table_rev1(1, rev, csd);
            m = add_single_entry_rev1(1, t, {csd}, two, 50);
            tc.verifyEqual(m, add_single_entry_rev1(1, t, {csd}, folder, 50));
            tc.verifyError(@() add_single_entry_rev1(1, t, {csd}, [folder two(1)], 50), "agg:Merge");
            tc.verifyError(@() add_single_entry_rev1(1, t, {csd}, two(1), 50), "agg:Merge");
            eirp = @(c, dbm) [c, [{'bs_eirp_reductions'}; {dbm}; {dbm}]];
            tower = fullfile(tc.Tmp, "s", "Rev10");
            tc.single_folder(tower, eirp(one, 65), {{"A", zone(4)}, {"B", zone(0)}});
            tc.verifyEqual(height(add_single_entry_rev1(1, t, {eirp(csd, 65)}, tower, 50)), height(t));
            tc.verifyError(@() add_single_entry_rev1(1, t, {eirp(csd, 26)}, tower, 50), "agg:Merge");
        end

        function old_single_entry_is_incomplete(tc)
            % RT-312. Zones made at 100 K. Then both rows say 500 K, and
            % single entry isn't run again
            [rev, csd] = part4_test_folder_rev1(tc.Tmp, tc.one_site());
            csd{2, 3} = 512;                                     % the zone below reaches 233 km
            noise = @(k) [csd, {'Noise_TempK'; k}];
            f = fullfile(tc.Tmp, "s", "Rev7");
            tc.single_folder(f, noise(100), {{"A", tc.one_zone(4)}});
            t = aggregate_zone_table_rev1(1, rev, csd);
            m = add_single_entry_rev1(1, t, {noise(100)}, f, 50);
            tc.verifyEqual(unique(m.status), "protected");
            cell_sim_data = noise(500); %#ok<NASGU> saved
            save(fullfile(f, "cell_sim_data.mat"), "cell_sim_data");
            m = add_single_entry_rev1(1, t, {noise(500)}, f, 50);
            tc.verifyEqual(m.status, "incomplete");
            tc.verifySubstring(m.note, "older than its inputs");
            % Zones that aren't the recorded ones, and a folder with no record
            single_entry_record_rev1(1, f, noise(500));
            tc.verifyEqual(unique(add_single_entry_rev1(1, t, {noise(500)}, f, 50).status), "protected");
            part2_digest = "another run"; %#ok<NASGU> saved
            save(fullfile(f, "A", "A_ITM_7_zones.mat"), "part2_digest", "-append");
            tc.verifyEqual(zone_table_single_rev1(1, f, noise(500), 50).status, "out_of_date");
            movefile(fullfile(f, "A", "A_single_entry_record.mat"), fullfile(f, "A", "away.mat"));
            tc.verifyEqual(zone_table_single_rev1(1, f, noise(500), 50).status, "out_of_date");
        end

        function each_input_is_compared(tc)
            % RT-313 and RT-316. One column at a time: equal passes, a
            % difference stops, and so does a column on one side only
            [rev, csd] = part4_test_folder_rev1(tc.Tmp, tc.one_site());
            csd{2, 3} = 512;                                     % the zone below reaches 233 km
            t = aggregate_zone_table_rev1(1, rev, csd);
            c = {"FreqMHz", 1000, 1001; "Tpol", 1, 0; "tf_clutter", 3, 1; "in_ratio", -6, -10; "Noise_TempK", 100, 200; "rx_ant_gain_mb", 0, 3; ...
                "rx_bw_mhz", 1, 2; "fdr_dB", 5, 6; "X_POL_dB", 0, 10; "ant_diamter_m", 4, 5; "array_ant_pattern", [], [0 1]; "Sat_ID", {'E'}, {'W'}; ...
                "gs_azimuth", 100, 200; "gs_elevation", 30, 40; "bs_eirp_reductions", 65, 26};
            plain = fullfile(tc.Tmp, "p", "Rev7");
            tc.single_folder(plain, csd, {{"A", tc.one_zone(4)}});
            for k = 1:size(c, 1)
                with = @(v) [csd, {char(c{k, 1}); v}];
                f = fullfile(tc.Tmp, "s" + k, "Rev7");
                tc.single_folder(f, with(c{k, 2}), {{"A", tc.one_zone(4)}});
                tc.verifyEqual(unique(add_single_entry_rev1(1, t, {with(c{k, 2})}, f, 50).status), "protected", c{k, 1});
                tc.verifyError(@() add_single_entry_rev1(1, t, {with(c{k, 3})}, f, 50), "agg:Merge", c{k, 1});
                tc.verifyError(@() add_single_entry_rev1(1, t, {csd}, f, 50), "agg:Merge", c{k, 1});
                tc.verifyError(@() add_single_entry_rev1(1, t, {with(c{k, 2})}, plain, 50), "agg:Merge", c{k, 1});
            end
            % Another clutter setting passes only when the aggregate's row asks for it
            clutter = @(v) [csd, {'tf_clutter'; v}];
            f = fullfile(tc.Tmp, "c", "Rev7");
            tc.single_folder(f, clutter(0), {{"A", tc.one_zone(4)}});
            tc.verifyEqual(unique(add_single_entry_rev1(1, t, {[clutter(3), {'single_tf_clutter'; 0}]}, f, 50).status), "protected");
            tc.verifyError(@() add_single_entry_rev1(1, t, {[clutter(3), {'single_tf_clutter'; 1}]}, f, 50), "agg:Merge");
            tc.verifyError(@() add_single_entry_rev1(1, t, {clutter(3)}, f, 50), "agg:Merge");
            % Single entry clears the second criterion, so its value there says nothing
            second = @(v) [csd, {'second_in_ratio'; v}];
            f = fullfile(tc.Tmp, "s", "Rev7");
            tc.single_folder(f, second(NaN), {{"A", tc.one_zone(4)}});
            tc.verifyEqual(unique(add_single_entry_rev1(1, t, {second(NaN)}, f, 50).status), "protected");
            tc.verifyError(@() add_single_entry_rev1(1, t, {second(0)}, f, 50), "agg:Merge");
        end

        function site_without_an_aggregate_zone_has_steps(tc)
            % RT-314. B has Part 3 rows. A's aggregate needs no zone, so its
            % steps are single entry's zones alone: 10 dB takes the 0 dB zone,
            % and off takes the 10 dB zone
            wide = tc.box([38 40], [-100 -98]);
            small = tc.box([38 39], [-100 -99]);
            a = tc.aggregate({"part2", "part2_distance", NaN, "circle", "no_zone_needed", true, 0, zeros(0, 2)});
            b = tc.aggregate({"part3", "off", Inf, "hull", "protected", true, 40, wide}, {"part3", "10dB", 10, "hull", "protected", true, 40, wide});
            b.data_label1(:) = "B";
            s = tc.single({0, "protected", 60, wide}, {10, "protected", 50, small});
            sb = s;
            sb.data_label1(:) = "B";
            m = merge_zones_rev1(1, [a; b], [s; sb]);
            q = m(m.data_label1 == "A" & m.source == "part3" & m.shape == "hull", :);
            tc.verifyEqual(q.mitigation, ["off"; "10dB"]);
            tc.verifyEqual(q.polygon, {small; wide});
            tc.verifyEqual(q.status, ["protected"; "protected"]);
            tc.verifyEqual(q.n_towers, [0; 0]);
            tc.verifyEqual(nnz(m.data_label1 == "A" & m.shape == "azimuth"), 2);
            % Without Part 3 anywhere, there are no steps to add
            tc.verifyEqual(height(merge_zones_rev1(1, a, s)), 1);
            % A reduction that only single entry has stops (mutant m10)
            extra = tc.single({0, "protected", 60, wide}, {10, "protected", 50, small}, {20, "protected", 50, small});
            extra.data_label1(:) = "B";
            tc.verifyError(@() merge_zones_rev1(1, b, extra), "agg:Merge");
        end

        function levels_table_past_the_radius(tc)
            % RT-315. A table of levels has no circle
            z = tc.box([38 40], [-100 -98]);
            t = merge_zones_rev1(1, tc.aggregate({"levels", "0dB", 0, "hull", "protected", true, 40, z}), tc.single({0, "radius_too_short", 95, z}));
            tc.verifyEqual({t.status, logical(t.in_total)}, {"radius_too_short", false});
        end

        function single_table_by_hand(tc)
            % Mutants m7 and m8. Two antennas 1 degree of longitude apart at
            % 38.5 N, 98.5 W and 97.5 W. The zone's corners are at 38.4 and
            % 40.6 N, 98.6 and 98.4 W. From the first antenna, the farthest is
            % 2.1 degrees north and 0.1 east: 233.3 km. The second one is
            % farther from every corner. 233.3 km is 93% of 250 km, and 90% is 225
            csd = {'data_label1', 'base_protection_pts', 'sim_radius_km'; 'A', [38.5 -98.5 10; 38.5 -97.5 10], 512};
            f = fullfile(tc.Tmp, "s", "Rev7");
            tc.single_folder(f, csd, {{"A", tc.one_zone(4)}});
            t = zone_table_single_rev1(1, f, csd, 50);
            tc.verifyEqual(t.distance_km, 233.3, AbsTol=0.3);
            tc.verifyEqual(t.status, "protected");
            csd{2, 3} = 250;
            f = fullfile(tc.Tmp, "s", "Rev8");
            tc.single_folder(f, csd, {{"A", tc.one_zone(4)}});
            tc.verifyEqual(zone_table_single_rev1(1, f, csd, 50).status, "radius_too_short");
        end

        function kml_keeps_a_part_that_touches_a_corner(tc)
            % RT-318. Two boxes that share the corner 39 N, 99 W. The second one
            % is smaller, and its first corner is the shared one
            p = [tc.box([38 39], [-100 -99]); NaN NaN; tc.box([39 39.8], [-99 -98.2])];
            f = aggregate_zone_kml_rev1(1, table("z", {p}, VariableNames=["zone_id", "polygon"]), fullfile(tc.Tmp, "k.kml"));
            g = readgeotable(f).Shape;                           % one row or two, by release
            in = false(1, 4);
            for k = 1:numel(g)
                in = in | isinterior(g(k), geopointshape([38.5 39.5 38.5 39.5], [-99.5 -98.5 -98.5 -99.5]));
            end
            tc.verifyEqual(in, [true true false false]);
        end

        function kml_document_has_the_files_name(tc)
            % It was the temporary name, with a long random part
            f = aggregate_zone_kml_rev1(1, table("z", {tc.box([38 39], [-100 -99])}, VariableNames=["zone_id", "polygon"]), fullfile(tc.Tmp, "my_zones.kml"));
            name = string(regexp(fileread(f), "(?<=<name>).*?(?=</name>)", "match"));
            tc.verifyEqual(sort(name), ["my_zones", "z"]);
            d = dir(fullfile(tc.Tmp, "*my_zones*"));
            tc.verifyEqual(string({d.name}), "my_zones.kml");            % nothing temporary stays
        end
    end
end
