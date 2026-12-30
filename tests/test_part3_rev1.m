classdef test_part3_rev1 < matlab.unittest.TestCase
    %TEST_PART3_REV1 Part 3 on a made-up Rev folder: tiers, the check, zones, files, restarts, servers, and stale results.
    %   Checks M1, M4, and M7 to M12 of the plan.
    %   mc_test_folder_rev1 builds the folder with the real workbook reader,
    %   builder, and Part 0. The path loss is made up, so no terrain is
    %   used. Needs matlab_single_entry.
    %   Run with: runtests('test_part3_rev1')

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

    methods
        function [rev, csd] = folder(tc, varargin)
            % K1 with reductions of 0, 10, 20, and 30 dB, and Part 2 done.
            % Name-value pairs change Run values, and "points" and "name"
            run = struct(mitigation_dB=[0 10 20 30]);
            points = zeros(0, 3);
            name = "Rev3";
            for k = 1:2:numel(varargin)
                if varargin{k} == "points"
                    points = varargin{k + 1};
                elseif varargin{k} == "name"
                    name = varargin{k + 1};
                else
                    run.(varargin{k}) = varargin{k + 1};
                end
            end
            [rev, csd] = mc_test_folder_rev1(tc.Tmp, name, sites="K1", run=run, points=points);
            part2_aggregate_rev1(1, rev, 0, 0, csd);
        end
        function r = result(~, rev, label)
            if nargin < 3
                label = "K1";
            end
            r = load(fullfile(rev, label, label + "_part3_result.mat")).part3_result;
        end
        function r = part2(~, rev)
            r = load(fullfile(rev, "K1", "K1_part2_result.mat")).part2_result;
        end
        function d = chunks(~, rev)
            d = dir(fullfile(rev, "K1", "part3_*", "*_c*_of_*.mat"));
        end
        function same(tc, a, b)
            % Everything in two results that comes from the draws
            for f = ["status", "part2_zone_km", "reductions_db", "tier_towers", "n_off", "n_changed", "margin_used_db", "reduction", ...
                    "level_dbm", "pass", "over_limit_db", "fresh_level_dbm", "tried", "tier_n", "zones"]
                tc.verifyEqual(a.(f), b.(f), f);
            end
            tc.verifyEqual(a.record.key, b.record.key);
        end
        function protected_by_a_separate_sum(tc, rev, csd, r)
            % M4: the level of every set, antenna, and criterion, from the
            % site tables and a plain sum over the towers at their new EIRP
            [S, R, info] = mc_site_tables_rev1(1, rev, csd, "K1");
            key = mc_draw_key_rev1(1, R.base_seed, R.draw_rev, "K1", 1:info.mc_draw_sets);
            factor = ones(numel(S.id), 1);
            [found, row] = ismember(r.reduction.id, S.id);
            tc.assertTrue(all(found));
            factor(row) = 10.^(-r.reduction.reduction_db/10);              % 0 for off
            tc.verifySize(r.level_dbm, [size(S.dist_km, 2), numel(R.limit_dbm), info.mc_draw_sets]);
            for m = 1:info.mc_draw_sets
                P = mc_received_power_rev1(1, S, key(m), 2, 1:R.mc_size);
                agg = 10*log10(reshape(sum(P.*factor, 1), R.mc_size, []));
                for q = 1:numel(R.limit_dbm)
                    level = prctile(agg, R.percentile(q), 1);
                    tc.verifyEqual(r.level_dbm(:, q, m).', level, AbsTol=1e-9);
                    tc.verifyLessThanOrEqual(level, R.limit_dbm(q) + R.margin);
                end
            end
            tc.verifyTrue(all(r.pass));
        end
    end

    methods (Test)
        function one_folder_end_to_end(tc)
            [rev, csd] = tc.folder("mc_draw_sets", 2);
            t = part3_mitigation_rev1(1, rev, 0, 0, csd);
            r = tc.result(rev);
            p2 = tc.part2(rev);
            tc.verifyEqual(r.status, "mitigated");
            tc.verifyEqual(t.status, "mitigated");
            tc.verifyEqual(r.part2_zone_km, p2.zone_km);
            tc.verifyEqual(r.reductions_db.', [30 20 10 0]);
            tc.verifyEqual(r.tier_names, ["off", "30dB", "20dB", "10dB", "none"]);
            tc.protected_by_a_separate_sum(rev, csd, r);

            % The tiers hold every tower inside the zone, each once
            S = mc_site_tables_rev1(1, rev, csd, "K1");
            inside = S.dist_km <= p2.zone_km;
            tc.verifyEqual(r.n_inside, nnz(inside));
            tc.verifyEqual(sum(r.tier_towers), r.n_inside);
            tc.verifyEqual(r.n_off, r.tier_towers(1));
            tc.verifyEqual(r.n_changed, sum(r.tier_towers(1:4)));
            tc.verifyEqual(height(r.reduction), r.n_changed);
            tc.verifyTrue(all(ismember(r.reduction.id, S.id(inside))));    % no tower outside the zone changes
            tc.verifyTrue(all(ismember(r.reduction.reduction_db, [10 20 30 Inf])));
            tc.verifyEqual(nnz(isinf(r.reduction.reduction_db)), r.n_off);
            % M7: no more towers off than Part 2, for the same draws and margin
            tc.verifyEqual(r.tried.extra_db(1), 0);
            tc.verifyLessThanOrEqual(r.tried.n_off(1), numel(p2.off_id));
            tc.verifyGreaterThanOrEqual(r.margin_used_db, 0);
            tc.verifyEqual(r.move_list_margin_db, p2.move_list_margin + r.margin_used_db);
            % M8: a stronger tower inside never has a smaller reduction
            order = mc_turnoff_order_rev1(1, S);
            red = zeros(numel(S.id), 1);
            [~, row] = ismember(r.reduction.id, S.id);
            red(row) = r.reduction.reduction_db;
            tc.verifyTrue(issorted(red(order(inside(order))), "descend"));
            % The table of the run, and the record
            tc.verifyEqual([t.part2_zone_km, t.n_inside, t.n_off, t.n_changed, t.margin_used_db], ...
                [r.part2_zone_km, r.n_inside, r.n_off, r.n_changed, r.margin_used_db]);
            tc.verifyEqual(t.tier_towers{1}, r.tier_towers);
            for f = ["key", "part2_key", "reductions_db", "code_sha256", "code_files", "mc_size", "matlab"]
                tc.verifyTrue(isfield(r.record, f), f);
            end
            tc.verifyEqual(r.record.part2_key, p2.record.key);
            tc.verifyEmpty(dir(fullfile(rev, "**", "*.part.*")));
            tc.verifyNotEmpty(tc.chunks(rev));
        end

        function towers_outside_the_zone_do_not_change(tc)
            % A quieter run, so that Part 2's zone is well inside the 55 km
            % that the made-up towers reach. The towers outside it keep their
            % EIRP, aren't in any tier, and still count in the check
            [rev, csd] = tc.folder("bs_eirp_dbm_mhz", 18);
            part3_mitigation_rev1(1, rev, 0, 0, csd);
            r = tc.result(rev);
            S = mc_site_tables_rev1(1, rev, csd, "K1");
            inside = S.dist_km <= r.part2_zone_km;
            tc.assertEqual(r.status, "mitigated");
            tc.assertGreaterThan(nnz(~inside), 20, "the zone holds nearly every tower: lower the EIRP");
            tc.assertGreaterThan(r.n_changed, 0);
            tc.verifyEqual(r.n_inside, nnz(inside));
            tc.verifyEqual(sum(r.tier_towers), nnz(inside));
            tc.verifyEqual(r.tier_towers(end), nnz(inside) - r.n_changed);  % "none" counts towers inside only
            tc.verifyTrue(all(ismember(r.reduction.id, S.id(inside))));
            tc.verifyLessThanOrEqual(max(r.reduction.dist_km), r.part2_zone_km);
            tc.verifyLessThanOrEqual(max(r.zones.max_km), r.part2_zone_km);
            tc.protected_by_a_separate_sum(rev, csd, r);
        end

        function zones_of_the_tiers(tc)
            % M10: one zone for off and for each reduction above 0. A zone
            % holds every tower with that reduction or more, and the
            % antenna, so the zones are nested
            [rev, csd] = tc.folder();
            part3_mitigation_rev1(1, rev, 0, 0, csd, tf_maps=true);
            r = tc.result(rev);
            z = r.zones;
            tc.verifyEqual(z.name, ["off"; "30dB"; "20dB"; "10dB"]);
            tc.verifyEqual(z.mitigation_db, [Inf; 30; 20; 10]);
            tc.verifyEqual(z.n_towers, cumsum(r.tier_towers(1:4)).');
            tc.verifyEqual(z.n_tier, r.tier_towers(1:4).');
            tc.verifyTrue(issorted(z.max_km(z.n_towers > 0)));             % a tier with no towers has no distance (NaN)
            tc.verifyTrue(all(isnan(z.max_km(z.n_towers == 0))));
            tc.verifyLessThanOrEqual(z.max_km(end), r.part2_zone_km);
            t = r.reduction;
            previous = [];
            for k = 1:4
                if z.n_towers(k) == 0
                    tc.verifyEmpty(z.hull{k});                             % a tier with no towers has no zone
                    continue
                end
                hull = polyshape(z.hull{k}(:, 2), z.hull{k}(:, 1));
                in = t.reduction_db >= z.mitigation_db(k);
                tc.verifyEqual(nnz(in), z.n_towers(k));
                tc.verifyTrue(all(isinterior(hull, [t.longitude(in); -98.5], [t.latitude(in); 38.5])), z.name(k));
                tc.verifyTrue(z.hull_contains_rx(k) && z.hull_simple(k));
                tc.verifyNotEmpty(z.azimuth{k});
                if ~isempty(previous) && ~z.hull_from_azimuth(k)
                    tc.verifyTrue(all(isinterior(hull, previous(:, 2), previous(:, 1))), z.name(k) + " holds the zone before it");
                end
                if ~z.hull_from_azimuth(k)
                    previous = z.hull{k};
                end
            end
            % For viewing: one KML shape for each zone with towers, and a map
            kml = readgeotable(fullfile(rev, "K1", "K1_part3_zones.kml"));
            tc.verifyEqual(height(kml), 2*nnz(z.n_towers > 0) + 1);       % hull and azimuth zone of each, and Part 2's circle
            tc.verifyGreaterThan(dir(fullfile(rev, "K1", "K1_part3_map.png")).bytes, 1000);
            page = imread(fullfile(rev, "K1", "K1_part3_map.png"));        % a white page, also when MATLAB's theme is dark
            tc.verifyEqual(squeeze(page(1, 1, :)).', uint8([255 255 255]));
            % A site folder that lost its KML gets it again from the saved result
            delete(fullfile(rev, "K1", "K1_part3_zones.kml"));
            stamp = dir(fullfile(rev, "K1", "K1_part3_result.mat")).datenum;
            pause(1.1);
            part3_mitigation_rev1(1, rev, 0, 0, csd, tf_maps=true);
            tc.verifyTrue(isfile(fullfile(rev, "K1", "K1_part3_zones.kml")));
            tc.verifyEqual(dir(fullfile(rev, "K1", "K1_part3_result.mat")).datenum, stamp);
        end

        function zero_alone_skips_and_matches_part2(tc)
            % M1 on the folder: with reductions of 0 only, the list is Part
            % 2's off_id, tower for tower, with two sets of draws. Part 3
            % itself is skipped, as in the old wrapper
            [rev, csd] = tc.folder("mitigation_dB", 0, "mc_draw_sets", 2);
            t = part3_mitigation_rev1(1, rev, 0, 0, csd);
            tc.verifyEqual(t.status, "skipped");
            r = tc.result(rev);
            tc.verifyEqual(r.status, "skipped");
            tc.verifyEmpty(r.zones);
            tc.verifyEmpty(tc.chunks(rev));
            p2 = tc.part2(rev);
            [S, R, info] = mc_site_tables_rev1(1, rev, csd, "K1");
            key = mc_draw_key_rev1(1, R.base_seed, R.draw_rev, "K1", 1:info.mc_draw_sets);
            L = aggregate_mitigation_list_rev1(1, S, key, R, p2.zone_km, 0, 0);
            tc.verifyEqual(S.id(isinf(L.reduction_db)), p2.off_id);
            tc.verifyGreaterThan(numel(p2.off_id), 0);
            % And the check of that list gives Part 2's levels, to the last bit
            C = aggregate_mitigation_check_rev1(1, S, key, R, p2.zone_km, 0, ismember(S.id, p2.off_id));
            tc.verifyEqual(C.level_dbm, p2.zone_level_dbm);
            tc.verifyEqual(C.part2_level_dbm, p2.zone_level_dbm);
        end

        function two_antennas_two_criteria(tc)
            % M9. M4 holds, and each tower has the largest reduction that
            % any antenna's tiers give it
            [rev, csd] = tc.folder("points", [38.5 -98.5 12; 38.55 -98.4 12], "second_in_ratio", -12, "second_mc_percentile", 50, "mc_draw_sets", 2);
            part3_mitigation_rev1(1, rev, 0, 0, csd);
            r = tc.result(rev);
            tc.verifyEqual(r.status, "mitigated");
            tc.protected_by_a_separate_sum(rev, csd, r);
            tc.verifySize(r.tier_n, [2 4]);                                % antennas by tiers: off, 30, 20, 10 dB
            S = mc_site_tables_rev1(1, rev, csd, "K1");
            order = mc_turnoff_order_rev1(1, S);
            tier = [Inf 30 20 10];
            red = zeros(numel(S.id), 1);
            for a = 1:2
                rows = order(S.dist_km(order(:, a), a) <= r.part2_zone_km, a);     % strongest first, inside this antenna's distance
                own = [repelem(tier, r.tier_n(a, :)).'; zeros(numel(rows) - sum(r.tier_n(a, :)), 1)];
                red(rows) = max(red(rows), own);
            end
            tc.verifyEqual(sortrows([S.id(red > 0), red(red > 0)]), sortrows([r.reduction.id, r.reduction.reduction_db]));
            tc.verifyGreaterThan(nnz(any(r.tier_n > 0, 2)), 1);            % both antennas ask for something
        end

        function full_turnoff_is_skipped(tc)
            % tf_full_turnoff 1: Part 2 turns off every tower inside its
            % distance, so there is no list to share out (RT-214)
            [rev, csd] = tc.folder("tf_full_turnoff", 1);
            part3_mitigation_rev1(1, rev, 0, 0, csd);
            r = tc.result(rev);
            tc.verifyEqual(r.status, "skipped");
            tc.verifySubstring(r.notes, "tf_full_turnoff");
            tc.verifyEmpty(r.zones);
        end

        function sites_without_a_zone(tc)
            % A quiet site needs no zone, and a site that isn't protected
            % has no distance to work inside. Neither stops the run
            [rev, csd] = tc.folder("bs_eirp_dbm_mhz", -50);
            t = part3_mitigation_rev1(1, rev, 0, 0, csd);
            tc.verifyEqual(t.status, "no_zone_needed");
            tc.verifyEqual([t.n_off, t.n_changed], [0 0]);
            tc.verifyEmpty(tc.result(rev).zones);
            [rev, csd] = tc.folder("name", "Rev4", "min_binaray_spacing", 40, "bs_eirp_dbm_mhz", 60);
            t = part3_mitigation_rev1(1, rev, 0, 0, csd);
            tc.verifyEqual(t.status, "not_protected");
            tc.verifyTrue(isnan(t.n_off));
            tc.verifyEmpty(tc.chunks(rev));
        end

        % ---- The same answer (M11)
        function pool_run_equals_serial(tc)
            agg_test_pool_rev1(tc);
            [a, csd] = tc.folder();
            b = fullfile(tc.Tmp, "b", "Rev3");
            copyfile(a, b);
            part3_mitigation_rev1(1, a, 0, 0, csd);
            part3_mitigation_rev1(1, b, 1, 2, csd);
            tc.same(tc.result(b), tc.result(a));
        end

        function two_servers_on_one_folder(tc)
            pool = agg_test_pool_rev1(tc);
            [a, csd] = tc.folder();
            b = fullfile(tc.Tmp, "b", "Rev3");
            copyfile(a, b);
            f = [parfeval(pool, @part3_mitigation_rev1, 1, 1, b, 0, 0, csd), parfeval(pool, @part3_mitigation_rev1, 1, 1, b, 0, 0, csd)];
            tc.addTeardown(@() cancel(f));
            seen = 0;
            stop = tic;
            while ~all(string({f.State}) == "finished") && toc(stop) < 240      % a reader never sees a partial file
                d = tc.chunks(b);
                for k = 1:min(numel(d), 5)
                    x = load(fullfile(d(k).folder, d(k).name));
                    seen = seen + isfield(x, "value");
                end
                pause(0.05);
            end
            t = {fetchOutputs(f(1)), fetchOutputs(f(2))};
            tc.verifyGreaterThan(seen, 0);
            part3_mitigation_rev1(1, a, 0, 0, csd);
            tc.same(tc.result(b), tc.result(a));
            tc.verifyEqual(t{1}(:, ["data_label1", "status", "n_off", "n_changed", "margin_used_db"]), t{2}(:, ["data_label1", "status", "n_off", "n_changed", "margin_used_db"]));
            tc.verifyEqual(sort(string({tc.chunks(b).name})), sort(string({tc.chunks(a).name})));
            tc.verifyEmpty(dir(fullfile(b, "**", "*.part.*")));
        end

        function restart_keeps_finished_chunks(tc)
            % A killed run: the result is gone, half of the chunks are gone,
            % and some are cut short. The next run gives the first answer,
            % and doesn't write the chunks that were whole again
            [rev, csd] = tc.folder();
            part3_mitigation_rev1(1, rev, 0, 0, csd);
            r = tc.result(rev);
            d = tc.chunks(rev);
            full = string(fullfile({d.folder}, {d.name}));
            delete(fullfile(rev, "K1", "K1_part3_result.mat"));
            for k = 1:2:numel(full)
                delete(full(k));
            end
            damaged = full(2:4:end);
            for f = damaged
                id = fopen(f, "w");
                fwrite(id, 1:50);
                fclose(id);
            end
            kept = full(4:4:end);
            before = arrayfun(@(f) dir(f).datenum, kept);
            pause(1.1);
            part3_mitigation_rev1(1, rev, 0, 0, csd);
            tc.same(tc.result(rev), r);
            tc.verifyEqual(arrayfun(@(f) dir(f).datenum, kept), before);
            tc.verifyTrue(all(isfile(full)));
        end

        function chunk_count_changes_nothing(tc)
            [rev, csd] = tc.folder();
            r = part3_mitigation_site_rev1(1, rev, csd, "K1", save_result=false);
            q = part3_mitigation_site_rev1(1, rev, csd, "K1", save_result=false, num_chunks=7);
            tc.same(q, r);
            tc.verifyFalse(isfile(fullfile(rev, "K1", "K1_part3_result.mat")));
        end

        % ---- Stale results (M12)
        function finished_site_is_skipped_until_part2_changes(tc)
            [rev, csd] = tc.folder();
            part3_mitigation_rev1(1, rev, 0, 0, csd);
            file = fullfile(rev, "K1", "K1_part3_result.mat");
            old = dir(file).datenum;
            r = tc.result(rev);
            pause(1.1);
            part3_mitigation_rev1(1, rev, 0, 0, csd);
            tc.verifyEqual(dir(file).datenum, old);
            % tf_recalc starts over, and gives the same answer
            part3_mitigation_rev1(1, rev, 0, 0, csd, tf_recalc=true);
            tc.verifyGreaterThan(dir(file).datenum, old);
            tc.same(tc.result(rev), r);
            % The path loss changes by 6 dB, so Part 2's result changes.
            % Part 3 isn't told: it sees that Part 2's result is another one
            f = fullfile(rev, "K1", "ITM_pathloss_1_3_K1.mat");
            x = load(f);
            x.pathloss = x.pathloss + 6;
            save(f, "-struct", "x");
            f = fullfile(rev, "K1", "pathloss_0123456789ab_rx_1", "chunk_0123456789ab.mat");
            x = load(f);
            x.loss_db = x.loss_db + 6;
            save(f, "-struct", "x");
            part3_mitigation_rev1(1, rev, 0, 0, csd);                      % it runs Part 2 for the site first
            q = tc.result(rev);
            p2 = tc.part2(rev);
            tc.verifyNotEqual(q.record.part2_key, r.record.part2_key);
            tc.verifyEqual(q.record.part2_key, p2.record.key);
            tc.verifyEqual(q.part2_zone_km, p2.zone_km);
            tc.verifyLessThanOrEqual(q.n_changed, r.n_changed);
            tc.protected_by_a_separate_sum(rev, csd, q);
        end

        function changed_reductions_keep_parts_0_to_2(tc)
            % M12. The workbook's mitigation_dB goes from 0 10 20 30 to
            % 0 20. The Rev folder is updated (tf_recalculate in the
            % runner). Part 0 and Part 2 skip the site, because nothing
            % that they read changed, and Part 3 computes again
            [rev, csd] = tc.folder();
            part3_mitigation_rev1(1, rev, 0, 0, csd);
            first = tc.result(rev);
            watched = fullfile(rev, "K1", ["K1_part2_result.mat", "K1_sim_array_list_bs.mat", "K1_sim_inputs.mat", "ITM_pathloss_1_3_K1.mat"]);
            stamp = arrayfun(@(f) dir(f).datenum, watched);
            book = fullfile(tc.Tmp, "book_Rev3", "w.xlsx");
            names = string(readcell(book, Sheet="Run", Range="A:A"));
            writecell({'0 20'}, book, Sheet="Run", Range="B" + find(names == "mitigation_dB"));
            pause(1.1);
            tc.verifyError(@() init_aggregate_rev_folder_rev1(1, book, rev), "agg:RevFolder");     % a changed workbook needs the update
            built = init_aggregate_rev_folder_rev1(1, book, rev, tf_update=true);
            tc.verifyEqual(sort(built.updated), ["the site rows"; "the workbook"]);
            tc.verifyEqual(built.cell_sim_data(:, 1:end - 1), csd(:, 1:end - 1));      % only array_mitigation, the last column, changed
            tc.verifyEqual(built.cell_sim_data(:, end), {'array_mitigation'; [0 20]});
            tc.verifyEqual(load(fullfile(rev, "mitigation_dB.mat")).mitigation_dB, [0 20]);
            part0 = part0_sim_points_rev15(1, rev, built.cell_sim_data, built.towers);
            tc.verifyEqual(part0.status, "skipped");
            part2_aggregate_rev1(1, rev, 0, 0, built.cell_sim_data);
            tc.verifyEqual(arrayfun(@(f) dir(f).datenum, watched), stamp);
            t = part3_mitigation_rev1(1, rev, 0, 0, built.cell_sim_data);
            r = tc.result(rev);
            tc.verifyEqual(r.reductions_db.', [20 0]);
            tc.verifyEqual(r.tier_names, ["off", "20dB", "none"]);
            tc.verifyNotEqual(r.record.key, first.record.key);
            tc.verifyEqual(r.record.part2_key, first.record.part2_key);
            tc.verifyEqual(t.status, "mitigated");
            tc.protected_by_a_separate_sum(rev, built.cell_sim_data, r);
        end

        function part0_reset_clears_the_result(tc)
            [rev, csd] = tc.folder();
            part3_mitigation_rev1(1, rev, 0, 0, csd, tf_maps=true);
            part0_reset_part2_rev1(1, rev, "K1");
            tc.verifyEmpty(dir(fullfile(rev, "K1", "K1_part3_*")));
        end

        function key_covers_the_code(tc)
            % Part 2's key covers its own functions. Part 3's adds every
            % other function in src that one site's run uses
            src = [string(fullfile(fileparts(fileparts(mfilename("fullpath"))), "src")), string(fileparts(which("save_atomic_rev1")))];
            used = string(matlab.codetools.requiredFilesAndProducts(char(fullfile(src(1), "part3_mitigation_site_rev1.m"))));
            [where, name] = fileparts(used);
            [rev, csd] = tc.folder();
            r = part3_mitigation_site_rev1(1, rev, csd, "K1", save_result=false);
            p2 = tc.part2(rev);
            not_in_key = ["p2p_pinned_commit_rev1", "p2p_read_dependencies_rev1", "process_rand_stream_rev1", "p2_zone_checks_rev1"];   % The compiled app's commit, the order of the work, and a check that only warns
            tc.verifyEqual(sort([r.record.code_files; p2.record.code_files]), setdiff(name(ismember(where, src)), not_in_key).');
        end

        function bad_list_stops(tc)
            [rev, csd] = tc.folder();
            csd{2, string(csd(1, :)) == "array_mitigation"} = [10 20]; % no 0
            tc.verifyError(@() part3_mitigation_site_rev1(1, rev, csd, "K1"), "agg:Part3Inputs");
        end

        function failed_site_does_not_stop_the_others(tc)
            run = struct(mitigation_dB=[0 10 20 30]);
            [rev, csd] = mc_test_folder_rev1(tc.Tmp, "Rev3", run=run);
            part2_aggregate_rev1(1, rev, 0, 0, csd);
            f = fullfile(rev, "K2", "ITM_pathloss_1_3_K2.mat");
            x = load(f);
            x.part1_digest = 'an older run';
            save(f, "-struct", "x");
            tc.verifyError(@() part3_mitigation_rev1(1, rev, 0, 0, csd), "agg:Part3Failed");
            tc.verifyTrue(isfile(fullfile(rev, "K1", "K1_part3_result.mat")));
            e = fullfile(rev, "K2", "K2_part3_error.mat");
            tc.verifySubstring(string(load(e).part3_error), "part1_digest");
            x.part1_digest = 'made up';
            save(f, "-struct", "x");
            t = part3_mitigation_rev1(1, rev, 0, 0, csd);
            tc.verifyFalse(isfile(e));
            tc.verifyEqual(sort(t.data_label1), ["K1"; "K2"]);
            tc.verifyFalse(any(t.status == "failed"));
        end
    end
end
