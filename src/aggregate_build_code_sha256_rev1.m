function [h, names] = aggregate_build_code_sha256_rev1(pipeline)
%AGGREGATE_BUILD_CODE_SHA256_REV1 SHA-256 of the code that builds a Rev folder and runs its Part 0.
%   [h, names] = AGGREGATE_BUILD_CODE_SHA256_REV1(pipeline) hashes the functions in
%   this folder that init_aggregate_rev_folder_rev1 uses, and the shared
%   Part 0 in matlab_single_entry (part0_code_sha256_rev1). The Rev folder's
%   record holds it, so a folder built by older code isn't taken for a
%   current one. names is the list of this folder's functions. A test
%   compares it with the functions that are used. pipeline is "aggregate" (the
%   default) or "single_entry", which has its own site rows and Part 0 mode.
%
%   Library: part0_code_sha256_rev1.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    pipeline (1, 1) string {mustBeMember(pipeline, ["aggregate", "single_entry"])} = "aggregate"
end
names = ["aggregate_build_code_sha256_rev1"; "aggregate_cell_sim_data_rev3"; "aggregate_fdr_threshold_rev2"; ...
    "aggregate_input_columns_rev1"; "init_aggregate_rev_folder_rev1"; "must_be_cell_sim_data_rev1"; "must_have_fields_rev1"; ...
    "read_aggregate_workbook_rev1"; ...
    "read_base_stations_rev1"; "write_aggregate_run_files_rev1"];
mode = "base_stations";
if pipeline == "single_entry"
    names = [names; "single_entry_cell_sim_data_rev1"];
    mode = "grid";
end
shared = ["part0_set_aside_rev1"; "rx_satellite_pointing_rev1"; "rx_satellite_pointing_rev2"];     % from matlab_single_entry
[~, part0] = part0_code_sha256_rev1(mode);
h = part0_code_sha256_rev1(fileparts(mfilename("fullpath")), [names; shared; part0]);
end
