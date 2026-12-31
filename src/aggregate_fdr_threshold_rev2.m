function out = aggregate_fdr_threshold_rev2(app, rx_offset_khz, rx_atten_db, carrier_bw_mhz, delta_f_mhz, noise_temp_k, in_ratio_db)
%AGGREGATE_FDR_THRESHOLD_REV2 FDR from FDR_itu_337 and the threshold that goes with it.
%   out = AGGREGATE_FDR_THRESHOLD_REV2(app, rx_offset_khz, rx_atten_db,
%       carrier_bw_mhz, delta_f_mhz, noise_temp_k, in_ratio_db)
%   computes the frequency-dependent rejection of a receiver selectivity
%   curve against a flat carrier, and the noise in that same curve, so the
%   two can't be mixed. The threshold leaves receive gain out, because the
%   aggregate part 2 adds it.
%
%   Inputs
%     rx_offset_khz   one-sided offsets of the selectivity points (kHz)
%     rx_atten_db     attenuation at each offset (dB, more than 0)
%     carrier_bw_mhz  occupied bandwidth of one transmitter (MHz)
%     delta_f_mhz     carrier center minus receiver tuned frequency (MHz)
%     noise_temp_k    system noise temperature (K)
%     in_ratio_db     protection criterion, for example -6
%
%   Output struct
%     fdr_db              FDR, referenced to total carrier power
%     noise_bw_hz         noise bandwidth of the same curve
%     noise_dbm           k*T*noise_bw_hz
%     threshold_dbm       noise + I/N + FDR: use with EIRP in dBm per carrier
%     threshold_dbm_mhz   the same limit for EIRP in dBm/MHz
%
%   The carrier has no emissions outside its bandwidth (no emission mask is
%   specified yet), so a receiver outside the carrier is an error, not a
%   large FDR. The curve has to be inside the carrier out to its 20 dB
%   point.
%
%   Check of the limit. A flat carrier and flat noise pass through the same
%   curve, so the limit in dBm/MHz has to equal k*T in 1 MHz plus I/N,
%   whatever the curve. It comes out higher when the carrier cuts off part of
%   the curve or when the curve is too shallow, because the noise bandwidth
%   then counts what the carrier doesn't fill. A difference of more than 0.05
%   dB stops the call (RT-53). Measured curves of three kinds of narrow receiver,
%   each at its tuned frequency in a 20 MHz carrier, differ by 0.0006
%   dB or less, so 0.05 leaves them a margin of about 80 times. It's also
%   far smaller than any step in the analysis: path loss and clutter are
%   uncertain by several dB.
%
%   Errors: agg:Fdr.
%
%   Library: fdr_sm337_vec_rev1 (FDR_itu_337, Rec. ITU-R SM.337-6 Annex 1).
%   The noise bandwidth is the library's own on-tune result against a flat
%   carrier much wider than the curve, so both use one curve model.
%
%   DRAFT//PRE-DECISIONAL.
%
%   Rev2 equals aggregate_fdr_threshold_rev1 bit for bit, in base MATLAB: 10.^(x/10) in place
%   of db2pow, and (10*log10(x) + 300) - 300 in place of pow2db, which
%   rounds that way. Both need Signal Processing Toolbox. The tests compare
%   the two revisions.

arguments
    app %#ok<INUSA> app keeps the shared call signature
    rx_offset_khz (1, :) double {mustBePositive, mustBeFinite}
    rx_atten_db (1, :) double {mustBePositive, mustBeFinite}
    carrier_bw_mhz (1, 1) double {mustBePositive, mustBeFinite}
    delta_f_mhz (1, 1) double {mustBeFinite}
    noise_temp_k (1, 1) double {mustBePositive, mustBeFinite}
    in_ratio_db (1, 1) double {mustBeFinite}
end
if numel(rx_offset_khz) ~= numel(rx_atten_db) || numel(rx_offset_khz) < 2
    error("agg:Fdr", "The selectivity curve needs two or more offsets, each with an attenuation.");
end
[off_mhz, order] = sort(rx_offset_khz/1000, "descend");
att_db = rx_atten_db(order);
if any(diff(off_mhz) == 0) || any(diff(att_db) >= 0)
    error("agg:Fdr", "Selectivity offsets can't repeat, and attenuation must rise with offset.");
end
slope = (att_db(1) - att_db(2))/log10(off_mhz(1)/off_mhz(2));      % the outer end, dB per decade
if slope <= 10
    error("agg:Fdr", "The selectivity curve rises only %.1f dB per decade at its outer end. FDR extends that slope, so the limit would come out too high. It needs more than 10: add a point farther out.", slope);
end
deep = find(att_db >= 20, 1, "last");         % closest-in point that is 20 dB down or more
if isempty(deep)
    deep = 1;
end
if abs(delta_f_mhz) + off_mhz(deep) > carrier_bw_mhz/2
    error("agg:Fdr", "The receiver channel isn't inside the %g MHz carrier (%g MHz from its center). That needs an emission mask.", ...
        carrier_bw_mhz, delta_f_mhz);
end
% ASSUMPTION: the carrier is flat inside its bandwidth, and 200 dB down just outside it. No emission mask
% EQ: FDR as in Rec. ITU-R SM.337-6 Annex 1, referenced to the total power of the carrier (dB)
fdr = @(bw, df) fdr_sm337_vec_rev1([bw/2*(1 + 1e-7), bw/2, 0], [200, 0, 0], ...
    [off_mhz, 0], [att_db, 0], struct(delta_f_mhz=df));
wide_mhz = 1000*off_mhz(1);
out.fdr_db = fdr(carrier_bw_mhz, delta_f_mhz);
% EQ: noise bandwidth (Hz) = width of a much wider flat carrier (Hz) / 10^(its on-tune FDR/10)
out.noise_bw_hz = wide_mhz*1e6/10.^(fdr(wide_mhz, 0)/10);
k_b = 1.380649e-23;                       % J/K, exact (SI)
% EQ: noise (dBm) = 10*log10(k*T*B) + 30
out.noise_dbm = ((10*log10(k_b*noise_temp_k*out.noise_bw_hz) + 300) - 300) + 30;   % rounded as rev1 rounds it
% EQ: limit (dBm in the whole carrier) = noise (dBm) + I/N (dB) + FDR (dB)
out.threshold_dbm = out.noise_dbm + in_ratio_db + out.fdr_db;
% EQ: limit (dBm/MHz) = limit (dBm) - 10*log10(carrier bandwidth in MHz)
out.threshold_dbm_mhz = out.threshold_dbm - ((10*log10(carrier_bw_mhz) + 300) - 300);
over_db = out.threshold_dbm_mhz - (10*log10(k_b*noise_temp_k*1e6) + 30 + in_ratio_db);
if abs(over_db) > 0.05
    error("agg:Fdr", "The limit comes out %+.2f dB from k*T plus I/N, and 0.05 dB is allowed. The curve is too shallow, or too much of it is outside the %g MHz carrier. Add a selectivity point farther out.", over_db, carrier_bw_mhz);
end
end
