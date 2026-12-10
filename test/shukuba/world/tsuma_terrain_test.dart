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
      const s = TsumaTerrain.worldScale;
      // West River at Jason's 8 m reference skiff (u=0.275): ~15-17 m * 1.35
      final westRiverWidth = measureOpenWaterMeters(0.275, 0.784, 0.275, 0.812);
      expect(westRiverWidth, greaterThanOrEqualTo(13.5 * s));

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
      expect(northChannelWest, greaterThanOrEqualTo(24.0 * s));
      expect(northChannelMid, greaterThanOrEqualTo(16.0 * s));
      expect(northChannelEast, greaterThanOrEqualTo(13.0 * s));

      // Broad Central Harbor Basin (u=0.390): ~44-50 m * 1.35 wide
      final harborWidth = measureOpenWaterMeters(0.390, 0.815, 0.390, 0.900);
      expect(harborWidth, greaterThanOrEqualTo(42.0 * s));
    });

    test('preserves Pagoda Peninsula, South Dockland, plateaus & spires', () {
      expect(TsumaTerrain.worldScale, 1.35);
      expect(TsumaTerrain.mapSpanX, closeTo(1026.0, 1e-6));
      expect(TsumaTerrain.mapSpanZ, closeTo(891.0, 1e-6));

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
      expect(templeY, greaterThan(11.5));

      final northSpireY = terrain.sampleRawTerrain(
        TsumaTerrain.mapUToX(0.418),
        TsumaTerrain.mapVToZ(0.145),
      );
      expect(northSpireY, greaterThan(140.0));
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
      expect(TsumaCityPlan.roads, isEmpty);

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
      expect(rig.distanceMeters, greaterThan(740));
      expect(rig.activeMaxDistanceMeters, greaterThanOrEqualTo(1200));
      expect(rig.activePanBoundsMeters, greaterThanOrEqualTo(540));
    });

    test(
      'Amaterasu 1.35x layout keeps flat L0 courtyards, elevated P1, '
      'S1 starting inside W2 behind T4, and Option A wide Torii T1-T7',
      () {
        expect(TsumaAmaterasuLayout.scale, 1.35);
        expect(TsumaAmaterasuLayout.level0Y, 3.80);
        expect(TsumaAmaterasuLayout.level2Y, 13.00);
        expect(TsumaAmaterasuLayout.outerBaseTopY, closeTo(10.01, 1e-4));
        expect(TsumaAmaterasuLayout.outerGalleryTopY, closeTo(15.95, 1e-4));
        expect(
          TsumaAmaterasuLayout.toriiWideInnerHalfSpanMeters,
          greaterThan(TsumaAmaterasuLayout.giantStairOuterHalfR),
        );

        expect(TsumaAmaterasuLayout.toriiGateF, hasLength(7));
        for (var i = 0; i < 4; i++) {
          expect(
            TsumaAmaterasuLayout.toriiGateF[i],
            lessThan(TsumaAmaterasuLayout.giantStairStartF),
            reason: 'T${i + 1} must stand on flat ground L0 ahead of S1',
          );
        }
        for (var i = 4; i < 7; i++) {
          expect(
            TsumaAmaterasuLayout.toriiGateF[i],
            inInclusiveRange(
              TsumaAmaterasuLayout.giantStairStartF,
              TsumaAmaterasuLayout.giantStairEndF,
            ),
            reason: 'T${i + 1} must ascend staircase S1',
          );
        }

        // Verify flat L0 terrain across interior courtyards C1, C2, C3, C4, CL1
        // and P1 elevated plateau.
        for (final c in const [
          (name: 'C1', f: -5.0, r: -35.5),
          (name: 'C2', f: -5.0, r: 42.0),
          (name: 'C3', f: -32.0, r: 12.0),
          (name: 'C4', f: 28.0, r: 0.0),
          (name: 'CL1', f: 14.0, r: 31.0),
        ]) {
          final xz = TsumaAmaterasuLayout.baseFRToXZ(c.f, c.r);
          expect(
            terrain.sampleRawTerrain(xz.x, xz.z),
            closeTo(TsumaAmaterasuLayout.level0Y, 0.35),
            reason: '${c.name} should be flat at L0',
          );
        }

        final p1Center = TsumaAmaterasuLayout.baseFRToXZ(0, 0);
        expect(
          terrain.sampleRawTerrain(p1Center.x, p1Center.z),
          closeTo(TsumaAmaterasuLayout.level2Y - 0.80, 0.35),
        );

        for (final yard in const [
          (name: 'C1', f: -5.0, r: -35.5),
          (name: 'C2', f: -5.0, r: 42.0),
        ]) {
          final xz = TsumaAmaterasuLayout.baseFRToXZ(yard.f, yard.r);
          expect(
            TsumaCityPlan.sampleRoadAndPlazaMask(xz.x, xz.z).stoneFactor,
            greaterThan(0.8),
            reason: '${yard.name} should use sandstone courtyard shading',
          );
        }

        final p1Walk = TsumaAmaterasuLayout.baseFRToXZ(0, 0);
        expect(
          TsumaAmaterasuLayout.sampleWalkableSurfaceY(
            p1Walk.x,
            p1Walk.z,
            TsumaAmaterasuLayout.level2Y,
          ),
          closeTo(TsumaAmaterasuLayout.level2Y, 1e-6),
        );
        final s1Mid = TsumaAmaterasuLayout.baseFRToXZ(-31.5, 0);
        expect(
          TsumaAmaterasuLayout.sampleWalkableSurfaceY(
            s1Mid.x,
            s1Mid.z,
            TsumaAmaterasuLayout.level0Y,
          ),
          greaterThan(TsumaAmaterasuLayout.level0Y + 1.0),
        );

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
          closeTo(TsumaAmaterasuLayout.level0Y, 1e-6),
        );
        expect(
          TsumaAmaterasuLayout.giantStairSurfaceY(
            TsumaAmaterasuLayout.giantStairEndF,
          ),
          closeTo(TsumaAmaterasuLayout.level2Y, 1e-6),
        );
      },
    );

    test(
      'mounts 4-sided freestanding outer shikkui walls, P1 retaining walls, '
      'and Option A wide Torii assets cleanly without encroachments',
      () {
        for (final asset in const [
          TsumaCityPlan.shikkuiFreestandingAAssetPath,
          TsumaCityPlan.shikkuiFreestandingBAssetPath,
          TsumaCityPlan.shikkuiFreestandingCornerAssetPath,
          TsumaCityPlan.amaterasuW107NwBelfry3PieceAssetPath,
          TsumaCityPlan.toriiAmaterasuWideAssetPath,
          TsumaCityPlan.shikkuiStraightAAssetPath,
          TsumaCityPlan.shikkuiStraightBAssetPath,
          TsumaCityPlan.shikkuiCornerOuterAssetPath,
        ]) {
          final f = File(asset);
          expect(f.existsSync(), isTrue, reason: 'Missing $asset');
          expect(f.lengthSync(), lessThan(15 * 1024 * 1024));
        }

        final placements = TsumaCityPlan.buildCustomModelPlacements(
          terrain.sampleRawTerrain,
        );

        final outerCorners = placements
            .where((p) => p.name.startsWith('tsuma_amaterasu_outer_corner_'))
            .toList();
        expect(outerCorners, hasLength(4));
        for (final c in outerCorners) {
          expect(
            c.assetPath,
            TsumaCityPlan.shikkuiFreestandingCornerAssetPath,
          );
          expect(c.y, closeTo(TsumaAmaterasuLayout.level0Y, 1e-6));
        }

        final p1Walls = placements
            .where((p) => p.name.startsWith('tsuma_amaterasu_p1_'))
            .toList();
        final p1Corners = p1Walls
            .where(
              (p) =>
                  p.assetPath == TsumaCityPlan.shikkuiCornerOuterAssetPath,
            )
            .toList();
        expect(p1Corners, hasLength(4));
        for (final p in p1Walls) {
          expect(p.y, closeTo(TsumaAmaterasuLayout.level0Y, 1e-6));
          final fr = TsumaAmaterasuLayout.xzToFR(p.x, p.z);
          final isCorner =
              p.assetPath == TsumaCityPlan.shikkuiCornerOuterAssetPath;
          final halfX = isCorner ? 3.29 * p.scaleX : 4.00 * p.scaleX;
          if (p.name.contains('_p1_sw_') && !isCorner) {
            final rDistFromStair = fr.r >= 0
                ? fr.r - halfX - TsumaAmaterasuLayout.giantStairOuterHalfR
                : -TsumaAmaterasuLayout.giantStairOuterHalfR - (fr.r + halfX);
            expect(rDistFromStair, greaterThanOrEqualTo(0.0));
          }
        }
      },
    );

    test(
      'mounts 66-piece Amaterasu complex (G1 3-piece belfry, K1 before East '
      'Corner, centered G4, CL1 cloister, T10/T11 portals, 1.35x R1, zero T9)',
      () {
        const expectedAssets = <String>[
          TsumaCityPlan.amaterasuW101GalleryStraightAssetPath,
          TsumaCityPlan.amaterasuW102GalleryDoorwayAssetPath,
          TsumaCityPlan.amaterasuW103GalleryCornerAssetPath,
          TsumaCityPlan.amaterasuW104GalleryEndcapAssetPath,
          TsumaCityPlan.amaterasuW105SwGatehouseAssetPath,
          TsumaCityPlan.amaterasuW106NwMidGateAssetPath,
          TsumaCityPlan.amaterasuW107NwBelfry3PieceAssetPath,
          TsumaCityPlan.amaterasuW108EastPortalGateAssetPath,
          TsumaCityPlan.amaterasuW109SeKeepAssetPath,
          TsumaCityPlan.amaterasuW110ForecourtWallAssetPath,
          TsumaCityPlan.amaterasuW110ForecourtCornerAssetPath,
          TsumaCityPlan.amaterasuW201ParapetStraightAssetPath,
          TsumaCityPlan.amaterasuW203ParapetEndpierAssetPath,
          TsumaCityPlan.amaterasuW204CornerTurretAssetPath,
          TsumaCityPlan.amaterasuW205StairPortalAssetPath,
          TsumaCityPlan.amaterasuW206RearCloisterAssetPath,
        ];

        for (final asset in expectedAssets) {
          final file = File(asset);
          expect(file.existsSync(), isTrue, reason: 'Missing $asset');
          expect(file.lengthSync(), lessThan(15 * 1024 * 1024));
        }

        final placements = TsumaCityPlan.buildCustomModelPlacements(
          terrain.sampleRawTerrain,
        );
        final wallTops = placements
            .where(
              (p) =>
                  p.name.startsWith('tsuma_amaterasu_w1_') ||
                  p.name.startsWith('tsuma_amaterasu_w2_'),
            )
            .toList();
        expect(wallTops.length, greaterThanOrEqualTo(50));

        final emittedAssets = wallTops.map((p) => p.assetPath).toSet();
        for (final asset in expectedAssets) {
          expect(emittedAssets, contains(asset), reason: 'Unused $asset');
        }

        // G1 3-piece NW corner belfry stands from L0 on W1.
        final g1 = placements.firstWhere(
          (p) => p.name == 'tsuma_amaterasu_w1_nw_belfry_gate',
        );
        expect(
          g1.assetPath,
          TsumaCityPlan.amaterasuW107NwBelfry3PieceAssetPath,
        );
        expect(g1.y, closeTo(TsumaAmaterasuLayout.level0Y, 1e-6));
        final g1BaseFR = TsumaAmaterasuLayout.xzToBaseFR(g1.x, g1.z);
        expect(g1BaseFR.f, closeTo(-20.0, 0.1));
        expect(g1BaseFR.r, closeTo(TsumaAmaterasuLayout.w1BaseR, 0.1));

        // K1 SE fortress keep sits before East Corner next to short wall.
        final k1 = placements.firstWhere(
          (p) => p.name == 'tsuma_amaterasu_w1_se_keep',
        );
        final k1BaseFR = TsumaAmaterasuLayout.xzToBaseFR(k1.x, k1.z);
        expect(k1BaseFR.r, closeTo(TsumaAmaterasuLayout.w3BaseR, 0.1));
        expect(k1BaseFR.f, lessThan(TsumaAmaterasuLayout.w4BaseF - 5.0));

        // Centered G4 with open L0 ground piers & portal out to T8.
        final g4 = placements.firstWhere(
          (p) => p.name == 'tsuma_amaterasu_w1_east_portal_gate',
        );
        final g4BaseFR = TsumaAmaterasuLayout.xzToBaseFR(g4.x, g4.z);
        expect(g4BaseFR.f, closeTo(TsumaAmaterasuLayout.w4BaseF, 0.1));
        expect(g4BaseFR.r, closeTo(9.0, 0.1));

        // Enclosed cloister garth CL1 & open C2 doorway.
        expect(
          placements.any(
            (p) => p.name == 'tsuma_amaterasu_w1_cloister_door_pier_w',
          ),
          isTrue,
        );
        expect(
          placements.any(
            (p) => p.name == 'tsuma_amaterasu_w1_cloister_door_pier_e',
          ),
          isTrue,
        );

        // T10 and T11 stair portals atop S2 & S3.
        final t10 = placements.firstWhere(
          (p) => p.name == 'tsuma_amaterasu_w2_stair_portal_s2',
        );
        final t11 = placements.firstWhere(
          (p) => p.name == 'tsuma_amaterasu_w2_stair_portal_s3',
        );
        expect(t10.assetPath, TsumaCityPlan.amaterasuW205StairPortalAssetPath);
        expect(t11.assetPath, TsumaCityPlan.amaterasuW205StairPortalAssetPath);
        expect(t10.y, closeTo(TsumaAmaterasuLayout.level2Y, 1e-6));
        expect(t11.y, closeTo(TsumaAmaterasuLayout.level2Y, 1e-6));

        // R1 Sun Rotunda scaled 1.35x atop P1, and zero T9.
        final rotunda = placements.firstWhere(
          (p) => p.name == 'tsuma_amaterasu_a16_sun_rotunda',
        );
        expect(rotunda.assetPath, TsumaCityPlan.amaterasuSunRotundaAssetPath);
        expect(rotunda.scaleX, closeTo(1.35, 1e-6));
        expect(rotunda.y, closeTo(TsumaAmaterasuLayout.level2Y, 0.01));
        expect(
          placements.where((p) => p.name.contains('t9')),
          isEmpty,
        );
      },
    );

    test(
      'mounts all 10 normalized Tripo Batch 1 building GLBs across 59 '
      'replaced town foundations cleanly',
      () {
        const expectedAssets = <String>[
          TsumaCityPlan.shrineFortunesSanctuaryAssetPath,
          TsumaCityPlan.shrineEastPriestHallAssetPath,
          TsumaCityPlan.magistrateWatchtowerAssetPath,
          TsumaCityPlan.redLotusGrandHallAssetPath,
          TsumaCityPlan.magistrateMainHallAssetPath,
          TsumaCityPlan.kakitaMainHallAssetPath,
          TsumaCityPlan.redLotusMidReturnAssetPath,
          TsumaCityPlan.gateOfDuelsCourtAssetPath,
          TsumaCityPlan.shrineQuarterHallAssetPath,
          TsumaCityPlan.centralMarketShopAssetPath,
        ];

        for (final asset in expectedAssets) {
          final file = File(asset);
          expect(file.existsSync(), isTrue, reason: 'Missing $asset');
          expect(file.lengthSync(), lessThan(15 * 1024 * 1024));
        }

        const expectedIds = TsumaCityPlan.batch1BuildingAssetByFoundationId;
        expect(expectedIds, hasLength(59));
        for (final id in expectedIds.keys) {
          expect(
            TsumaCityPlan.replacedFoundationIds,
            contains(id),
            reason: 'Missing $id in replacedFoundationIds',
          );
        }

        final placements = TsumaCityPlan.buildCustomModelPlacements(
          terrain.sampleRawTerrain,
        );
        final batch1 = placements
            .where((p) => p.name.startsWith('tsuma_bldg_'))
            .toList();
        expect(batch1, hasLength(59));

        final names = batch1.map((p) => p.name).toSet();
        expect(names, hasLength(59));

        final usedAssets = batch1.map((p) => p.assetPath).toSet();
        for (final asset in expectedAssets) {
          expect(usedAssets, contains(asset), reason: 'Unused $asset');
        }

        for (final p in batch1) {
          expect(p.y.isFinite, isTrue, reason: '${p.name} y is not finite');
          expect(p.scaleX, greaterThan(0));
          expect(p.scaleY, greaterThan(0));
          expect(p.scaleZ, greaterThan(0));
        }
      },
    );
  });
}
