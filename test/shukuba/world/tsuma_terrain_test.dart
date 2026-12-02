import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kage_no_machi/shukuba/model/shukuba_types.dart';
import 'package:kage_no_machi/shukuba/view/tactical_camera_rig.dart';
import 'package:kage_no_machi/shukuba/world/tsuma_city_plan.dart';
import 'package:kage_no_machi/shukuba/world/tsuma_scale_greybox.dart';
import 'package:kage_no_machi/shukuba/world/tsuma_terrain.dart';

void main() {
  group('TsumaTerrain micro-slice boat/human calibrated geography', () {
    const terrain = TsumaTerrain();

    double measureOpenWaterMeters(
      double u0,
      double v0,
      double u1,
      double v1, {
      int samples = 100,
    }) {
      var wet = 0;
      for (var i = 0; i <= samples; i++) {
        final t = i / samples;
        final x = TsumaTerrain.mapUToX(u0 + (u1 - u0) * t);
        final z = TsumaTerrain.mapVToZ(v0 + (v1 - v0) * t);
        if (TsumaTerrain.sampleWaterField(x, z).signedDist < 0) {
          wet++;
        }
      }
      final dx = (u1 - u0) * TsumaTerrain.mapSpanX;
      final dz = (v1 - v0) * TsumaTerrain.mapSpanZ;
      return (wet / samples) * (dx.abs() + dz.abs());
    }

    test('carves all three rivers, Shrine moat, and harbor basin below 0', () {
      // West River at Gate of Tsuma bridge (u=0.138, v=0.570)
      final gateOfTsumaY = terrain.sampleRawTerrain(
        TsumaTerrain.mapUToX(0.138),
        TsumaTerrain.mapVToZ(0.570),
      );
      expect(gateOfTsumaY, lessThan(-1.5));

      // Shrine to the Fortunes horseshoe moat south rim (u=0.576, v=0.492)
      final shrineMoatY = terrain.sampleRawTerrain(
        TsumaTerrain.mapUToX(0.576),
        TsumaTerrain.mapVToZ(0.492),
      );
      expect(shrineMoatY, lessThan(-1.5));

      // Central Stream south of Laughing Carp (u=0.410, v=0.642)
      final centralStreamY = terrain.sampleRawTerrain(
        TsumaTerrain.mapUToX(0.410),
        TsumaTerrain.mapVToZ(0.642),
      );
      expect(centralStreamY, lessThan(-1.5));

      // East Gorge River at Gate of Duels (u=0.674, v=0.578)
      final eastGorgeY = terrain.sampleRawTerrain(
        TsumaTerrain.mapUToX(0.674),
        TsumaTerrain.mapVToZ(0.578),
      );
      expect(eastGorgeY, lessThan(-1.5));

      // Broad Central Harbor Basin south of Merchant House (u=0.395, v=0.855)
      final centralHarborY = terrain.sampleRawTerrain(
        TsumaTerrain.mapUToX(0.395),
        TsumaTerrain.mapVToZ(0.855),
      );
      expect(centralHarborY, lessThan(-2.5));
    });

    test('keeps Pagoda Peninsula north channel open and unpinched', () {
      // West River at Jason's 8 m reference skiff (u=0.275): ~15-17 m wide
      final westRiverWidth = measureOpenWaterMeters(0.275, 0.784, 0.275, 0.812);
      expect(westRiverWidth, greaterThanOrEqualTo(13.5));

      // Channel north of Pagoda Peninsula (must NEVER pinch like v2!)
      final northChannelWest = measureOpenWaterMeters(
        0.305,
        0.770,
        0.305,
        0.822,
      );
      final northChannelMid = measureOpenWaterMeters(
        0.330,
        0.790,
        0.330,
        0.826,
      );
      final northChannelEast = measureOpenWaterMeters(
        0.355,
        0.800,
        0.355,
        0.828,
      );
      expect(northChannelWest, greaterThanOrEqualTo(24.0));
      expect(northChannelMid, greaterThanOrEqualTo(16.0));
      expect(northChannelEast, greaterThanOrEqualTo(13.0));

      // Broad Central Harbor Basin (u=0.390): ~44-50 m wide
      final harborWidth = measureOpenWaterMeters(0.390, 0.815, 0.390, 0.900);
      expect(harborWidth, greaterThanOrEqualTo(42.0));
    });

    test('preserves Pagoda Peninsula, South Dockland, plateaus & spires', () {
      final pagodaPeninsulaY = terrain.sampleRawTerrain(
        TsumaTerrain.mapUToX(0.296),
        TsumaTerrain.mapVToZ(0.838),
      );
      expect(pagodaPeninsulaY, greaterThan(0.8));

      final southDocklandY = terrain.sampleRawTerrain(
        TsumaTerrain.mapUToX(0.420),
        TsumaTerrain.mapVToZ(0.915),
      );
      expect(southDocklandY, greaterThan(0.8));

      final academyY = terrain.sampleRawTerrain(
        TsumaTerrain.mapUToX(0.812),
        TsumaTerrain.mapVToZ(0.625),
      );
      expect(academyY, greaterThan(3.0));

      final templeY = terrain.sampleRawTerrain(
        TsumaTerrain.mapUToX(0.392),
        TsumaTerrain.mapVToZ(0.382),
      );
      expect(templeY, greaterThan(12.0));

      final northSpireY = terrain.sampleRawTerrain(
        TsumaTerrain.mapUToX(0.418),
        TsumaTerrain.mapVToZ(0.145),
      );
      expect(northSpireY, greaterThan(110.0));
    });

    test('every greybox building & human fits on dry land and every boat in '
        'open water', () {
      for (final b in TsumaScaleGreybox.buildings) {
        final d = TsumaTerrain.sampleWaterField(
          TsumaTerrain.mapUToX(b.u),
          TsumaTerrain.mapVToZ(b.v),
        ).signedDist;
        expect(
          d,
          greaterThan(0.5),
          reason: 'Building ${b.id} at (${b.u}, ${b.v}) landed in water ($d m)',
        );
      }

      for (final boat in TsumaScaleGreybox.boats) {
        final d = TsumaTerrain.sampleWaterField(
          TsumaTerrain.mapUToX(boat.u),
          TsumaTerrain.mapVToZ(boat.v),
        ).signedDist;
        expect(
          d,
          lessThan(-1.5),
          reason: 'Boat ${boat.id} at (${boat.u}, ${boat.v}) not in water ($d)',
        );
      }

      for (final h in TsumaScaleGreybox.humanSpotsUV) {
        final d = TsumaTerrain.sampleWaterField(
          TsumaTerrain.mapUToX(h.$1),
          TsumaTerrain.mapVToZ(h.$2),
        ).signedDist;
        expect(
          d,
          greaterThan(0.4),
          reason: 'Human at (${h.$1}, ${h.$2}) landed in water ($d m)',
        );
      }

      for (final hero in TsumaScaleGreybox.heroCharacterSpotsUV) {
        final d = TsumaTerrain.sampleWaterField(
          TsumaTerrain.mapUToX(hero.$1),
          TsumaTerrain.mapVToZ(hero.$2),
        ).signedDist;
        expect(
          d,
          greaterThan(1.5),
          reason:
              'Hero Akodo Masako at (${hero.$1}, ${hero.$2}) landed near '
              'water ($d m)',
        );
      }
    });

    test('bare-land graph has zero buildings and natural Tripo placements', () {
      final graph = TsumaTerrain.buildBareLandGraph();
      expect(graph.structures, isEmpty);
      expect(graph.roads, isEmpty);

      final placements = TsumaTerrain.buildBareLandNaturalPlacements(
        terrain.sampleRawTerrain,
      );
      expect(placements.length, greaterThan(40));
      final paths = placements.map((p) => p.assetPath).toSet();
      expect(
        paths,
        containsAll([
          'assets/models/tsuma_granite_crag.glb',
          'assets/models/tsuma_crag_pine.glb',
          'assets/models/tsuma_blossom_tree.glb',
          'assets/models/tsuma_river_willow.glb',
        ]),
      );
    });

    test('TsumaCityPlan validates every foundation, gate, bridge, road, and '
        'flora clearance across all districts', () {
      expect(TsumaCityPlan.foundations.length, greaterThanOrEqualTo(75));
      expect(TsumaCityPlan.spans.length, greaterThanOrEqualTo(18));
      expect(TsumaCityPlan.gates.length, greaterThanOrEqualTo(14));
      expect(TsumaCityPlan.walls.length, greaterThanOrEqualTo(10));
      expect(TsumaCityPlan.roads.length, greaterThanOrEqualTo(20));

      final wetFoundations = <String>[];
      for (final f in TsumaCityPlan.foundations) {
        final d = TsumaTerrain.sampleWaterField(
          TsumaTerrain.mapUToX(f.u),
          TsumaTerrain.mapVToZ(f.v),
        ).signedDist;
        if (d <= 0.35) {
          final dist = d.toStringAsFixed(2);
          wetFoundations.add(
            '${f.id} (${f.district}) at (${f.u}, ${f.v}) d=${dist}m',
          );
        }
      }
      expect(
        wetFoundations,
        isEmpty,
        reason: 'Foundations in water:\n${wetFoundations.join('\n')}',
      );

      for (final g in TsumaCityPlan.gates) {
        final d = TsumaTerrain.sampleWaterField(
          TsumaTerrain.mapUToX(g.u),
          TsumaTerrain.mapVToZ(g.v),
        ).signedDist;
        expect(
          d,
          greaterThan(0.25),
          reason: 'Gate ${g.id} at (${g.u}, ${g.v}) landed in water ($d m)',
        );
      }

      for (final s in TsumaCityPlan.spans.where((s) => s.isBridge)) {
        var crossesWater = false;
        for (var i = 1; i < 10; i++) {
          final t = i / 10;
          final u = s.u0 + (s.u1 - s.u0) * t;
          final v = s.v0 + (s.v1 - s.v0) * t;
          final d = TsumaTerrain.sampleWaterField(
            TsumaTerrain.mapUToX(u),
            TsumaTerrain.mapVToZ(v),
          ).signedDist;
          if (d < 0) {
            crossesWater = true;
            break;
          }
        }
        expect(
          crossesWater,
          isTrue,
          reason: 'Bridge ${s.id} does not cross water',
        );
      }

      for (final boat in TsumaCityPlan.boats) {
        final d = TsumaTerrain.sampleWaterField(
          TsumaTerrain.mapUToX(boat.u),
          TsumaTerrain.mapVToZ(boat.v),
        ).signedDist;
        expect(
          d,
          lessThan(-1.5),
          reason: 'Boat ${boat.id} not in open water ($d m)',
        );
      }

      // Main roads & plazas paint strongly on terrain
      final gateRoad = TsumaCityPlan.sampleRoadAndPlazaMask(
        TsumaTerrain.mapUToX(0.186),
        TsumaTerrain.mapVToZ(0.566),
      );
      expect(gateRoad.roadFactor, greaterThan(0.8));

      final amaterasuPlaza = TsumaCityPlan.sampleRoadAndPlazaMask(
        TsumaTerrain.mapUToX(0.392),
        TsumaTerrain.mapVToZ(0.415),
      );
      expect(amaterasuPlaza.stoneFactor, greaterThan(0.8));

      // Natural trees respect foundations and roads
      final placements = TsumaTerrain.buildBareLandNaturalPlacements(
        terrain.sampleRawTerrain,
      );
      for (final p in placements) {
        if (p.assetPath.contains('granite_crag')) continue;
        expect(
          TsumaCityPlan.isBlockedForFlora(p.x, p.z),
          isFalse,
          reason: 'Tree ${p.name} clipped a foundation or road',
        );
      }
    });

    test('TacticalCameraRig expands limits cleanly for Tsuma overview', () {
      final rig =
          TacticalCameraRig(initialPreset: CameraPreset.tsumaMapOverview)
            ..configureForRealm(ShowcaseRealm.tsuma)
            ..applyPreset(CameraPreset.tsumaMapOverview);
      expect(rig.distanceMeters, greaterThan(550));
      expect(rig.activeMaxDistanceMeters, greaterThanOrEqualTo(900));
      expect(rig.activePanBoundsMeters, greaterThanOrEqualTo(400));
    });

    test('Amaterasu two-level hill layout preserves all 3 Torii variants, '
        '7 tightly spaced gates (1 front + 6 stair), 34.0m stair run, 18.31m '
        'NW court, 4.91m L1/L2 gap, and monotonic staircase', () {
      expect(TsumaToriiScaleVariant.values, hasLength(3));
      expect(
        TsumaAmaterasuLayout.activeToriiVariant,
        TsumaToriiScaleVariant.colossalOtorii,
      );
      expect(TsumaAmaterasuLayout.activeToriiVariant.widthMeters, 14.4);
      expect(
        TsumaAmaterasuLayout.giantStairEndF -
            TsumaAmaterasuLayout.giantStairStartF,
        closeTo(34.0, 1e-6),
      );
      expect(TsumaAmaterasuLayout.toriiGateF, hasLength(7));
      expect(
        TsumaAmaterasuLayout.toriiGateF.first,
        lessThan(TsumaAmaterasuLayout.giantStairStartF),
      );
      for (var i = 1; i < TsumaAmaterasuLayout.toriiGateF.length; i++) {
        expect(
          TsumaAmaterasuLayout.toriiGateF[i],
          inInclusiveRange(
            TsumaAmaterasuLayout.giantStairStartF,
            TsumaAmaterasuLayout.giantStairEndF,
          ),
        );
      }
      for (var i = 0; i < TsumaAmaterasuLayout.toriiGateF.length - 1; i++) {
        expect(
          TsumaAmaterasuLayout.toriiGateF[i + 1] -
              TsumaAmaterasuLayout.toriiGateF[i],
          closeTo(5.5, 1e-6),
        );
      }

      const expectedGap =
          (TsumaAmaterasuLayout.l2FMin - TsumaAmaterasuLayout.l2Batter) -
          (TsumaAmaterasuLayout.l1FMin +
              TsumaAmaterasuLayout.outerWallDepthMeters);
      expect(expectedGap, closeTo(4.91, 1e-6));
      expect(TsumaAmaterasuLayout.smallGapMeters, closeTo(4.91, 1e-6));

      const expectedNwCourtWidth =
          (TsumaAmaterasuLayout.l2RMin - TsumaAmaterasuLayout.l2Batter) -
          (TsumaAmaterasuLayout.l1NwRMin +
              TsumaAmaterasuLayout.outerWallDepthMeters);
      expect(expectedNwCourtWidth, closeTo(18.31, 1e-6));
      expect(TsumaAmaterasuLayout.nwCourtWidthMeters, closeTo(18.31, 1e-6));

      final l0 = TsumaAmaterasuLayout.frToXZ(-62, 0);
      final underStair = TsumaAmaterasuLayout.frToXZ(-46, 0);
      final besideStair = TsumaAmaterasuLayout.frToXZ(-46, 6.2);
      final gap = TsumaAmaterasuLayout.frToXZ(-30.2, 15);
      final nwOuterApron = TsumaAmaterasuLayout.frToXZ(-10, -47);
      final nwCourt = TsumaAmaterasuLayout.frToXZ(-16, -32);
      final court = TsumaAmaterasuLayout.frToXZ(2, 37.5);
      final l2 = TsumaAmaterasuLayout.frToXZ(0, 0);
      final eastGateExit = TsumaAmaterasuLayout.frToXZ(40, 14);
      final northAnnex1 = TsumaAmaterasuLayout.frToXZ(47, -10);
      final behindNwGate = TsumaAmaterasuLayout.frToXZ(36, -36);

      final y0 = terrain.sampleRawTerrain(l0.x, l0.z);
      final yUnderStair = terrain.sampleRawTerrain(underStair.x, underStair.z);
      final yBesideStair = terrain.sampleRawTerrain(
        besideStair.x,
        besideStair.z,
      );
      final yGap = terrain.sampleRawTerrain(gap.x, gap.z);
      final yNwOuter = terrain.sampleRawTerrain(nwOuterApron.x, nwOuterApron.z);
      final yNwCourt = terrain.sampleRawTerrain(nwCourt.x, nwCourt.z);
      final yCourt = terrain.sampleRawTerrain(court.x, court.z);
      final y2 = terrain.sampleRawTerrain(l2.x, l2.z);
      final yEastGateExit = terrain.sampleRawTerrain(
        eastGateExit.x,
        eastGateExit.z,
      );
      final yNorthAnnex1 = terrain.sampleRawTerrain(
        northAnnex1.x,
        northAnnex1.z,
      );
      final yBehindNwGate = terrain.sampleRawTerrain(
        behindNwGate.x,
        behindNwGate.z,
      );

      expect(y0, lessThan(4.5));
      expect(yUnderStair, closeTo(3.8, 0.5));
      expect(yBesideStair, closeTo(3.8, 0.5));
      expect(yGap, closeTo(8.4, 0.6));
      expect(yNwOuter, lessThan(7.9));
      expect(yNwCourt, closeTo(8.4, 0.6));
      expect(yCourt, closeTo(8.4, 0.6));
      expect(y2, closeTo(14.0, 0.6));
      expect(yEastGateExit, greaterThanOrEqualTo(8.2));
      expect(yNorthAnnex1, greaterThan(10.0));
      expect(yBehindNwGate, greaterThan(10.0));

      var prevY = -1.0;
      for (
        var f = TsumaAmaterasuLayout.giantStairStartF;
        f <= TsumaAmaterasuLayout.giantStairEndF + 1e-6;
        f += 2.0
      ) {
        final sy = TsumaAmaterasuLayout.giantStairSurfaceY(f);
        expect(sy, greaterThan(prevY));
        prevY = sy;
      }
      expect(
        TsumaAmaterasuLayout.giantStairSurfaceY(
          TsumaAmaterasuLayout.giantStairStartF,
        ),
        closeTo(3.8, 1e-6),
      );
      expect(
        TsumaAmaterasuLayout.giantStairSurfaceY(
          TsumaAmaterasuLayout.giantStairEndF,
        ),
        closeTo(14.0, 1e-6),
      );
    });

    test(
      'mounts 2K shikkui retaining walls on Amaterasu L1 & L2 while preserving '
      'both dressed-stone and plaster kits',
      () {
        for (final asset in const [
          TsumaCityPlan.ishigakiStraightAAssetPath,
          TsumaCityPlan.ishigakiStraightBAssetPath,
          TsumaCityPlan.ishigakiCornerOuterAssetPath,
          TsumaCityPlan.shikkuiStraightAAssetPath,
          TsumaCityPlan.shikkuiStraightBAssetPath,
          TsumaCityPlan.shikkuiCornerOuterAssetPath,
        ]) {
          expect(File(asset).existsSync(), isTrue, reason: 'Missing $asset');
        }

        final placements = TsumaCityPlan.buildCustomModelPlacements(
          terrain.sampleRawTerrain,
        );
        final ishigaki = placements
            .where((p) => p.name.startsWith('tsuma_amaterasu_l'))
            .toList();

        final assets = ishigaki.map((p) => p.assetPath).toSet();
        expect(assets, contains(TsumaCityPlan.shikkuiStraightAAssetPath));
        expect(assets, contains(TsumaCityPlan.shikkuiStraightBAssetPath));
        expect(assets, contains(TsumaCityPlan.shikkuiCornerOuterAssetPath));

        final corners = ishigaki
            .where(
              (p) =>
                  p.assetPath == TsumaCityPlan.shikkuiCornerOuterAssetPath,
            )
            .toList();
        final l1Corners = corners.where((p) => p.scaleY == 1.0).toList();
        final l2Corners = corners
            .where((p) => (p.scaleY - 5.60 / 4.60).abs() < 1e-6)
            .toList();
        expect(l1Corners, hasLength(4));
        expect(l2Corners, hasLength(4));
        for (final c in l1Corners) {
          expect(c.y, closeTo(3.93, 1e-6));
          expect(c.scaleX, closeTo(1.0, 1e-6));
          expect(c.scaleZ, closeTo(1.0, 1e-6));
        }
        for (final c in l2Corners) {
          expect(c.y, closeTo(8.63, 1e-6));
          expect(c.scaleX, closeTo(0.50, 1e-6));
          expect(c.scaleZ, closeTo(0.50, 1e-6));
        }

        final straights = ishigaki
            .where(
              (p) =>
                  p.assetPath == TsumaCityPlan.shikkuiStraightAAssetPath ||
                  p.assetPath == TsumaCityPlan.shikkuiStraightBAssetPath,
            )
            .toList();
        final l1Straights = straights.where((p) => p.y < 5.0).toList();
        final l2Straights = straights.where((p) => p.y > 7.0).toList();
        expect(l1Straights, isNotEmpty);
        expect(l2Straights, isNotEmpty);
        for (final s in l1Straights) {
          expect(s.y, closeTo(3.92, 1e-6));
          expect(s.scaleZ, closeTo(1.0, 1e-6));
        }
        for (final s in l2Straights) {
          expect(s.y, closeTo(8.62, 1e-6));
          expect(s.scaleY, closeTo(5.60 / 4.60, 1e-6));
          expect(s.scaleZ, closeTo(0.50, 1e-6));
        }

        // Verify no SW wall bay or corner encroaches on the Giant Staircase
        // (R in [-5.85, +5.85]), and no Level 2 SE wall encroaches on either
        // Twin Upper Staircase opening
        // (F in [-8.55, -3.45] or [+10.38, +17.62]).
        for (final p in ishigaki) {
          final fr = TsumaAmaterasuLayout.xzToFR(p.x, p.z);
          final isCorner =
              p.assetPath == TsumaCityPlan.shikkuiCornerOuterAssetPath;
          final halfX = isCorner ? 3.29 * p.scaleX : 4.00 * p.scaleX;
          if (p.name.contains('_sw_') || p.name.contains('_corner_sw_')) {
            final rDistFromStair = fr.r >= 0
                ? fr.r - halfX - 5.85
                : -5.85 - (fr.r + halfX);
            expect(rDistFromStair, greaterThanOrEqualTo(0.0));
          }
          if (p.name.contains('l2_se_')) {
            final minF = fr.f - halfX;
            final maxF = fr.f + halfX;
            expect(
              maxF <= -8.55 || minF >= -3.45,
              isTrue,
              reason: '${p.name} overlaps SE stair 1 F=[-8.55, -3.45]',
            );
            expect(
              maxF <= 10.38 || minF >= 17.62,
              isTrue,
              reason: '${p.name} overlaps SE stair 2 F=[10.38, 17.62]',
            );
          }
        }
      },
    );
  });
}
