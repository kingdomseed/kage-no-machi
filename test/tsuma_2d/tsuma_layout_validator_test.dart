import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:kage_no_machi/tsuma_2d/data/tsuma_map_data.dart';
import 'package:kage_no_machi/tsuma_2d/render/tsuma_landscape_renderer.dart';
import 'package:kage_no_machi/tsuma_2d/verify/tsuma_layout_validator.dart';

Tsuma2dBuilding _sample({
  required String id,
  required Tsuma2dBuildingShape shape,
  required double u,
  required double v,
  Tsuma2dOrientation orientation = Tsuma2dOrientation.nw,
  double w = 36,
  double d = 28,
  double tA = 7,
  double tB = 7,
  Tsuma2dOrientation? gateSide,
  double gateGap = 0,
}) => Tsuma2dBuilding(
  id: id,
  district: 'Test',
  kind: Tsuma2dBuildingKind.landmark,
  u: u,
  v: v,
  widthMeters: w,
  depthMeters: d,
  yawRadians: 0.25,
  wallHeightMeters: 5,
  roofHeightMeters: 2.4,
  shape: shape,
  orientation: orientation,
  wingThicknessA: tA,
  wingThicknessB: tB,
  gateSide: gateSide,
  gateGapMeters: gateGap,
  quadrant: 'q1',
);

