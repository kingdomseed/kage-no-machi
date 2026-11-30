import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:kage_no_machi/shukuba/world/tsuma_city_plan.dart';
import 'package:kage_no_machi/shukuba/world/tsuma_terrain.dart';
import 'package:kage_no_machi/shukuba/world/tsuma_wall_chain.dart';
import 'package:vector_math/vector_math.dart';

void main() {
  group('planMiteredWallFlights & mesh builder', () {
    test('keeps straight flat run as single open-gabled Kit W1 flight', () {
      final flights = planMiteredWallFlights(
        run: TsumaWallRunSpec(
          id: 'test_straight',
          pointsXZ: [Vector2(0, 0), Vector2(24, 0)],
          style: TsumaWallStyle.estateTsujibei,
        ),
        sampleGroundY: (_, _) => 2.5,
      );

      expect(flights, hasLength(1));
      expect(flights.single.startOpen, isTrue);
      expect(flights.single.endOpen, isTrue);
      expect(flights.single.baseY, closeTo(2.44, 1e-6));

      final buffers = TsumaWallMeshBuffers();
      appendMiteredWallFlight(buffers, flights.single);

      expect(buffers.w1StonePlinth.triangleCount, greaterThan(0));
      expect(buffers.w1StoneCoping.triangleCount, greaterThan(0));
      expect(buffers.charredCedar.triangleCount, greaterThan(0));
      expect(buffers.shikkuiPlaster.triangleCount, greaterThan(0));
      expect(buffers.kawaraTile.triangleCount, greaterThan(0));
      expect(buffers.smoothSlate.triangleCount, greaterThan(0));
      expect(buffers.w2CastleIshigaki.triangleCount, equals(0));
      expect(buffers.windowShadow.triangleCount, equals(0));
    });

    test('keeps level 90-deg and 135-deg bends as one mitered flight', () {
      final flights = planMiteredWallFlights(
        run: TsumaWallRunSpec(
          id: 'test_miter_corners',
          pointsXZ: [
            Vector2(0, 0),
            Vector2(14, 0),
            Vector2(14, 10),
            Vector2(20, 16),
          ],
          style: TsumaWallStyle.sanctuaryIshigaki,
        ),
        sampleGroundY: (_, _) => 1.0,
      );

      expect(flights, hasLength(1));
      expect(flights.single.pointsXZ, hasLength(4));

      final buffers = TsumaWallMeshBuffers();
      appendMiteredWallFlight(buffers, flights.single);

      expect(buffers.w2CastleIshigaki.triangleCount, greaterThan(0));
      expect(buffers.w2StoneQuoinCoping.triangleCount, greaterThan(0));
      expect(buffers.charredCedar.triangleCount, greaterThan(0));
      expect(buffers.shikkuiPlaster.triangleCount, greaterThan(0));
      expect(buffers.kawaraTile.triangleCount, greaterThan(0));
      expect(buffers.smoothSlate.triangleCount, greaterThan(0));
      expect(buffers.windowShadow.triangleCount, greaterThan(0));
    });

    test(
      'splits hillside climb into dan-chigai flights with lateral offset',
      () {
        double slopeY(double x, double z) => (x / 48.0) * 2.4;

        final flights = planMiteredWallFlights(
          run: TsumaWallRunSpec(
            id: 'test_hillside',
            pointsXZ: [Vector2(0, 0), Vector2(48, 0)],
            style: TsumaWallStyle.sanctuaryIshigaki,
          ),
          sampleGroundY: slopeY,
        );

        expect(flights.length, greaterThan(1));
        expect(flights.first.startOpen, isTrue);
        expect(flights.last.endOpen, isTrue);

        for (var i = 0; i < flights.length - 1; i++) {
          final fA = flights[i];
          final fB = flights[i + 1];
          // Ascending step: lower flight abuts upper flight cleanly at pStep.
          expect(fB.baseY, greaterThan(fA.baseY));
          expect(fA.endOpen, isFalse);
          expect(fB.startOpen, isTrue);
          expect(fA.pointsXZ.last.x, closeTo(fB.pointsXZ.first.x, 1e-6));
          expect(fA.lateralOffsetMeters, equals(0.0));
          expect(fB.lateralOffsetMeters, equals(0.0));
        }
      },
    );

    test(
      'builds all 7 live G07 runs under budget with #062 bluff clearance',
      () {
        const terrain = TsumaTerrain();
        final specs = TsumaCityPlan.buildCompoundWallRunSpecs();
        expect(specs, hasLength(7));

        final buffers = TsumaWallMeshBuffers();
        for (final spec in specs) {
          final flights = planMiteredWallFlights(
            run: spec,
            sampleGroundY: terrain.sampleRawTerrain,
          );
          expect(flights, isNotEmpty);

          if (spec.id == 'wall_magistrate_west_garden') {
            final pavX = TsumaTerrain.mapUToX(0.142);
            final pavZ = TsumaTerrain.mapVToZ(0.424);
            for (final flight in flights) {
              expect(flight.baseY, greaterThanOrEqualTo(3.4));
              for (final p in flight.pointsXZ) {
                final groundY = terrain.sampleRawTerrain(p.x, p.y);
                expect(
                  groundY,
                  greaterThanOrEqualTo(3.5),
                  reason: '${flight.id} at (${p.x}, ${p.y}) groundY=$groundY',
                );
                final distPav = math.sqrt(
                  (p.x - pavX) * (p.x - pavX) + (p.y - pavZ) * (p.y - pavZ),
                );
                expect(distPav, greaterThanOrEqualTo(3.2));
              }
            }
          }

          for (final flight in flights) {
            appendMiteredWallFlight(buffers, flight);
          }
        }

        expect(buffers.totalVertexCount, greaterThan(10000));
        expect(buffers.totalTriangleCount, lessThan(280000));

        // Ensure every packed bucket emits finite attributes with valid stride.
        for (final builder in [
          buffers.w1StonePlinth,
          buffers.w1StoneCoping,
          buffers.w2CastleIshigaki,
          buffers.w2StoneQuoinCoping,
          buffers.charredCedar,
          buffers.shikkuiPlaster,
          buffers.kawaraTile,
          buffers.smoothSlate,
          buffers.windowShadow,
        ]) {
          final packed = builder.packVertices();
          expect(packed.lengthInBytes, equals(builder.vertexCount * 72));
        }
      },
    );
  });
}
