import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:kage_no_machi/tsuma_2d/data/courts_of_stone_data.dart';
import 'package:kage_no_machi/tsuma_2d/data/tsuma_map_data.dart';
import 'package:kage_no_machi/tsuma_2d/render/tsuma_landscape_renderer.dart';

void main() {
  setUpAll(CourtsOfStoneSdf.ensureSyncLoadedForTest);

  group('TsumaMapData', () {
    test('contains complete extracted Tsuma entity counts', () {
      expect(TsumaMapData.worldScale, 1.35);
      expect(TsumaMapData.buildings.length, greaterThanOrEqualTo(220));
      expect(TsumaMapData.spans.length, 21);
      expect(TsumaMapData.gates.length, 20);
      expect(TsumaMapData.walls.length, 8);
      expect(TsumaMapData.plazas.length, 7);
      expect(TsumaMapData.boats.length, 7);
      expect(TsumaMapData.mountainSpiresUV.length, 22);
    });

    test('water SDF separates rivers, harbor basin, and dry peninsulas', () {
      // Center of Gate of Tsuma West River channel (u=0.138, v=0.570)
      final westRiver = TsumaMapData.sampleWaterField(
        TsumaMapData.mapUToX(0.138),
        TsumaMapData.mapVToZ(0.570),
      );
      expect(westRiver.signedDist, lessThan(0));

      // Center of Central Harbor basin (u=0.402, v=0.842)
      final harbor = TsumaMapData.sampleWaterField(
        TsumaMapData.mapUToX(0.402),
        TsumaMapData.mapVToZ(0.842),
      );
      expect(harbor.signedDist, lessThan(0));

      // Pagoda Peninsula dry land (u=0.312, v=0.844)
      final peninsula = TsumaMapData.sampleWaterField(
        TsumaMapData.mapUToX(0.312),
        TsumaMapData.mapVToZ(0.844),
      );
      expect(peninsula.signedDist, greaterThan(0));

      // Poisoned Water Sake House ground (u=0.546, v=0.614)
      final sakeHouse = TsumaMapData.sampleWaterField(
        TsumaMapData.mapUToX(0.546),
        TsumaMapData.mapVToZ(0.614),
      );
      expect(sakeHouse.signedDist, greaterThan(0));
    });

    test('flora generator places crags and trees on valid dry ground', () {
      final flora = TsumaLandscapeRenderer.flora;
      expect(flora, isNotEmpty);
      for (final f in flora) {
        if (f.kind != Tsuma2dFloraKind.crag) {
          final wf = TsumaMapData.sampleWaterField(f.x, f.z);
          expect(wf.signedDist, greaterThan(1.5));
        }
      }
    });

    test('maps full Courts of Stone atlas 1:1 with NE-facing Tsuma', () {
      final sdf = CourtsOfStoneSdf.maybeInstance;
      expect(sdf, isNotNull);

      final landSettlements = CourtsOfStoneData.cosSettlements
          .where((s) => !s.isWaterLandmark)
          .toList();
      final waterLandmarks = CourtsOfStoneData.cosSettlements
          .where((s) => s.isWaterLandmark)
          .toList();
      expect(landSettlements.length, 23);
      expect(waterLandmarks.length, 3);

      for (final s in landSettlements) {
        final d = sdf!.sampleWaterDist(
          CourtsOfStoneData.fxToWorldX(s.fx),
          CourtsOfStoneData.fyToWorldZ(s.fy),
        );
        expect(d, greaterThan(100), reason: '${s.name} not inland ($d)');
      }

      for (final w in waterLandmarks) {
        final d = sdf!.sampleWaterDist(
          CourtsOfStoneData.fxToWorldX(w.fx),
          CourtsOfStoneData.fyToWorldZ(w.fy),
        );
        expect(d, lessThan(0), reason: '${w.name} not in water ($d)');
      }

      expect(CourtsOfStoneData.cosMountains.length, 42);
      for (final m in CourtsOfStoneData.cosMountains) {
        final d = sdf!.sampleWaterDist(
          CourtsOfStoneData.fxToWorldX(m.fx),
          CourtsOfStoneData.fyToWorldZ(m.fy),
        );
        expect(
          d,
          greaterThan(180),
          reason: 'Mountain $m too close to water ($d)',
        );
      }

      for (final rb in CourtsOfStoneData.placeholderBuildings) {
        final d = sdf!.sampleWaterDist(
          CourtsOfStoneData.fxToWorldX(rb.u),
          CourtsOfStoneData.fyToWorldZ(rb.v),
        );
        expect(d, greaterThan(45), reason: '${rb.id} encroaches water ($d)');
      }

      for (final rw in CourtsOfStoneData.placeholderWalls) {
        for (final p in rw.pointsUV) {
          final d = sdf!.sampleWaterDist(
            CourtsOfStoneData.fxToWorldX(p.$1),
            CourtsOfStoneData.fyToWorldZ(p.$2),
          );
          expect(
            d,
            greaterThan(30),
            reason: '${rw.id} point $p encroaches water ($d)',
          );
        }
      }

      for (final boat in CourtsOfStoneData.seaVessels) {
        final d = sdf!.sampleWaterDist(
          CourtsOfStoneData.fxToWorldX(boat.u),
          CourtsOfStoneData.fyToWorldZ(boat.v),
        );
        expect(
          d,
          lessThan(-150),
          reason: '${boat.id} is not in open water ($d)',
        );
      }

      // Rotated Tsuma harbor (v=0.90) points NE (+x, +z) onto the Tangu
      // River, while northern spires (v=0.18) point SW (-x, -z).
      final harborW = CourtsOfStoneData.tsumaUvToWorld(0.45, 0.90);
      final mountainW = CourtsOfStoneData.tsumaUvToWorld(0.45, 0.18);
      expect(harborW.x, greaterThan(0));
      expect(harborW.z, greaterThan(0));
      expect(mountainW.x, lessThan(0));
      expect(mountainW.z, lessThan(0));
    });

    test('regional roads avoid mountains and unbridged water cleanly', () {
      final sdf = CourtsOfStoneSdf.maybeInstance!;
      final bridges = [
        for (final sp in CourtsOfStoneData.placeholderSpans)
          if (sp.isBridge)
            (
              x: CourtsOfStoneData.fxToWorldX((sp.u0 + sp.u1) * 0.5),
              z: CourtsOfStoneData.fyToWorldZ((sp.v0 + sp.v1) * 0.5),
            ),
      ];

      ({double x, double z}) catmull(
        ({double x, double z}) p0,
        ({double x, double z}) p1,
        ({double x, double z}) p2,
        ({double x, double z}) p3,
        double t,
      ) {
        final t2 = t * t;
        final t3 = t2 * t;
        return (
          x:
              0.5 *
              ((2 * p1.x) +
                  (-p0.x + p2.x) * t +
                  (2 * p0.x - 5 * p1.x + 4 * p2.x - p3.x) * t2 +
                  (-p0.x + 3 * p1.x - 3 * p2.x + p3.x) * t3),
          z:
              0.5 *
              ((2 * p1.z) +
                  (-p0.z + p2.z) * t +
                  (2 * p0.z - 5 * p1.z + 4 * p2.z - p3.z) * t2 +
                  (-p0.z + 3 * p1.z - 3 * p2.z + p3.z) * t3),
        );
      }

      for (var ri = 0; ri < CourtsOfStoneData.worldCosRoads.length; ri++) {
        final pts = CourtsOfStoneData.worldCosRoads[ri].pts;
        for (var i = 0; i < pts.length - 1; i++) {
          final p0 = (
            x: i == 0 ? pts[0].$1 : pts[i - 1].$1,
            z: i == 0 ? pts[0].$3 : pts[i - 1].$3,
          );
          final p1 = (x: pts[i].$1, z: pts[i].$3);
          final p2 = (x: pts[i + 1].$1, z: pts[i + 1].$3);
          final p3 = (
            x: i + 2 >= pts.length ? pts.last.$1 : pts[i + 2].$1,
            z: i + 2 >= pts.length ? pts.last.$3 : pts[i + 2].$3,
          );
          for (var s = 0; s <= 20; s++) {
            final w = catmull(p0, p1, p2, p3, s / 20.0);
            final tl = CourtsOfStoneData.worldToTsumaLocal(w.x, w.z);
            for (
              var si = 0;
              si < TsumaMapData.worldMountainSpires.length;
              si++
            ) {
              final sp = TsumaMapData.worldMountainSpires[si];
              final dx = (tl.x - sp.$1) / sp.$4;
              final dz = (tl.z - sp.$2) / sp.$5;
              expect(
                math.sqrt(dx * dx + dz * dz),
                greaterThanOrEqualTo(1.02),
                reason: 'Road $ri seg $i hits Tsuma spire[$si]',
              );
            }
            for (var mi = 0; mi < CourtsOfStoneData.cosMountains.length; mi++) {
              final m = CourtsOfStoneData.cosMountains[mi];
              final mx = CourtsOfStoneData.fxToWorldX(m.fx);
              final mz = CourtsOfStoneData.fyToWorldZ(m.fy);
              final dx = (w.x - mx) / (m.radXM * 1.45);
              final dz = (w.z - mz) / (m.radZM * 1.45);
              expect(
                math.sqrt(dx * dx + dz * dz),
                greaterThanOrEqualTo(1.02),
                reason: 'Road $ri seg $i hits cosMountain[$mi]',
              );
            }
            final sd = sdf.sampleWaterDist(w.x, w.z);
            final nearBridge = bridges.any(
              (b) =>
                  (w.x - b.x) * (w.x - b.x) + (w.z - b.z) * (w.z - b.z) < 78400,
            );
            if (!nearBridge) {
              expect(
                sd,
                greaterThanOrEqualTo(-8.0),
                reason: 'Road $ri seg $i enters unbridged water ($sd)',
              );
            }
            if (tl.x.abs() < 510 && tl.z > -360 && tl.z < 390) {
              expect(
                TsumaMapData.sampleWaterField(tl.x, tl.z).signedDist,
                greaterThanOrEqualTo(1.0),
                reason: 'Road $ri seg $i enters Tsuma channel',
              );
            }
          }
        }
      }

      // Zero marching-squares saddles in Tangu River corridor around Tsuma
      for (var y = 0; y < sdf.height - 1; y++) {
        final fy = (y + 0.5) / (sdf.height - 1);
        if (fy < 0.10 || fy > 0.20) continue;
        for (var x = 0; x < sdf.width - 1; x++) {
          final fx = (x + 0.5) / (sdf.width - 1);
          if (fx < 0.47 || fx > 0.585) continue;
          final v00 = sdf.cellAt(x, y);
          final v10 = sdf.cellAt(x + 1, y);
          final v11 = sdf.cellAt(x + 1, y + 1);
          final v01 = sdf.cellAt(x, y + 1);
          var mask = 0;
          if (v00 >= 0) mask |= 1;
          if (v10 >= 0) mask |= 2;
          if (v11 >= 0) mask |= 4;
          if (v01 >= 0) mask |= 8;
          expect(
            mask != 5 && mask != 10,
            isTrue,
            reason: 'Water pinch saddle at fx=$fx fy=$fy',
          );
        }
      }
    });
  });
}
