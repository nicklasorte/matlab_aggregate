function S = mc_test_site_rev1(n, p, seed)
%MC_TEST_SITE_REV1 A made-up site for the Part 2 core: n towers, p antennas.
%   S = MC_TEST_SITE_REV1(n, p, seed) returns the struct that
%   mc_site_tables_rev1 returns, sorted by tower ID, with made-up values:
%   distances of 0.5 to 60 km, a loss that grows with distance and spreads
%   30 dB from 1% to 99%, and clutter on two towers of three.
%   S = MC_TEST_SITE_REV1(fixed_dbm, dist_km) returns a site with no
%   randomness: towers with those received powers (dBm) and distances,
%   IDs 1, 2, 3, and so on, one column per antenna.
%
%   DRAFT//PRE-DECISIONAL. Every value here is made up.

S.site_label = "K1";
S.reliability = [1; 10; 50; 90; 99];
if nargin == 2                                % known powers
    S.fixed_dbm = n;
    S.dist_km = p;
    S.id = (1:size(n, 1)).';
    [S.loss_db, S.clutter_db] = deal(zeros([5, size(n)]));
    return
end
s = RandStream("mt19937ar", Seed=seed);
S.id = sort(randperm(s, 5*n + 40, n)).';
S.dist_km = 0.5 + 59.5*sqrt(rand(s, n, 1)) + 0.2*rand(s, n, p);
S.fixed_dbm = 30 + 5*randn(s, n, 1) + randn(s, n, p);
S.loss_db = reshape(100 + 30*log10(S.dist_km), 1, n, p) + [-20; -8; 0; 6; 10] + randn(s, 1, n, p);
S.clutter_db = repmat(reshape(double(mod(S.id, 3) > 0), 1, n), 1, 1, p).*[15; 20; 27; 33; 36];
end
