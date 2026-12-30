function c = part4_test_census_rev1(tracts)
%PART4_TEST_CENSUS_REV1 A made-up census in the layout of census_2020_dataset, for the Part 4 tests.
%   c = PART4_TEST_CENSUS_REV1(tracts) takes one row for each tract: geo ID,
%   latitude and longitude of its center, people, urban area code (NaN for
%   none), and PEA number. It returns the struct that s5_population_rev1
%   takes: tracts, ua, and pea, with the columns that
%   s5_encumbrance_tables_rev1 reads (1 name, 2 number, 4 people, 6 member
%   geo IDs, 7 their people). Column 3 of pea is the PEA's boundary, here a
%   box around its tracts, [lat lon].
%   c = PART4_TEST_CENSUS_REV1("grid") returns 31 by 41 tracts every 0.05
%   degree around site K1 of agg_test_case_rev1 (38.5 N, 98.5 W), with 1 to
%   999 people each, two urban areas, and four PEAs.
%
%   DRAFT//PRE-DECISIONAL. Every value here is made up.

if isequal(tracts, "grid")
    [lat, lon] = ndgrid(37.75:0.05:39.25, -99.5:0.05:-97.5);
    n = numel(lat);
    s = RandStream("mt19937ar", Seed=3);
    ua = NaN(n, 1);
    ua(abs(lat(:) - 38.5) < 0.12 & abs(lon(:) + 98.5) < 0.12) = 501;
    ua(abs(lat(:) - 39.0) < 0.12 & abs(lon(:) + 98.0) < 0.12) = 502;
    tracts = [(1:n).' + 20000000000, lat(:), lon(:), randi(s, 999, n, 1), ua, 1 + (lat(:) > 38.5) + 2*(lon(:) > -98.5)];
end
c.tracts = tracts;
c.ua = group(tracts, 5, "UA ");
c.pea = group(tracts, 6, "PEA ");
end

function g = group(tracts, column, name)
id = unique(tracts(~isnan(tracts(:, column)), column));
g = cell(numel(id), 7);
for k = 1:numel(id)
    in = tracts(:, column) == id(k);
    lat = tracts(in, 2);
    lon = tracts(in, 3);
    box = [min(lat) - 0.1, min(lon) - 0.1; min(lat) - 0.1, max(lon) + 0.1; max(lat) + 0.1, max(lon) + 0.1; max(lat) + 0.1, min(lon) - 0.1];
    g(k, :) = {char(name + id(k)), id(k), box([1:4, 1], :), sum(tracts(in, 4)), [], tracts(in, 1), tracts(in, 4)};
end
end
