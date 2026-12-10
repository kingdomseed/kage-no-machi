import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:kage_no_machi/tsuma_2d/data/tsuma_building_architecture.dart';
import 'package:kage_no_machi/tsuma_2d/data/tsuma_map_data.dart';
import 'package:kage_no_machi/tsuma_2d/render/cartographic_base_baker.dart';
import 'package:kage_no_machi/tsuma_2d/render/tsuma_2d_camera.dart';
import 'package:kage_no_machi/tsuma_2d/render/tsuma_2d_painter.dart';
import 'package:kage_no_machi/tsuma_2d/ships/boat_atlas_baker.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test(
    'all 26 Q1 buildings resolve typed architecture and non-empty interiors',
    () {
      final q1Buildings = TsumaMapData.buildings
          .where((b) => b.quadrant == 'q1')
          .toList();
      expect(q1Buildings.length, 26);

      for (final b in q1Buildings) {
        final arch = TsumaArchitectureRegistry.forBuilding(b);
        expect(arch, isNotNull, reason: 'Missing Q1 architecture for ${b.id}');
        expect(
          arch!.tiers,
          isNotEmpty,
          reason: 'Missing story tiers for ${b.id}',
        );

        final isGardenNonRoom =
            b.kind == Tsuma2dBuildingKind.pond ||
            b.id == 'magistrate_garden_well' ||
            b.id == 'magistrate_garden_fountain';
        if (!isGardenNonRoom) {
          final interior = arch.tiers.first.interior;
          expect(
            interior,
            isNotNull,
            reason: 'Expected tier-0 interior cutaway for ${b.id}',
          );
          expect(
            interior!.floorZones,
            isNotEmpty,
            reason: 'Expected floor zones (no blank interior) for ${b.id}',
          );
        }
      }
    },
  );

  test(
    'Q1 hero landmark specs match approved multi-agent debate invariants',
    () {
      TsumaBuildingArchitecture archFor(String id) {
        final b = TsumaMapData.buildings.firstWhere((e) => e.id == id);
        return TsumaArchitectureRegistry.forBuilding(b)!;
      }

      final magistrateHall = archFor('magistrate_main_hall');
      expect(magistrateHall.tiers.length, 2);
      expect(magistrateHall.tiers[0].widthMeters, closeTo(29.0, 0.01));
      expect(magistrateHall.tiers[0].depthMeters, closeTo(10.8, 0.01));
      expect(magistrateHall.tiers[1].widthMeters, lessThan(29.0));
      expect(magistrateHall.tiers[1].depthMeters, closeTo(10.8, 0.01));
      expect(magistrateHall.exteriorStairs.length, 2);
      expect(
        magistrateHall.exteriorStairs.any(
          (s) =>
              s.face == TsumaCardinalFace.southFront &&
              s.cheekStyle == TsumaStairCheekStyle.slopedStoneCheek,
        ),
        isTrue,
      );
      expect(
        magistrateHall.exteriorStairs.any(
          (s) =>
              s.face == TsumaCardinalFace.northRear &&
              s.cheekStyle == TsumaStairCheekStyle.steppedStoneCheek,
        ),
        isTrue,
      );
      expect(magistrateHall.tiers[0].interior?.floorZones, isNotEmpty);
      expect(magistrateHall.tiers[0].interior?.partitions, isNotEmpty);

      final watchtower = archFor('magistrate_watchtower');
      expect(watchtower.tiers.length, 2);
      expect(watchtower.tiers[1].roof.kind, TsumaRoofKind.irimoya);
      expect(watchtower.exteriorStairs.length, 1);
      expect(
        watchtower.exteriorStairs.single.face,
        TsumaCardinalFace.southFront,
      );
      expect(watchtower.tiers[0].interior?.floorZones, isNotEmpty);
      expect(watchtower.tiers[0].interior?.columns, isNotEmpty);

      final kakitaHall = archFor('kakita_main_hall');
      expect(kakitaHall.tiers.length, 2);
      expect(
        kakitaHall.tiers[0].widthMeters,
        closeTo(kakitaHall.tiers[1].widthMeters, 0.01),
      );
      expect(
        kakitaHall.tiers[0].depthMeters,
        closeTo(kakitaHall.tiers[1].depthMeters, 0.01),
      );
      expect(kakitaHall.tiers[0].interior?.floorZones, isNotEmpty);
      expect(kakitaHall.tiers[0].interior?.partitions, isNotEmpty);

      final seKeep = archFor('kakita_se_keep');
      expect(seKeep.tiers.length, 3);
      expect(seKeep.tiers[0].wallKind, TsumaWallKind.batteredNurigomeBastion);
      expect(seKeep.tiers[0].interior?.floorZones, isNotEmpty);
      expect(seKeep.tiers[0].interior?.partitions, isNotEmpty);
    },
  );

  testWidgets('Q1 renders cleanly in exterior and interior cutaway modes', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final carto = await CartographicBaseBaker.bakeAll();
      final boats = await BoatAtlasBaker.bakeAll();
      try {
        const size = Size(640, 440);
        final q1 = Tsuma2dCamera.quadrantBoxes.firstWhere((q) => q.id == 'q1');
        final cam = Tsuma2dCamera()
          ..frameUvBox(q1.uMin, q1.vMin, q1.uMax, q1.vMax, size);

        for (final interiors in [false, true]) {
          final recorder = ui.PictureRecorder();
          Tsuma2dPainter(
            camera: cam,
            cartographicAssets: carto,
            boatAtlases: boats,
            animTime: 0.25,
            showDistrictLabels: false,
            showInteriors: interiors,
            useWindShader: false,
          ).paint(Canvas(recorder, Offset.zero & size), size);
          final picture = recorder.endRecording();
          final image = await picture.toImage(
            size.width.round(),
            size.height.round(),
          );
          expect(image.width, 640);
          expect(image.height, 440);
          picture.dispose();
          image.dispose();
        }
      } finally {
        carto.dispose();
        boats.dispose();
      }
    });
  });
}
