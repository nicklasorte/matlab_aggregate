function T = aggregate_turnoff_list_rev2(app, S, key, R, distance_km, varargin)
%AGGREGATE_TURNOFF_LIST_REV2 Which towers to turn off inside each distance.
%   T = AGGREGATE_TURNOFF_LIST_REV2(app, S, key, R, distance_km) runs Monte
%   Carlo step 1 for a site (S from mc_site_tables_rev1, key from
%   mc_draw_key_rev2) and returns a struct:
%     distance_km  the distances, as a column
%     off          N towers by D distances: true where the tower goes off
%     n_off        towers off at each distance (D-by-1)
%     k            D by A antennas by Q criteria: the count each asks for
%     need         mc_size by D by A by Q: the count of each iteration
%   R holds the run values: mc_size, percentile and limit_dbm (one or two
%   criteria), move_list_margin, and tf_full_turnoff.
%
%   Rule, for each distance and antenna, with only the towers inside:
%     1. need = towers to turn off, strongest median power first, to meet
%        the limit less move_list_margin (mc_turnoff_count_rev2)
%     2. k = the percentile of need over the iterations, rounded up
%     3. the larger k of the two criteria, and one more tower when k is
%        above 0 and there is one (parfor_chunk_movelist_dual_man_azi_rev30_app)
%   The site's list is every tower that any antenna's list holds.
%   A distance's list doesn't depend on the other distances asked for.
%   tf_full_turnoff 1 turns off every tower inside, with no draws.
%
%   Name-value options are those of mc_run_step_rev2, and change no result.
%   With a folder, the file name holds a hash of the distances.
%
%   Library: mc_turnoff_order_rev2, mc_run_step_rev2, stable_hash_rev1
%   (matlab_single_entry). Built-ins: prctile.
%
%   Rev2 checks its inputs and gives the same results as
%   aggregate_turnoff_list_rev1. With a distance that isn't a number,
%   rev1 gives an empty list.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app                                                                % not checked
    S (1, 1) struct {must_be_site_tables_rev1}
    key (1, 1) struct {must_be_draw_key_rev1}
    R (1, 1) struct {must_be_run_values_rev1(R, ["mc_size", "limit_dbm", "percentile", "move_list_margin", "tf_full_turnoff"])}
    distance_km {mustBeNumeric, mustBeReal, mustBeNonNan, mustBeNonnegative}       % km
end
arguments (Repeating)
    varargin                                                           % mc_run_step_rev2 checks them
end
distance_km = distance_km(:);
[n, p] = size(S.dist_km);
num_d = numel(distance_km);
T = struct(distance_km=distance_km, off=false(n, num_d), n_off=zeros(num_d, 1), k=zeros(num_d, p), need=[]);
% BRANCH: tf_full_turnoff 1 turns off every tower inside the distance. 0 counts the strongest ones
if R.tf_full_turnoff == 1
    inside = S.dist_km <= reshape(distance_km, 1, 1, num_d);
    T.off = reshape(any(inside, 2), n, num_d);
    T.k = reshape(sum(inside, 1), p, num_d).';
    T.n_off = sum(T.off, 1).';
    return
end
order = mc_turnoff_order_rev2(app, S);
% EQ: limit of the list (dBm) = limit - move_list_margin (dB). A margin above 0 turns off more towers
T.need = mc_run_step_rev2(app, S, key, 1, R.mc_size, @mc_turnoff_count_rev2, ...
    {order, distance_km, R.limit_dbm - R.move_list_margin}, varargin{:}, name="turnoff_" + stable_hash_rev1(distance_km));
num_q = numel(R.limit_dbm);
T.k = zeros(num_d, p, num_q);
for q = 1:num_q
    % OUTPUT: the percentile, over the iterations, of the number of towers to turn off, rounded up.
    % It isn't the count of any one iteration
    T.k(:, :, q) = reshape(ceil(prctile(T.need(:, :, :, q), R.percentile(q), 1)), num_d, p);
end
k = max(T.k, [], 3);
for a = 1:p
    row = order(:, a);
    inside = S.dist_km(row, a) <= distance_km.';
    count = (k(:, a) + (k(:, a) > 0)).';           % the first count(d) towers inside go off, or all of them
    T.off(row, :) = T.off(row, :) | (inside & cumsum(inside, 1) <= count);
end
T.n_off = sum(T.off, 1).';
end
