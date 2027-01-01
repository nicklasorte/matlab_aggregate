function [here, there] = pathloss_library_files_rev1(label, number, num_rx)
%PATHLOSS_LIBRARY_FILES_REV1 The names of one site's path loss files, in a Rev folder and in the library.
%   Part 1 puts the site's label and the Rev number in each name. The library
%   leaves them out, because several sites and runs share a calculation.
%
%   Inputs:
%     label   the site's data_label1
%     number  the Rev number, as text
%     num_rx  number of receive points (antennas) at the site, 1 or more
%
%   Outputs:
%     here    names in the site's folder (1-by-(3*num_rx + 2) string). The record of the inputs is next to
%             last, and the marker that the site is finished is last
%     there   names in the library, in the same order
%
%   See also pathloss_library_copy_rev1

arguments
    label (1, 1) string {mustBeNonzeroLengthText}
    number (1, 1) string {mustBeNonzeroLengthText}
    num_rx (1, 1) double {mustBeInteger, mustBePositive}
end
kind = ["ITM_pathloss", "ITM_prop_mode", "P2108_clutter_loss"];
name = reshape(kind.' + "_" + (1:num_rx), 1, []);
here = [name + "_" + number + "_" + label, label + "_ITM_" + number + ["_part1_inputs", "_dll_status"]] + ".mat";
there = [name, "part1_inputs", "dll_status"] + ".mat";
end
