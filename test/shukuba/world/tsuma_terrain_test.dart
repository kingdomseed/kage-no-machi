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
  });
}
