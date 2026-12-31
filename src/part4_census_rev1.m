function [census, info] = part4_census_rev1(app)
%PART4_CENSUS_REV1 Load the census files for Part 4, and check that they are the pinned ones.
%   [census, info] = PART4_CENSUS_REV1(app) finds the three tiger2023 files
%   of census_2020_dataset on the path, where setup_p2p_rev1 puts them, and
%   returns the struct that s5_population_rev1 takes:
%     tracts   85,529 rows: 1 geo ID, 2 and 3 latitude and longitude of the
%              center, 4 people (2020), 5 urban area code, 6 PEA number
%     ua       2,633 urban areas, and pea, 416 PEAs: 1 name, 2 number,
%              4 people, 6 member geo IDs, 7 their people. Column 3 of pea
%              is the PEA's boundary, [lat lon]
%   info holds release ("tiger2023"), commit (the dataset commit that the
%   hashes were read at), total_population, and files: a table of name,
%   sha256, and expected_sha256.
%
%   Each file's SHA-256 must equal the one listed here, read at commit
%   ef60cca of census_2020_dataset, which matlab_single_entry pins
%   (p2p/config/dependencies_p2p_rev1.csv). The dataset's MANIFEST.csv
%   lists its source downloads only, not these files, so the list is here.
%   After the dataset changes on purpose, update the list and the totals in
%   tests/test_part4_census_rev1.m.
%   The people must add up to 335,073,176: the 50 states and DC
%   (331,449,281, the 2020 Census count), Puerto Rico, and the Island Areas.
%
%   Errors: agg:Part4Census (a file isn't on the path, isn't the pinned
%   one, or doesn't hold its variable).
%
%   Library: file_sha256_rev1. Built-ins: which, load.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app %#ok<INUSA> app keeps the shared call signature
end
% SOURCE: the 2020 Census, in census_2020_dataset, data/tiger2023, at commit ef60cca
files = table( ...
    ["Cascade_new_full_census_2023_UA.mat"; "cell_urbanarea_census_data_2020_2023.mat"; "cell_pea_census_data_2020_2023.mat"], ...
    ["new_full_census_2020"; "cell_ua_census_data_2020"; "cell_pea_census_data_2020"], ...
    ["6abce74b5b8f5bb97791e70d4daa76820ae68e3620cfabcf08d6ae31901aaddb"; ...
    "3c74b83d1297a01f03327fab54beaa8cb0d5686f075b5d4bfaf9a9b2f0150364"; ...
    "ffca6559c7ee13d545bfb7148ef2272e1cec11bfba756c2bb2664aa80bf3ed9a"], ...
    VariableNames=["name", "variable", "expected_sha256"]);
files.sha256 = strings(3, 1);
v = cell(1, 3);
for k = 1:3
    f = string(which(files.name(k)));
    if f == "" || ~isfile(f)
        error("agg:Part4Census", "Can't find %s on the path. It is in census_2020_dataset, data/tiger2023: run setup_p2p_rev1, which downloads it beside matlab_single_entry.", files.name(k));
    end
    files.sha256(k) = file_sha256_rev1(f);
    if files.sha256(k) ~= files.expected_sha256(k)
        error("agg:Part4Census", "%s isn't the pinned census file (census_2020_dataset at ef60cca, tiger2023): its SHA-256 is %s, not %s.", ...
            f, files.sha256(k), files.expected_sha256(k));
    end
    s = load(f);
    if ~isfield(s, files.variable(k))
        error("agg:Part4Census", "%s has no %s.", f, files.variable(k));
    end
    v{k} = s.(files.variable(k));
end
census = struct(tracts=v{1}, ua=v(2), pea=v(3));       % v(2) is a 1-by-1 cell, so the field keeps the whole cell array
total = sum(census.tracts(:, 4));
if total ~= 335073176
    error("agg:Part4Census", "The census tracts hold %.0f people, not 335,073,176.", total);
end
info = struct(release="tiger2023", commit="ef60cca", total_population=total, files=files(:, ["name", "sha256", "expected_sha256"]));
end