void main() {
  group('TsumaLayoutValidator', () {
    test('decomposes L, U, T, and courtyard shapes with zero self-overlap', () {
      for (final o in const [
        Tsuma2dOrientation.nw,
        Tsuma2dOrientation.ne,
        Tsuma2dOrientation.se,
        Tsuma2dOrientation.sw,
      ]) {
        final b = _sample(
          id: 'l_$o',
          shape: Tsuma2dBuildingShape.lShape,
          orientation: o,
          u: 0.5,
          v: 0.5,
        );
        expect(TsumaLayoutValidator.decomposeBuilding(b).length, 2);
        expect(TsumaLayoutValidator.findSelfOverlaps(b), isEmpty);
      }

      for (final o in const [
        Tsuma2dOrientation.south,
        Tsuma2dOrientation.north,
        Tsuma2dOrientation.east,
        Tsuma2dOrientation.west,
      ]) {
        final uShape = _sample(
          id: 'u_$o',
          shape: Tsuma2dBuildingShape.uShape,
          orientation: o,
          u: 0.5,
          v: 0.5,
        );
        expect(TsumaLayoutValidator.decomposeBuilding(uShape).length, 3);
        expect(TsumaLayoutValidator.findSelfOverlaps(uShape), isEmpty);

        final tShape = _sample(
          id: 't_$o',
          shape: Tsuma2dBuildingShape.tShape,
          orientation: o,
          u: 0.5,
          v: 0.5,
        );
        expect(TsumaLayoutValidator.decomposeBuilding(tShape).length, 2);
        expect(TsumaLayoutValidator.findSelfOverlaps(tShape), isEmpty);
      }

      final courtClosed = _sample(
        id: 'court_closed',
        shape: Tsuma2dBuildingShape.courtyard,
        u: 0.5,
        v: 0.5,
      );
      expect(TsumaLayoutValidator.decomposeBuilding(courtClosed).length, 4);
      expect(TsumaLayoutValidator.findSelfOverlaps(courtClosed), isEmpty);

      final courtGated = _sample(
        id: 'court_gated',
        shape: Tsuma2dBuildingShape.courtyard,
        u: 0.5,
        v: 0.5,
        gateSide: Tsuma2dOrientation.south,
        gateGap: 6,
      );
      expect(TsumaLayoutValidator.decomposeBuilding(courtGated).length, 5);
      expect(TsumaLayoutValidator.findSelfOverlaps(courtGated), isEmpty);
    });

    test(
      'detects overlapping buildings but allows interior courtyard halls',
      () {
        final compound = _sample(
          id: 'compound',
          shape: Tsuma2dBuildingShape.courtyard,
          u: 0.5,
          v: 0.5,
          w: 44,
          d: 36,
          tA: 6,
          tB: 6,
        );
        final innerHall = _sample(
          id: 'inner_hall',
          shape: Tsuma2dBuildingShape.rect,
          u: 0.5,
          v: 0.5,
          w: 14,
          d: 10,
        );
        expect(
          TsumaLayoutValidator.findOverlaps([compound, innerHall]),
          isEmpty,
        );

        final collidingShed = _sample(
          id: 'colliding_shed',
          shape: Tsuma2dBuildingShape.rect,
          u: 0.5,
          v: 0.5,
          w: 22,
          d: 32,
        );
        expect(
          TsumaLayoutValidator.findOverlaps([compound, collidingShed]),
          isNotEmpty,
        );
      },
    );

    test('verified quadrants have zero building overlaps', () {
      if (TsumaMapData.verifiedQuadrants.isEmpty) return;
      final overlaps = TsumaLayoutValidator.findOverlaps(
        TsumaMapData.buildings,
        onlyQuadrants: TsumaMapData.verifiedQuadrants,
      );
      expect(
        overlaps,
        isEmpty,
        reason: 'Overlaps in verified quadrants: $overlaps',
      );
    });

    test('verified quadrants have zero water encroachments', () {
      if (TsumaMapData.verifiedQuadrants.isEmpty) return;
      final waterIssues = TsumaLayoutValidator.findWaterEncroachments(
        TsumaMapData.buildings,
        onlyQuadrants: TsumaMapData.verifiedQuadrants,
      );
      expect(
        waterIssues,
        isEmpty,
        reason: 'Water encroachments in verified quadrants: $waterIssues',
      );
    });

    test('compound walls stay out of water', () {
      final wallIssues = TsumaLayoutValidator.findWallWaterEncroachments(
        TsumaMapData.walls,
      );
      expect(
        wallIssues,
        isEmpty,
        reason: 'Wall water encroachments: $wallIssues',
      );
    });

    test('trees stay clear of building footprints and water', () {
      final buildingObbs = <Tsuma2dObb>[
        for (final b in TsumaMapData.buildings)
          if (b.kind != Tsuma2dBuildingKind.pond &&
              b.kind != Tsuma2dBuildingKind.skybridge)
            ...TsumaLayoutValidator.decomposeBuilding(b),
      ];
      for (final f in TsumaLandscapeRenderer.flora) {
        final wf = TsumaMapData.sampleWaterField(f.x, f.z);
        if (f.kind == Tsuma2dFloraKind.crag) {
          expect(
            wf.signedDist,
            greaterThanOrEqualTo(0),
            reason: '${f.id} crag center is inside water: ${wf.signedDist}',
          );
          continue;
        }
        expect(
          wf.signedDist,
          greaterThan(1.8),
          reason: '${f.id} is too close to water: ${wf.signedDist}',
        );
        for (final obb in buildingObbs) {
          final dx = f.x - obb.cx;
          final dz = f.z - obb.cz;
          final c = math.cos(obb.yaw);
          final s = math.sin(obb.yaw);
          final lx = (dx * c - dz * s).abs();
          final lz = (dx * s + dz * c).abs();
          expect(
            lx <= obb.hw && lz <= obb.hd,
            isFalse,
            reason: '${f.id} falls inside building ${obb.buildingId}',
          );
        }
      }
    });

    test('mountain base vertices stay clear of rivers and harbor', () {
      final baseVerts = TsumaLandscapeRenderer.mountainBaseVertices.toList();
      expect(baseVerts, isNotEmpty);
      for (final v in baseVerts) {
        final wf = TsumaMapData.sampleWaterField(v.x, v.z);
        expect(
          wf.signedDist,
          greaterThanOrEqualTo(3),
          reason:
              'Mountain (${v.x}, ${v.z}) too close to water: ${wf.signedDist}',
        );
      }
    });
  });
}
