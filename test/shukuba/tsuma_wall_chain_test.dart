import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:kage_no_machi/shukuba/world/tsuma_city_plan.dart';
import 'package:kage_no_machi/shukuba/world/tsuma_terrain.dart';
import 'package:kage_no_machi/shukuba/world/tsuma_wall_chain.dart';
import 'package:vector_math/vector_math.dart';

void main() {
  group('planMiteredWallFlights & G07 v2 mesh builder', () {
    test(
      'sweeps Option 1A and 1B sloping estate walls as smooth single runs',
      () {
        double slopeY(double x, double z) => 2.0 + (x / 24.0) * 1.8;

        for (final style in const [
          TsumaWallStyle.estateTsujibeiPlaster,
          TsumaWallStyle.estateTsujibeiWainscot,
        ]) {
          final flights = planMiteredWallFlights(
            run: TsumaWallRunSpec(
              id: 'test_${style.name}',
              pointsXZ: [Vector2(0, 0), Vector2(24, 0)],
              style: style,
            ),
            sampleGroundY: slopeY,
          );

          expect(flights, hasLength(1));
          final flight = flights.single;
          expect(flight.isSmoothTerrainRun, isTrue);
          expect(flight.startOpen, isTrue);
          expect(flight.endOpen, isTrue);
          expect(flight.pointsXZ.length, greaterThan(4));
          expect(
            flight.baseYPerPoint.last,
            greaterThan(flight.baseYPerPoint.first),
          );

          for (var i = 1; i < flight.baseYPerPoint.length; i++) {
            expect(
              flight.baseYPerPoint[i],
              greaterThanOrEqualTo(flight.baseYPerPoint[i - 1] - 1e-6),
            );
          }

          final buffers = TsumaWallMeshBuffers();
          appendMiteredWallFlight(buffers, flight, sampleGroundY: slopeY);

          expect(buffers.ashlarTerrace.triangleCount, greaterThan(0));
          expect(buffers.charredCedar.triangleCount, greaterThan(0));
          expect(buffers.shikkuiPlaster.triangleCount, greaterThan(0));
          expect(buffers.kawaraTile.triangleCount, greaterThan(0));
          expect(buffers.smoothSlate.triangleCount, greaterThan(0));
          expect(buffers.dressedGranite.triangleCount, equals(0));
          expect(buffers.boardwalkPlanks.triangleCount, equals(0));
        }
      },
    );

    test(
      'builds Amaterasu elevated fine-ashlar terrace >= 4.8 m with windows',
      () {
        final flights = planMiteredWallFlights(
          run: TsumaWallRunSpec(
            id: 'test_amaterasu',
            pointsXZ: [
              Vector2(0, 0),
              Vector2(14, 0),
              Vector2(14, 12),
              Vector2(22, 20),
            ],
            style: TsumaWallStyle.sanctuaryTerraceAshlar,
            exteriorNormalSign: -1,
          ),
          sampleGroundY: (x, z) => 8.0,
        );

        expect(flights, hasLength(1));
        final flight = flights.single;
        expect(flight.outerFootYPerPoint, isNotNull);
        for (var i = 0; i < flight.pointsXZ.length; i++) {
          final drop = flight.baseYPerPoint[i] - flight.outerFootYPerPoint![i];
          expect(drop, greaterThanOrEqualTo(4.79));
        }

        final buffers = TsumaWallMeshBuffers();
        appendMiteredWallFlight(buffers, flight);

        expect(buffers.ashlarTerrace.triangleCount, greaterThan(0));
        expect(buffers.dressedGranite.triangleCount, greaterThan(0));
        expect(buffers.charredCedar.triangleCount, greaterThan(0));
        expect(buffers.shikkuiPlaster.triangleCount, greaterThan(0));
        expect(buffers.kawaraTile.triangleCount, greaterThan(0));
        expect(buffers.smoothSlate.triangleCount, greaterThan(0));
        expect(buffers.windowShadow.triangleCount, greaterThan(0));
      },
    );

    test('builds rounded Academy piling boardwalk with descending stairs', () {
      final flights = planMiteredWallFlights(
        run: TsumaWallRunSpec(
          id: 'test_academy_boardwalk',
          pointsXZ: [Vector2(0, 20), Vector2(0, 0), Vector2(24, 0)],
          style: TsumaWallStyle.academyPilingBoardwalk,
          exteriorNormalSign: -1,
          roundedCornerIndices: const [1],
          cornerFilletRadiusMeters: 7,
          stairFractions: const [0.65],
        ),
        sampleGroundY: (_, _) => 2.2,
      );

      expect(flights, hasLength(1));
      expect(flights.single.pointsXZ.length, greaterThan(10));

      final buffers = TsumaWallMeshBuffers();
      appendMiteredWallFlight(
        buffers,
        flights.single,
        sampleGroundY: (_, _) => 2.2,
      );

      expect(buffers.boardwalkPlanks.triangleCount, greaterThan(0));
      expect(buffers.warmTimber.triangleCount, greaterThan(0));
      expect(buffers.charredCedar.triangleCount, greaterThan(0));
      expect(buffers.shikkuiPlaster.triangleCount, equals(0));
      expect(buffers.kawaraTile.triangleCount, equals(0));
      expect(buffers.ashlarTerrace.triangleCount, equals(0));
    });

    test('preserves stepped dan-chigai flights when explicitly enabled', () {
      double slopeY(double x, double z) => (x / 48.0) * 2.4;

      final flights = planMiteredWallFlights(
        run: TsumaWallRunSpec(
          id: 'test_hillside_stepped',
          pointsXZ: [Vector2(0, 0), Vector2(48, 0)],
          style: TsumaWallStyle.sanctuaryTerraceAshlar,
          steppedFlights: true,
        ),
        sampleGroundY: slopeY,
      );

      expect(flights.length, greaterThan(1));
      expect(flights.first.startOpen, isTrue);
      expect(flights.last.endOpen, isTrue);

      for (var i = 0; i < flights.length - 1; i++) {
        final fA = flights[i];
        final fB = flights[i + 1];
        expect(fB.baseY, greaterThan(fA.baseY));
        expect(fA.endOpen, isFalse);
        expect(fB.startOpen, isTrue);
        expect(fA.pointsXZ.last.x, closeTo(fB.pointsXZ.first.x, 1e-6));
      }
    });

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
          expect(flights, hasLength(1));

          if (spec.id == 'wall_magistrate_west_garden') {
            final pavX = TsumaTerrain.mapUToX(0.142);
            final pavZ = TsumaTerrain.mapVToZ(0.424);
            final flight = flights.single;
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
              expect(distPav, greaterThanOrEqualTo(3.1));
            }
          }

          for (final flight in flights) {
            appendMiteredWallFlight(
              buffers,
              flight,
              sampleGroundY: terrain.sampleRawTerrain,
            );
          }
        }

        expect(buffers.totalVertexCount, greaterThan(10000));
        expect(buffers.totalTriangleCount, lessThan(280000));

        for (final builder in [
          buffers.ashlarTerrace,
          buffers.dressedGranite,
          buffers.charredCedar,
          buffers.warmTimber,
          buffers.boardwalkPlanks,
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
