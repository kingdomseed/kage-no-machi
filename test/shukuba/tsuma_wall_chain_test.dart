import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:kage_no_machi/shukuba/world/tsuma_city_plan.dart';
import 'package:kage_no_machi/shukuba/world/tsuma_terrain.dart';
import 'package:kage_no_machi/shukuba/world/tsuma_wall_chain.dart';
import 'package:vector_math/vector_math.dart';

void main() {
  group('buildModularWallChain', () {
    test(
      'tiles a flat straight run evenly with end piers and stretch factor',
      () {
        // Clear trim = (0.83 - 0.40) = 0.43 m each end => total trim = 0.86 m.
        // 24.86 m polyline -> 24.00 m bay span -> exact 3 bays at scaleX == 1.
        final placements = buildModularWallChain(
          id: 'test_straight',
          pointsXZ: [Vector2(0, 0), Vector2(24.86, 0)],
          kit: TsumaWallKitSpec.estateTsujibei,
          sampleGroundY: (_, _) => 2.5,
        );

        final piers = placements
            .where((p) => p.name.contains('_pier_'))
            .toList();
        final bays = placements
            .where((p) => !p.name.contains('_pier_'))
            .toList();

        expect(piers, hasLength(2));
        expect(bays, hasLength(3));
        for (final bay in bays) {
          expect(bay.scaleX, closeTo(1.0, 1e-6));
          expect(bay.y, closeTo(2.46, 1e-6));
          expect(bay.yaw, closeTo(0.0, 1e-6));
        }

        // Adjacent bays are micro-staggered so they share 0 coplanar faces.
        expect((bays[0].z - bays[1].z).abs(), greaterThanOrEqualTo(0.004));
        expect((bays[1].z - bays[2].z).abs(), greaterThanOrEqualTo(0.004));
      },
    );

    test('stretches a short single-bay run cleanly', () {
      final placements = buildModularWallChain(
        id: 'test_short',
        pointsXZ: [Vector2(0, 0), Vector2(9.2, 0)],
        kit: TsumaWallKitSpec.estateTsujibei,
        sampleGroundY: (_, _) => 1.0,
      );

      final piers = placements.where((p) => p.name.contains('_pier_')).toList();
      final bays = placements.where((p) => !p.name.contains('_pier_')).toList();

      expect(piers, hasLength(2));
      expect(bays, hasLength(1));
      expect(bays.single.scaleX, closeTo((9.2 - 0.86) / 8.0, 1e-6));
      expect(bays.single.x, closeTo(4.6, 1e-6));
    });

    test('aligns 90-degree L-corner pier square without bay overlap', () {
      final placements = buildModularWallChain(
        id: 'test_corner',
        pointsXZ: [Vector2(0, 0), Vector2(20, 0), Vector2(20, 20)],
        kit: TsumaWallKitSpec.estateTsujibei,
        sampleGroundY: (_, _) => 0.0,
      );

      final piers = placements.where((p) => p.name.contains('_pier_')).toList();
      final bays = placements.where((p) => !p.name.contains('_pier_')).toList();

      expect(piers, hasLength(3));
      // Corner pier stays square to incoming segment (yaw ~= 0).
      expect(piers[1].yaw, closeTo(0.0, 1e-6));

      // No bay center lies inside the 90-degree corner pier footprint.
      for (final bay in bays) {
        final dx = bay.x - 20.0;
        final dz = bay.z;
        final distToCorner = math.sqrt(dx * dx + dz * dz);
        expect(distToCorner, greaterThan(1.5));
      }
    });

    test('inserts intermediate dan-chigai step piers on hillside climb', () {
      // +2.2 m rise across 48 m triggers step piers under 0.48 m max delta.
      double slopeY(double x, double z) => (x / 48.0) * 2.2;

      final placements = buildModularWallChain(
        id: 'test_hillside',
        pointsXZ: [Vector2(0, 0), Vector2(48, 0)],
        kit: TsumaWallKitSpec.sanctuaryIshigaki,
        sampleGroundY: slopeY,
      );

      final piers = placements.where((p) => p.name.contains('_pier_')).toList();
      final bays = placements.where((p) => !p.name.contains('_pier_')).toList();

      expect(piers.length, greaterThan(2));
      expect(bays, isNotEmpty);

      // Map each flight index to its horizontal level Y.
      final flightYByIndex = <int, double>{};
      for (final bay in bays) {
        final flightStr = bay.name.split('_f').last.split('_b').first;
        final flightIdx = int.parse(flightStr);
        flightYByIndex[flightIdx] = bay.y;
      }

      // Every interior/step pier sits at least as high as both adjacent flights.
      for (var i = 1; i < piers.length - 1; i++) {
        final prevFlightY = flightYByIndex[i - 1] ?? piers[i].y;
        final nextFlightY = flightYByIndex[i] ?? piers[i].y;
        expect(
          piers[i].y,
          greaterThanOrEqualTo(math.max(prevFlightY, nextFlightY) - 1e-6),
        );
      }
    });

    test(
      'keeps Magistrate West Garden wall #062 on dry cliff bluff above river',
      () {
        const terrain = TsumaTerrain();
        final magWall = TsumaCityPlan.walls.firstWhere(
          (w) => w.id == 'wall_magistrate_west_garden',
        );
        final pts = [
          for (final p in magWall.pointsUV)
            Vector2(TsumaTerrain.mapUToX(p.$1), TsumaTerrain.mapVToZ(p.$2)),
        ];
        final placements = buildModularWallChain(
          id: magWall.id,
          pointsXZ: pts,
          kit: TsumaWallKitSpec.estateTsujibei,
          sampleGroundY: terrain.sampleRawTerrain,
          scaleY: 3.3 / 3.5,
        );

        expect(placements, isNotEmpty);
        for (final p in placements) {
          final groundY = terrain.sampleRawTerrain(p.x, p.z);
          expect(
            groundY,
            greaterThanOrEqualTo(3.5),
            reason: '${p.name} at (${p.x}, ${p.z}) groundY=$groundY < 3.5m',
          );
          expect(
            p.y,
            greaterThanOrEqualTo(3.4),
            reason: '${p.name} at (${p.x}, ${p.z}) y=${p.y} < 3.4m',
          );
          final pavDx = p.x - TsumaTerrain.mapUToX(0.142);
          final pavDz = p.z - TsumaTerrain.mapVToZ(0.424);
          expect(
            math.sqrt(pavDx * pavDx + pavDz * pavDz),
            greaterThanOrEqualTo(3.2),
            reason: '${p.name} too close to magistrate_garden_pav',
          );
        }
      },
    );
  });
}
