function pool = agg_test_pool_rev1(tc)
%AGG_TEST_POOL_REV1 A pool of 2 or more workers with the test paths, or the test is filtered.
%   pool = AGG_TEST_POOL_REV1(tc) returns the open pool, or opens one of 2
%   workers. Without Parallel Computing Toolbox, or when no pool opens, the
%   test is filtered (assumption failure), so it is reported as not run,
%   not as passed. Set AGG_TEST_POOL=0 to filter the pool tests.
%
%   DRAFT//PRE-DECISIONAL.

tc.assumeNotEqual(string(getenv("AGG_TEST_POOL")), "0", "pool tests are turned off (AGG_TEST_POOL=0)");
tc.assumeTrue(logical(license("test", "Distrib_Computing_Toolbox")) && ~isempty(which("parpool")), "no Parallel Computing Toolbox");
pool = gcp("nocreate");
if isempty(pool)
    try
        pool = parpool("Processes", 2);
    catch e
        tc.assumeFail("no pool: " + e.message);
    end
end
tc.assumeGreaterThanOrEqual(pool.NumWorkers, 2, "the pool has fewer than 2 workers");
p = cellstr(agg_test_case_rev1("paths"));
wait(parfevalOnAll(pool, @addpath, 0, p{:}));
end
