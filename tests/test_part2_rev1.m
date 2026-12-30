classdef test_part2_rev1 < matlab.unittest.TestCase
    %TEST_PART2_REV1 Part 2 on a made-up Rev folder: files, restarts, servers, Rev numbers, and draw_rev.
    %   mc_test_folder_rev1 builds the folder with the real workbook reader,
    %   builder, and Part 0. The path loss is made up, so no terrain is used.
    %   Needs matlab_single_entry.
    %   Run with: runtests('test_part2_rev1')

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
        function r = result(~, rev, label)
            r = mc_test_one_set_rev1(load(fullfile(rev, label, label + "_part2_result.mat")).part2_result);
        end
        function same(tc, a, b)
            % The parts of two results that hold numbers from the draws
            for f = ["status", "zone_km", "distance_km", "n_off", "level_dbm", "pass", "visited_km", "off_id"]
                tc.verifyEqual(a.(f), b.(f), f);
            end
        end
        function d = chunks(~, rev)
            d = dir(fullfile(rev, "K1", "part2_*", "*_c*_of_*.mat"));     % "*_c*.mat" also finds some temporary files, by chance
        end
    end

    methods (Test)
        function tf_recalc_starts_from_scratch(tc)
            % Every chunk and the result are damaged so that a reuse would
            % show: the saved zone is changed to 1 km, under the same key.
            % Without tf_recalc the saved result comes back; with it, the
            % first answer does, because the draws are the same
            [rev, csd] = mc_test_folder_rev1(tc.Tmp, "Rev3", sites="K1");
            first = part2_aggregate_rev1(1, rev, 0, 0, csd);
            file = fullfile(rev, "K1", "K1_part2_result.mat");
            s = load(file);
            s.part2_result.zone_km = 64;
            save(file, "-struct", "s");
            tc.verifyNotEqual(part2_aggregate_rev1(1, rev, 0, 0, csd).zone_km, first.zone_km);
            d = dir(fullfile(rev, "K1", "part2_*"));
            writelines("old", fullfile(d(1).folder, d(1).name, "old_chunk.txt"));
            tc.verifyEqual(part2_aggregate_rev1(1, rev, 0, 0, csd, tf_recalc=true), first);
            tc.verifyEmpty(dir(fullfile(rev, "K1", "part2_*", "old_chunk.txt")));
        end

        function one_folder_end_to_end(tc)
            [rev, csd] = mc_test_folder_rev1(tc.Tmp, "Rev3");
            t = part2_aggregate_rev1(1, rev, 0, 0, csd);
            tc.verifyEqual(sort(t.data_label1), ["K1"; "K2"]);
            r = tc.result(rev, "K1");
            tc.verifyEqual(r.status, "protected");
            tc.verifyGreaterThan(r.zone_km, 1);
            tc.verifyLessThan(r.zone_km, 64);
            tc.verifyEqual(t.zone_km(t.data_label1 == "K1"), r.zone_km);
            % P7: at the zone the percentile meets the limit; one step in it doesn't
            at = r.distance_km == r.zone_km;
            tc.verifyLessThanOrEqual(r.level_dbm(at, :), r.limit_dbm);
            tc.verifyEqual(r.zone_km - max(r.visited_km(r.visited_km < r.zone_km)), 1);
            tc.verifyGreaterThan(r.level_dbm(r.distance_km == r.zone_km - 1, :), r.limit_dbm);
            % The list: IDs in the site's tower file, inside the zone
            bs = load(fullfile(rev, "K1", "K1_sim_array_list_bs.mat")).sim_array_list_bs;
            g = load(fullfile(rev, "K1", "K1_tx_geometry.mat")).tx_geometry;
            [ok, row] = ismember(r.off_id, bs(:, 5));
            tc.verifyTrue(all(ok));
            tc.verifyLessThanOrEqual(g.dist_km(row), r.zone_km);
            tc.verifyEqual(numel(r.off_id), r.n_off(at));
            tc.verifyEqual(r.turnoff_list_bs, bs(sort(row), :));
            % The record
            for f = ["draw_text", "draw_rev", "base_seed", "seed", "stream_base", "mc_size", "key", "part1_digest", "code_sha256", "code_files", "mc_draw_sets", "matlab", "computer"]
                tc.verifyTrue(isfield(r.record, f), f);
            end
            tc.verifyEqual([r.record.draw_rev, r.record.base_seed, r.record.mc_size], [3 7 100]);
            % The folder still passes the ready check, and holds no temporary file
            tc.verifyEmpty(check_rev_folder_ready_rev1(1, rev, stage="part2", tf_error=false));
            tc.verifyEmpty(dir(fullfile(rev, "**", "*.part.mat")));
        end

        % ---- The same answer (P3, P4)
        function pool_run_equals_serial(tc)
            agg_test_pool_rev1(tc);
            [a, csd] = mc_test_folder_rev1(fullfile(tc.Tmp, "a"), "Rev3");
            b = fullfile(tc.Tmp, "b", "Rev3");
            copyfile(a, b);
            part2_aggregate_rev1(1, a, 0, 0, csd);
            part2_aggregate_rev1(1, b, 1, 2, csd);
            for site = ["K1", "K2"]
                tc.verifyEqual(tc.result(b, site), tc.result(a, site));
            end
        end
        function chunk_count_and_look_ahead_change_nothing(tc)
            [a, csd] = mc_test_folder_rev1(tc.Tmp, "Rev3", sites="K1");
            [r, folder] = part2_aggregate_site_rev1(1, a, csd, "K1", save_result=false);
            r = mc_test_one_set_rev1(r);
            q = mc_test_one_set_rev1(part2_aggregate_site_rev1(1, a, csd, "K1", save_result=false, num_chunks=64));
            tc.same(q, r);
            tc.verifyNotEmpty(dir(fullfile(folder, "*_c064_of_064.mat")));
            q = mc_test_one_set_rev1(part2_aggregate_site_rev1(1, a, csd, "K1", save_result=false, look_ahead=1));
            tc.verifyEqual([q.zone_km; q.visited_km], [r.zone_km; r.visited_km]);
            tc.verifyEqual(q.off_id, r.off_id);
        end
        function two_servers_on_one_folder(tc)
            pool = agg_test_pool_rev1(tc);
            [a, csd] = mc_test_folder_rev1(fullfile(tc.Tmp, "a"), "Rev3");
            b = fullfile(tc.Tmp, "b", "Rev3");
            copyfile(a, b);
            f = [parfeval(pool, @part2_aggregate_rev1, 1, 1, b, 0, 0, csd), parfeval(pool, @part2_aggregate_rev1, 1, 1, b, 0, 0, csd)];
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
            part2_aggregate_rev1(1, a, 0, 0, csd);
            for site = ["K1", "K2"]
                tc.verifyEqual(tc.result(b, site), tc.result(a, site));
            end
            tc.verifyEqual(sortrows(t{1}(:, ["data_label1", "zone_km", "n_off"])), sortrows(t{2}(:, ["data_label1", "zone_km", "n_off"])));
            tc.verifyEqual(sort(string({tc.chunks(b).name})), sort(string({tc.chunks(a).name})));
            tc.verifyEmpty(dir(fullfile(b, "**", "*.part.mat")));
        end
        function rev_number_sets_the_draws(tc)
            [a, csd] = mc_test_folder_rev1(fullfile(tc.Tmp, "a"), "Rev3", sites="K1");
            [b, csd_b] = mc_test_folder_rev1(fullfile(tc.Tmp, "b"), "Rev3", sites="K1");       % the same number somewhere else
            [c, csd_c] = mc_test_folder_rev1(tc.Tmp, "Rev4", sites="K1");
            [d, csd_d] = mc_test_folder_rev1(tc.Tmp, "Rev5", sites="K1", run=struct(draw_rev=3));
            part2_aggregate_rev1(1, a, 0, 0, csd);
            part2_aggregate_rev1(1, b, 0, 0, csd_b);
            part2_aggregate_rev1(1, c, 0, 0, csd_c);
            part2_aggregate_rev1(1, d, 0, 0, csd_d);
            r = tc.result(a, "K1");
            tc.same(tc.result(b, "K1"), r);
            tc.same(tc.result(d, "K1"), r);
            tc.verifyEqual(tc.result(d, "K1").record.draw_rev, 3);
            other = tc.result(c, "K1");
            both = intersect(other.distance_km, r.distance_km);
            tc.verifyTrue(all(other.level_dbm(ismember(other.distance_km, both)) ~= r.level_dbm(ismember(r.distance_km, both))));
        end
        function draw_rev_must_be_whole(tc)
            tc.verifyError(@() mc_test_folder_rev1(tc.Tmp, "Rev3", run=struct(draw_rev=2.5)), "agg:Workbook");
        end

        % ---- The full curve (P6)
        function search_equals_the_full_curve(tc)
            [rev, csd] = mc_test_folder_rev1(tc.Tmp, "Rev3", sites="K1");
            r = mc_test_one_set_rev1(part2_aggregate_site_rev1(1, rev, csd, "K1", save_result=false));
            q = mc_test_one_set_rev1(part2_aggregate_site_rev1(1, rev, csd, "K1", save_result=false, tf_full_curve=true));
            tc.verifyEmpty(r.curve);
            tc.verifyEqual(q.curve.distance_km, (0:64).');
            [~, k] = ismember(r.distance_km, q.curve.distance_km);
            tc.verifyEqual(q.curve.level_dbm(k, :), r.level_dbm);
            tc.verifyEqual(q.curve.n_off(k), r.n_off);
            tc.verifyEqual(q.curve.pass(k), r.pass);
            tc.same(q, r);
            % The smallest distance where it and every larger one pass
            last_fail = find(~q.curve.pass, 1, "last");
            tc.verifyEqual(q.curve.zone_km, q.curve.distance_km(last_fail + 1));
        end

        % ---- Restarts (P8)
        function restart_keeps_finished_chunks(tc)
            [rev, csd] = mc_test_folder_rev1(tc.Tmp, "Rev3", sites="K1");
            part2_aggregate_rev1(1, rev, 0, 0, csd);
            r = tc.result(rev, "K1");
            d = tc.chunks(rev);
            full = string(fullfile({d.folder}, {d.name}));
            delete(fullfile(rev, "K1", "K1_part2_result.mat"));
            for k = 1:2:numel(full)
                delete(full(k));
            end
            damaged = full(2:4:end);
            for f = damaged
                id = fopen(f, "w");                        % cut short, as by a lost drive
                fwrite(id, 1:50);
                fclose(id);
            end
            kept = full(4:4:end);
            before = arrayfun(@(f) dir(f).datenum, kept);
            pause(1.1);
            part2_aggregate_rev1(1, rev, 0, 0, csd);
            tc.verifyEqual(tc.result(rev, "K1"), r);
            tc.verifyEqual(arrayfun(@(f) dir(f).datenum, kept), before);
            tc.verifyTrue(all(isfile(full)));
            for f = damaged
                tc.verifyTrue(isfield(load(f), "value"));
            end
        end
        function chunk_from_other_inputs_is_not_used(tc)
            [rev, csd] = mc_test_folder_rev1(tc.Tmp, "Rev3", sites="K1");
            part2_aggregate_rev1(1, rev, 0, 0, csd);
            r = tc.result(rev, "K1");
            d = tc.chunks(rev);
            for k = 1:numel(d)
                f = fullfile(d(k).folder, d(k).name);
                x = load(f);
                x.key = 'another run';
                x.value = x.value*0;
                save(f, "-struct", "x");
            end
            delete(fullfile(rev, "K1", "K1_part2_result.mat"));
            part2_aggregate_rev1(1, rev, 0, 0, csd);
            tc.verifyEqual(tc.result(rev, "K1"), r);
        end
        function finished_site_is_skipped_until_an_input_changes(tc)
            [rev, csd] = mc_test_folder_rev1(tc.Tmp, "Rev3", sites="K1");
            part2_aggregate_rev1(1, rev, 0, 0, csd);
            file = fullfile(rev, "K1", "K1_part2_result.mat");
            old = dir(file).datenum;
            r = tc.result(rev, "K1");
            pause(1.1);
            t = part2_aggregate_rev1(1, rev, 0, 0, csd);
            tc.verifyEqual(dir(file).datenum, old);
            tc.verifyEqual(t.zone_km, r.zone_km);
            f = fullfile(rev, "K1", "ITM_pathloss_1_3_K1.mat");      % the path loss changes: 6 dB more
            x = load(f);
            x.pathloss = x.pathloss + 6;
            save(f, "-struct", "x");
            f = fullfile(rev, "K1", "pathloss_0123456789ab_rx_1", "chunk_0123456789ab.mat");
            x = load(f);
            x.loss_db = x.loss_db + 6;
            save(f, "-struct", "x");
            part2_aggregate_rev1(1, rev, 0, 0, csd);
            q = tc.result(rev, "K1");
            tc.verifyLessThan(q.level_dbm(q.distance_km == 0), r.level_dbm(r.distance_km == 0) - 5);
            tc.verifyLessThanOrEqual(q.zone_km, r.zone_km);
        end
        function part0_reset_clears_the_result(tc)
            [rev, csd] = mc_test_folder_rev1(tc.Tmp, "Rev3", sites="K1");
            part2_aggregate_rev1(1, rev, 0, 0, csd);
            part0_reset_part2_rev1(1, rev, "K1");
            tc.verifyFalse(isfile(fullfile(rev, "K1", "K1_part2_result.mat")));
        end

        function key_covers_the_code(tc)
            % A function that the key leaves out could change without the
            % old chunks being dropped. The list is every function in src
            % (and the shared Part 0 folder) that one site's run uses, no more and no fewer
            src = [string(fullfile(fileparts(fileparts(mfilename("fullpath"))), "src")), string(fileparts(which("save_atomic_rev1")))];
            used = string(matlab.codetools.requiredFilesAndProducts(char(fullfile(src(1), "part2_aggregate_site_rev1.m"))));
            [folder, name] = fileparts(used);
            [rev, csd] = mc_test_folder_rev1(tc.Tmp, "Rev3", sites="K1");
            r = part2_aggregate_site_rev1(1, rev, csd, "K1", save_result=false);
            not_in_key = ["p2p_pinned_commit_rev1", "p2p_read_dependencies_rev1", "process_rand_stream_rev1"];   % The compiled app's commit, and the order of the work
            tc.verifyEqual(sort(r.record.code_files), setdiff(name(ismember(folder, src)), not_in_key).');
        end
        function unwritable_folder_stops_with_a_message(tc)
            [rev, csd] = mc_test_folder_rev1(tc.Tmp, "Rev3", sites="K1");
            [~, folder] = part2_aggregate_site_rev1(1, rev, csd, "K1", save_result=false);
            d = dir(fullfile(folder, "*_c*.mat"));
            delete(fullfile(folder, d(1).name));
            fileattrib(folder, "-w", "", "s");
            tc.addTeardown(@() fileattrib(folder, "+w", "", "s"));
            tc.assumeFalse(can_write(folder), "this account can write to a read-only folder");
            tc.verifyError(@() part2_aggregate_site_rev1(1, rev, csd, "K1"), "agg:Save");
        end

        % ---- Outcomes
        function not_protected_has_no_distance(tc)
            % A 40 km step makes 40 km the longest distance tried. The loud
            % towers from 40 to 64 km stay on, so the site fails there
            [rev, csd] = mc_test_folder_rev1(tc.Tmp, "Rev3", sites="K1", run=struct(min_binaray_spacing=40, bs_eirp_dbm_mhz=60));
            t = part2_aggregate_rev1(1, rev, 0, 0, csd);
            tc.verifyEqual(t.status, "not_protected");
            tc.verifyEqual(t.zone_km, NaN);
            r = tc.result(rev, "K1");
            tc.verifyEqual(r.visited_km, [40; 0]);
            tc.verifyEmpty(r.off_id);
        end
        function row_that_part0_did_not_use_stops(tc)
            [rev, csd] = mc_test_folder_rev1(tc.Tmp, "Rev3", sites="K1");
            csd{2, string(csd(1, :)) == "dpa_threshold"} = -100;
            tc.verifyError(@() part2_aggregate_site_rev1(1, rev, csd, "K1"), "agg:Part2Inputs");
        end
        function tables_are_sorted_by_id(tc)
            [rev, csd] = mc_test_folder_rev1(tc.Tmp, "Rev3", sites="K1");
            S = mc_site_tables_rev1(1, rev, csd, "K1");
            bs = load(fullfile(rev, "K1", "K1_sim_array_list_bs.mat")).sim_array_list_bs;
            g = load(fullfile(rev, "K1", "K1_tx_geometry.mat")).tx_geometry;
            x = load(fullfile(rev, "K1", "ITM_pathloss_1_3_K1.mat")).pathloss;
            tc.verifyFalse(issorted(bs(:, 5)));            % the file order isn't the ID order
            k = find(bs(:, 5) == S.id(9));
            tc.verifyEqual(S.dist_km(9), g.dist_km(k));
            tc.verifyEqual(S.loss_db(:, 9).', x(k, :));
            % EIRP, tower gain, and receive gain, each once
            tc.verifyEqual(S.fixed_dbm(9), bs(k, 4) + g.tx_gain_db(k) + g.rx_gain_dbi(k), AbsTol=1e-12);
        end
        function quiet_site_needs_no_zone(tc)
            [rev, csd] = mc_test_folder_rev1(tc.Tmp, "Rev3", run=struct(bs_eirp_dbm_mhz=-50));
            t = part2_aggregate_rev1(1, rev, 0, 0, csd);
            tc.verifyEqual(t.status, ["no_zone_needed"; "no_zone_needed"]);
            tc.verifyEqual([t.zone_km, t.n_off], zeros(2));
            tc.verifyEmpty(tc.result(rev, "K1").off_id);
        end
        function two_antennas(tc)
            [rev, csd] = mc_test_folder_rev1(tc.Tmp, "Rev3", sites="K1", points=[38.5 -98.5 12; 38.55 -98.4 12]);
            part2_aggregate_rev1(1, rev, 0, 0, csd);
            r = tc.result(rev, "K1");
            tc.verifySize(r.level_dbm, [numel(r.distance_km), 2]);
            tc.verifyLessThanOrEqual(r.level_dbm(r.distance_km == r.zone_km, :), r.limit_dbm);
        end
        function second_criterion(tc)
            [rev, csd] = mc_test_folder_rev1(tc.Tmp, "Rev3", sites="K1", run=struct(second_in_ratio=-12, second_mc_percentile=50));
            part2_aggregate_rev1(1, rev, 0, 0, csd);
            r = tc.result(rev, "K1");
            tc.verifyEqual(diff(r.limit_dbm), -6, AbsTol=1e-9);       % -12 is 6 dB under -6
            tc.verifyEqual(r.percentile, [95 50]);
            tc.verifySize(r.level_dbm, [numel(r.distance_km), 1, 2]);
        end

        % ---- Bad inputs stop, by name
        function bad_inputs_stop(tc)
            [rev, csd] = mc_test_folder_rev1(tc.Tmp, "Rev3", sites="K1");
            pl = fullfile(rev, "K1", "ITM_pathloss_1_3_K1.mat");
            good = load(pl);
            x = good;
            x.part1_digest = 'an older run';
            save(pl, "-struct", "x");
            tc.verifyError(@() mc_site_tables_rev1(1, rev, csd, "K1"), "agg:Part2Inputs");
            x = good;
            x.pathloss = flipud(sortrows(x.pathloss));     % the rows of other towers: a far tower gets a near one's loss
            x.pathloss(1, :) = x.pathloss(1, :) - 60;
            save(pl, "-struct", "x");
            tc.verifyError(@() mc_site_tables_rev1(1, rev, csd, "K1"), "agg:Part2Inputs");
            save(pl, "-struct", "good");
            tc.verifyWarningFree(@() mc_site_tables_rev1(1, rev, csd, "K1"));
            f = fullfile(rev, "cell_aas_dist_data.mat");
            y = load(f);
            y.cell_aas_dist_data{2}(3, 2) = -2;            % an EIRP distribution
            save(f, "-struct", "y");
            tc.verifyError(@() mc_site_tables_rev1(1, rev, csd, "K1"), "agg:Part2Inputs");
        end
        function path_loss_of_other_towers_stops(tc)
            % Part 0 ran again, two towers changed places, and Part 1 didn't
            % run. The sizes and part1_digest still agree
            [rev, csd] = mc_test_folder_rev1(tc.Tmp, "Rev3", sites="K1");
            f = fullfile(rev, "K1", "K1_sim_array_list_bs.mat");
            x = load(f);
            x.sim_array_list_bs([3 90], 1:2) = x.sim_array_list_bs([90 3], 1:2);
            save(f, "-struct", "x");
            tc.verifyError(@() mc_site_tables_rev1(1, rev, csd, "K1"), "agg:Part2Inputs");
        end
        function missing_cache_warns(tc)
            [rev, csd] = mc_test_folder_rev1(tc.Tmp, "Rev3", sites="K1");
            rmdir(fullfile(rev, "K1", "pathloss_0123456789ab_rx_1"), "s");
            tc.verifyWarning(@() mc_site_tables_rev1(1, rev, csd, "K1"), "agg:Part2NoCache");
        end
        function edited_run_file_stops(tc)
            % A run file changed by hand would be ignored, because the row
            % sets the run. It stops instead
            [rev, csd] = mc_test_folder_rev1(tc.Tmp, "Rev3", sites="K1");
            for f = ["mc_size", "mc_percentile", "margin", "agg_check_reliability"]
                old = load(fullfile(rev, f + ".mat"));
                x = old;
                x.(f) = x.(f) + 1;
                save(fullfile(rev, f + ".mat"), "-struct", "x");
                tc.verifyError(@() mc_site_tables_rev1(1, rev, csd, "K1"), "agg:Part2Inputs", f);
                save(fullfile(rev, f + ".mat"), "-struct", "old");
            end
        end
        function failed_site_does_not_stop_the_others(tc)
            [rev, csd] = mc_test_folder_rev1(tc.Tmp, "Rev3");
            f = fullfile(rev, "K2", "ITM_pathloss_1_3_K2.mat");
            x = load(f);
            x.part1_digest = 'an older run';
            save(f, "-struct", "x");
            tc.verifyError(@() part2_aggregate_rev1(1, rev, 0, 0, csd), "agg:Part2Failed");
            tc.verifyTrue(isfile(fullfile(rev, "K1", "K1_part2_result.mat")));
            e = fullfile(rev, "K2", "K2_part2_error.mat");
            tc.verifySubstring(string(load(e).part2_error), "part1_digest");
            x.part1_digest = 'made up';
            save(f, "-struct", "x");
            part2_aggregate_rev1(1, rev, 0, 0, csd);
            tc.verifyFalse(isfile(e));                     % fixed, so the error file goes
        end
    end
end

function tf = can_write(folder)
id = fopen(fullfile(folder, "probe.txt"), "w");
tf = id > 0;
if tf
    fclose(id);
end
end
