function r = mc_test_one_set_rev1(r)
%MC_TEST_ONE_SET_REV1 Put the curve of a one-set result beside its answer.
%   r = MC_TEST_ONE_SET_REV1(part2_result) copies distance_km, in_search,
%   visited_km, n_off, level_dbm, in_db, pass, and curve from the only set
%   to the top of the struct, for tests that run one set of draws.
%
%   DRAFT//PRE-DECISIONAL.

assert(isscalar(r.sets), "This result has more than one set of draws.");
for f = ["distance_km", "in_search", "visited_km", "n_off", "level_dbm", "in_db", "pass", "curve"]
    r.(f) = r.sets.(f);
end
end
