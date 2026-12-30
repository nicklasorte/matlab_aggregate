function [h, names] = aggregate_build_code_sha256_rev1()
%AGGREGATE_BUILD_CODE_SHA256_REV1 SHA-256 of the code that builds a Rev folder and runs its Part 0.
%   [h, names] = AGGREGATE_BUILD_CODE_SHA256_REV1() hashes the functions in
%   this folder that init_aggregate_rev_folder_rev1 uses, and the shared
%   Part 0 in matlab_single_entry (part0_code_sha256_rev1). The Rev folder's
%   record holds it, so a folder built by older code isn't taken for a
%   current one. names is the list of this folder's functions. A test
%   compares it with the functions that are used.
%
%   Library: part0_code_sha256_rev1.
%
%   DRAFT//PRE-DECISIONAL.

names = ["aggregate_build_code_sha256_rev1"; "aggregate_cell_sim_data_rev3"; "aggregate_fdr_threshold_rev2"; ...
    "aggregate_input_columns_rev1"; "init_aggregate_rev_folder_rev1"; "read_aggregate_workbook_rev1"; ...
    "read_base_stations_rev1"; "write_aggregate_run_files_rev1"];
shared = ["part0_set_aside_rev1"; "rx_satellite_pointing_rev1"; "rx_satellite_pointing_rev2"];     % from matlab_single_entry
[~, part0] = part0_code_sha256_rev1("base_stations");
h = part0_code_sha256_rev1(fileparts(mfilename("fullpath")), [names; shared; part0]);
end
