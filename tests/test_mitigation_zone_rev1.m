classdef test_mitigation_zone_rev1 < matlab.unittest.TestCase
    %TEST_MITIGATION_ZONE_REV1 The zone of a list of towers: hull, azimuth zone, farthest tower, and validity.
    %   Check M10 of the plan, the zone side. Made-up
    %   towers in Kansas. Needs matlab_single_entry (radial_bound_rev2 and
    %   p2_zone_checks_rev1).
    %   Run with: runtests('test_mitigation_zone_rev1')

    properties
        Rx = [38.5 -98.5]
    end

    methods (TestClassSetup)
        function paths(tc)
            p = agg_test_case_rev1("paths");
            tc.assumeNotEmpty(p, "matlab_single_entry not found");
            for f = p
                tc.applyFixture(matlab.unittest.fixtures.PathFixture(f));
            end
        end
    end

    methods
        function t = towers(~, n)
            % n made-up towers within about 0.5 degree of the receiver
            s = RandStream("mt19937ar", Seed=11);
            t = [38.5 + rand(s, n, 1) - 0.5, -98.5 + rand(s, n, 1) - 0.5];
        end
        function tf = inside(~, zone, pts)
            % True for each point inside the zone or on its edge
            tf = isinterior(polyshape(zone(:, 2), zone(:, 1)), pts(:, 2), pts(:, 1));
        end
    end

    methods (Test)
        function square_by_hand(tc)
            % Four towers at the corners of a 1 degree square, one inside
            % it, and the receiver at its center. The hull is the four
            % corners, closed: 5 rows, and an area of 1 square degree.
            % Farthest tower: a corner. The inside tower is at 38.6 N
            corner = [38 -99; 38 -98; 39 -98; 39 -99];
            z = mitigation_zone_rev1(1, tc.Rx, [corner; 38.6 -98.4]);
            tc.verifyEqual(z.n_towers, 5);
            tc.verifyEqual(z.hull(1, :), z.hull(end, :));
            tc.verifySize(z.hull, [5 2]);
            tc.verifyEqual(sortrows(z.hull(1:4, :)), sortrows(corner));
            tc.verifyEqual(polyarea(z.hull(:, 2), z.hull(:, 1)), 1, AbsTol=1e-12);
            tc.verifyFalse(z.hull_from_azimuth);
            tc.verifyTrue(z.hull_simple && z.hull_contains_rx);
            % By hand: 0.5 degree of latitude is 55.5 km and 0.5 degree of
            % longitude at 38 N is 0.5*111.32*cos(38 deg) = 43.9 km, so the
            % corners at 38 N are sqrt(55.5^2 + 43.9^2) = 70.8 km away
            tc.verifyEqual(z.max_km, 70.8, AbsTol=0.2);
        end

        function farthest_tower_on_the_ellipsoid(tc)
            % One degree of latitude centered on 39 N is 111.016 km on WGS84
            % (111132.95 - 559.85*cos(78 deg) + 1.17*cos(156 deg) m), as
            % Part 0 measures it. On a sphere of 6371 km it is 111.195 km
            z = mitigation_zone_rev1(1, tc.Rx, [39.5 -98.5; 38.6 -98.5]);
            tc.verifyEqual(z.max_km, 111.016, AbsTol=0.005);
        end

        function hull_holds_every_tower_and_the_receiver(tc)
            t = tc.towers(40);
            z = mitigation_zone_rev1(1, tc.Rx, t);
            tc.verifyEqual(z.n_towers, 40);
            tc.verifyTrue(all(tc.inside(z.hull, [t; tc.Rx])));
            tc.verifyTrue(z.hull_simple && z.hull_contains_rx && z.azimuth_simple && z.azimuth_contains_rx);
            tc.verifyEqual(z.azimuth(1, :), z.azimuth(end, :));
            tc.verifyGreaterThan(height(z.azimuth), 300);                  % a vertex for each degree
        end

        function receiver_outside_the_towers_is_inside_the_zone(tc)
            % Every tower is north-east of the receiver. The zone still
            % holds the receiver (RT-120)
            t = tc.towers(20) + [1 1];
            z = mitigation_zone_rev1(1, tc.Rx, t);
            tc.verifyTrue(tc.inside(z.hull, tc.Rx));
            tc.verifyTrue(z.hull_contains_rx);
        end

        function zones_nest(tc)
            % The first 12 towers are also among the 40: their hull is
            % inside the hull of the 40
            t = tc.towers(40);
            small = mitigation_zone_rev1(1, tc.Rx, t(1:12, :));
            large = mitigation_zone_rev1(1, tc.Rx, t);
            tc.verifyTrue(all(tc.inside(large.hull, small.hull)));
            tc.verifyLessThanOrEqual(small.max_km, large.max_km);
        end

        function no_towers_no_zone(tc)
            z = mitigation_zone_rev1(1, tc.Rx, zeros(0, 2));
            tc.verifyEqual(z.n_towers, 0);
            tc.verifyEmpty(z.hull);
            tc.verifyEmpty(z.azimuth);
            tc.verifyTrue(isnan(z.max_km));
            tc.verifyFalse(z.hull_contains_rx);
        end

        function one_or_two_towers_use_the_azimuth_zone(tc)
            % One tower and the receiver are a line, not a hull. Two towers
            % in line with the receiver too. The azimuth zone takes its
            % place, as in p2_zones_rev2, and nothing stops
            for t = {[38.9 -98.5], [38.9 -98.5; 38.7 -98.5], [38.6 -98.5; 38.7 -98.5; 38.8 -98.5]}
                z = mitigation_zone_rev1(1, tc.Rx, t{1});
                tc.verifyEqual(z.n_towers, height(t{1}));
                tc.verifyTrue(z.hull_from_azimuth);
                tc.verifyEqual(z.hull, z.azimuth);
                tc.verifyGreaterThan(height(z.hull), 3);
                tc.verifyTrue(z.hull_contains_rx);
            end
            z = mitigation_zone_rev1(1, tc.Rx, [38.9 -98.5; 38.5 -98.0]);  % two towers that aren't in line: a triangle
            tc.verifyFalse(z.hull_from_azimuth);
            tc.verifySize(z.hull, [4 2]);
        end

        function azimuth_zone_reaches_the_tower(tc)
            % One tower 50 km due north on the sphere that radial_bound_rev2
            % uses. The zone reaches 50 km there, rounded up to a whole km
            % (50 or 51), and 1 km where there is no tower (its floor)
            [lat, lon] = reckon(tc.Rx(1), tc.Rx(2), km2deg(50), 0);
            z = mitigation_zone_rev1(1, tc.Rx, [lat lon]);
            d = deg2km(distance(tc.Rx(1), tc.Rx(2), z.azimuth(:, 1), z.azimuth(:, 2)));
            tc.verifyGreaterThanOrEqual(max(d), 50 - 1e-6);
            tc.verifyLessThanOrEqual(max(d), 51 + 1e-6);
            tc.verifyEqual(min(d), 1, AbsTol=1e-6);
            north = azimuth(tc.Rx(1), tc.Rx(2), z.azimuth(d > 49, 1), z.azimuth(d > 49, 2));
            tc.verifyTrue(all(north <= 1.001 | north >= 358.999));
        end

        function several_antennas(tc)
            % Two antennas 0.02 degree apart. The zone holds both
            rx = [38.5 -98.5 10; 38.52 -98.5 12];
            t = tc.towers(30);
            z = mitigation_zone_rev1(1, rx, t);
            tc.verifyTrue(all(tc.inside(z.hull, [t; rx(:, 1:2)])));
            tc.verifyTrue(z.hull_contains_rx && z.azimuth_contains_rx);
            % Farthest tower: from its nearest antenna, so no more than from
            % either one alone
            one = mitigation_zone_rev1(1, rx(1, :), t);
            two = mitigation_zone_rev1(1, rx(2, :), t);
            tc.verifyLessThanOrEqual(z.max_km, min(one.max_km, two.max_km) + 1e-9);
        end

        function bad_input_stops(tc)
            tc.verifyError(@() mitigation_zone_rev1(1, tc.Rx, [38.6 NaN]), "agg:Zone");
            tc.verifyError(@() mitigation_zone_rev1(1, zeros(0, 2), [38.6 -98.5]), "agg:Zone");
            tc.verifyError(@() mitigation_zone_rev1(1, [NaN -98.5], [38.6 -98.5]), "agg:Zone");
        end
    end
end
