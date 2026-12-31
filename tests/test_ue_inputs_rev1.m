classdef test_ue_inputs_rev1 < matlab.unittest.TestCase
    %TEST_UE_INPUTS_REV1 The handset run values: workbook, cell_sim_data, and run files (U4 and U7).
    %   Made-up sites in Kansas (agg_test_case_rev1). Needs
    %   MATLAB_SINGLE_ENTRY.
    %   Run with: runtests('test_ue_inputs_rev1')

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
        function in = read(tc, v)
            in = read_aggregate_workbook_rev1(1, agg_test_case_rev1("write", tc.Tmp, v));
        end
        function v = handsets(tc)
            v = agg_test_case_rev1("values", tc.Tmp);
            v.Run.tx_source = "ue_grid";
            v.Run.ue_eirp_dbm = 26; v.Run.ue_height_m = 2; v.Run.ue_grid_km = 1;
        end
    end

    methods (Test)
        function blank_values_take_the_defaults(tc)
            % 2026-12-29: full turnoff for handsets. 128 km is the
            % plan's start radius, and 1,000 iterations the plan's proposal
            in = tc.read(tc.handsets());
            tc.verifyEqual([in.Run.ue_tf_full_turnoff, in.Run.ue_sim_radius_km, in.Run.ue_mc_size], [1 128 1000]);
            c = aggregate_input_columns_rev1();
            k = ismember(c.name, ["ue_tf_full_turnoff", "ue_sim_radius_km", "ue_mc_size"]);
            tc.verifyEqual(c.sheet(k).', ["Run", "Run", "Run"]);
            tc.verifyEqual(c.if_blank(k).', ["", "", ""]);             % the README then says "uses the default"
        end

        function bad_values_are_named(tc)
            v = tc.handsets();
            v.Run.ue_sim_radius_km = 100;                          % not a power of 2: log2(100) = 6.64
            v.Run.ue_tf_full_turnoff = 2;
            v.Run.ue_mc_size = 100.5;
            file = agg_test_case_rev1("write", tc.Tmp, v);
            try
                read_aggregate_workbook_rev1(1, file);
                tc.verifyFail("no error");
            catch e
                tc.verifyEqual(string(e.identifier), "agg:Workbook");
                for s = ["(ue_sim_radius_km): must be a power of 2", "(ue_tf_full_turnoff)", "(ue_mc_size): must be a whole number", "3 problem(s)"]
                    tc.verifySubstring(e.message, s);
                end
            end
            v = tc.handsets();
            v.Run.ue_mc_size = 9;                                  % mc_size takes 10 to 1,000,000, and so does this
            tc.verifyError(@() tc.read(v), "agg:Workbook");
        end

        function tower_rows_ignore_the_handset_values(tc)
            % U7. The same workbook with other handset values gives the same
            % rows, run values, and limits
            v = agg_test_case_rev1("values", tc.Tmp);
            [c1, run1, fdr1] = aggregate_cell_sim_data_rev3(1, tc.read(v));
            v.Run.ue_eirp_dbm = 20; v.Run.ue_height_m = 3; v.Run.ue_grid_km = 4;
            v.Run.ue_tf_full_turnoff = 1; v.Run.ue_sim_radius_km = 16; v.Run.ue_mc_size = 50;
            [c2, run2, fdr2] = aggregate_cell_sim_data_rev3(1, tc.read(v));
            tc.verifyTrue(isequaln(c2, c1));
            tc.verifyTrue(isequaln(run2, run1));
            tc.verifyTrue(isequaln(fdr2, fdr1));
            get = @(name) c1{2, string(c1(1, :)) == name};
            tc.verifyEqual([get("tf_full_turnoff"), get("sim_radius_km"), get("tf_clutter"), get("mc_size")], [0 64 3 100]);
        end

        function handset_row_and_run_hold_the_handset_values(tc)
            % The towers' values are tf_full_turnoff 0, 64 km, 100 iterations, and clutter 3.
            % Then clutter 0 for towers: handsets still get it
            v = tc.handsets();
            v.Run.ue_sim_radius_km = 16; v.Run.ue_mc_size = 50;
            for clutter = [3 0 1]
                v.Run.tf_clutter = clutter;
                [c, run] = aggregate_cell_sim_data_rev3(1, tc.read(v));
                for k = 2:3
                    get = @(name) c{k, string(c(1, :)) == name};
                    tc.verifyEqual([get("tf_full_turnoff"), get("sim_radius_km"), get("tf_clutter"), get("mc_size")], [1 16 1 50]);
                    tc.verifyEqual([get("bs_eirp_reductions"), get("tf_ue_grid"), get("ue_grid_km"), get("ue_height_m")], [26 1 1 2]);
                    tc.verifyEqual(string(get("tx_source")), "ue_grid");
                end
                tc.verifyEqual([run.tf_full_turnoff, run.sim_radius_km, run.tf_clutter, run.mc_size], [1 16 1 50]);
            end
            v.Run.ue_tf_full_turnoff = 0;                          % the old way, for a comparison run
            [c, run] = aggregate_cell_sim_data_rev3(1, tc.read(v));
            tc.verifyEqual([c{2, string(c(1, :)) == "tf_full_turnoff"}, run.tf_full_turnoff], [0 0]);
        end

        function limit_is_for_the_whole_carrier(tc)
            % U4. k*T for 200 K in 1 MHz is -115.59 dBm, and I/N -6 dB gives
            % -121.59 dBm/MHz. In 20 MHz: 10*log10(20) = 13.01 more, -108.58 dBm
            v = tc.handsets();
            v.Run.carrier_bw_mhz = 20;
            [c, ~, fdr] = aggregate_cell_sim_data_rev3(1, tc.read(v));
            tc.verifyEqual(fdr.limit_dbm, [-108.58; -108.58], AbsTol=0.01);
            tc.verifyEqual(cell2mat(c(2:3, string(c(1, :)) == "dpa_threshold")), fdr.limit_dbm);
            v.Run.tx_source = "base_stations";
            [~, ~, towers] = aggregate_cell_sim_data_rev3(1, tc.read(v));
            tc.verifyEqual(fdr.limit_dbm - towers.limit_dbm, [13.0103; 13.0103], AbsTol=1e-4);
        end

        function rev_folder_needs_no_tower_file(tc)
            % The run files agree with the rows, and the tower table is an
            % empty 0-by-7
            v = tc.handsets();
            v.Run = rmfield(v.Run, ["base_station_file", "bs_eirp_dbm_mhz"]);
            v.Run.ue_sim_radius_km = 16; v.Run.ue_mc_size = 50;
            delete(fullfile(tc.Tmp, "towers.xlsx"));
            book = agg_test_case_rev1("write", tc.Tmp, v);
            rev = fullfile(tc.Tmp, "Rev7");
            built = init_aggregate_rev_folder_rev1(1, book, rev);
            one = @(name) load(fullfile(rev, name + ".mat")).(name);
            c = built.cell_sim_data;
            for name = ["tf_full_turnoff", "sim_radius_km", "tf_clutter", "bs_eirp_reductions", "mc_size"]
                tc.verifyEqual(one(name), c{2, string(c(1, :)) == name}, name);
            end
            tc.verifyEqual([one("tf_full_turnoff"), one("sim_radius_km"), one("tf_clutter"), one("bs_eirp_reductions"), one("mc_size")], [1 16 1 26 50]);
            tc.verifyEqual(one("base_station_latlonheight"), zeros(0, 7));
            tc.verifyEqual(built.record.tower_file_sha256, "");
            tc.verifyEqual(height(built.towers), 0);
            again = init_aggregate_rev_folder_rev1(1, book, rev);
            tc.verifyTrue(again.reused);
            tc.verifyEqual(built.in.base_station_file, "");
            % The record holds the US boundary's hash. Another one is refused
            boundary = string(which("cell_pea_census_data_2020_2023.mat"));
            tc.verifyEqual(built.record.us_boundary_sha256, file_sha256_rev1(boundary));
            r = load(fullfile(rev, "aggregate_rev_record.mat"));
            r.aggregate_rev_record.us_boundary_sha256 = "other";
            save(fullfile(rev, "aggregate_rev_record.mat"), "-struct", "r");
            try
                init_aggregate_rev_folder_rev1(1, book, rev);
                tc.verifyFail("no error");
            catch e
                tc.verifySubstring(e.message, "the US boundary");
            end
        end

        function tower_record_has_no_boundary(tc)
            % U7. A tower run neither needs nor records the boundary
            built = init_aggregate_rev_folder_rev1(1, agg_test_case_rev1("write", tc.Tmp, agg_test_case_rev1("values", tc.Tmp)), fullfile(tc.Tmp, "Rev7"));
            tc.verifyFalse(isfield(built.record, "us_boundary_sha256"));
        end

        function radius_note_starts_past_90_percent(tc)
            % 2026-12-29: 90% for handsets and for towers. 90% of 128 km
            % is 115.2 km: 115 is fine, and 115.4 isn't. 90% of 512 km is
            % 460.8 km: 460 is fine, and 461 asks for 1024. 90% of 10 km is 9
            for zone = [0 115]
                tc.verifyEmpty(radius_note_rev2(zone, 128, "ue_grid", 1));
            end
            tc.verifySubstring(radius_note_rev2(115.4, 128, "ue_grid", 1), "handsets past the radius could make it longer. Run again with ue_sim_radius_km = 256");
            tc.verifySubstring(radius_note_rev2(NaN, 128, "ue_grid", 1), "there is no zone inside the 128 km radius");
            tc.verifyEmpty(radius_note_rev2(460, 512, "base_stations"));
            tc.verifySubstring(radius_note_rev2(461, 512, "base_stations"), "towers past the radius could make it longer. Run again with sim_radius_km = 1024");
            tc.verifyEmpty(radius_note_rev2(9, 10, "base_stations"));
        end

        function radius_note_names_only_a_radius_that_runs(tc)
            % RT-243. The workbook takes 2048 km at most, so 1024 can double
            % and 2048 can't. pi*1024^2 is 3.29 million handsets 1 km apart,
            % over 1,000,000: a spacing over 1024*sqrt(pi/1e6) = 1.815 km fits
            c = aggregate_input_columns_rev1();
            tc.verifyEqual(c.max(ismember(c.name, ["sim_radius_km", "ue_sim_radius_km"])), [2048; 2048]);
            tc.verifySubstring(radius_note_rev2(1000, 1024, "base_stations"), "sim_radius_km = 2048");
            note = radius_note_rev2(2000, 2048, "base_stations");
            tc.verifySubstring(note, "takes 2048 km at most");
            tc.verifyFalse(contains(note, "4096"));
            note = radius_note_rev2(480, 512, "ue_grid", 1);
            tc.verifyFalse(contains(note, "= 1024"));
            tc.verifySubstring(note, "ue_grid_km larger than 1.81");
            tc.verifySubstring(radius_note_rev2(480, 512, "ue_grid", 2), "ue_sim_radius_km = 1024");
        end
    end
end
