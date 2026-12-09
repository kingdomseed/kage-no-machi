import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:kage_no_machi/tsuma_2d/data/tsuma_map_data.dart';
import 'package:kage_no_machi/tsuma_2d/render/cartographic_base_baker.dart';
import 'package:kage_no_machi/tsuma_2d/render/tsuma_2d_camera.dart';
import 'package:kage_no_machi/tsuma_2d/render/tsuma_2d_painter.dart';
import 'package:kage_no_machi/tsuma_2d/render/tsuma_building_renderer.dart';
import 'package:kage_no_machi/tsuma_2d/ships/boat_atlas_baker.dart';
import 'package:kage_no_machi/tsuma_2d/verify/tsuma_layout_validator.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _renderToPng({
  required Tsuma2dPainter painter,
  required Size size,
  required String outPath,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder, Offset.zero & size);
  painter.paint(canvas, size);
  final picture = recorder.endRecording();
  final image = await picture.toImage(size.width.round(), size.height.round());
  picture.dispose();
  final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  if (byteData == null) {
    throw StateError('Failed to encode PNG bytes for $outPath');
  }
  await File(outPath).writeAsBytes(byteData.buffer.asUint8List());
}

void main() {
  testWidgets('offscreen quadrant renderer and composite shapes smoke', (
    tester,
  ) async {
    final outDir = Platform.environment['TSUMA_RENDER_OUT_DIR'];
    final quadEnv = Platform.environment['TSUMA_RENDER_QUADRANTS'];
    final tag = Platform.environment['TSUMA_RENDER_TAG'] ?? 'pass';

    await tester.runAsync(() async {
      final carto = await CartographicBaseBaker.bakeAll();
      final boats = await BoatAtlasBaker.bakeAll();
      ui.FragmentProgram? waterProg;
      try {
        waterProg = await ui.FragmentProgram.fromAsset(
          'shaders/tsuma_water.frag',
        );
      } on Object {
        waterProg = null;
      }
      try {
        if (outDir == null || outDir.isEmpty) {
          // Fast smoke check with small viewport
          final cam = Tsuma2dCamera()..applyPreset(Tsuma2dCamera.presets.first);
          final recorder = ui.PictureRecorder();
          const sz = Size(400, 300);
          Tsuma2dPainter(
            camera: cam,
            cartographicAssets: carto,
            boatAtlases: boats,
            animTime: 0,
            showDistrictLabels: false,
            debugOverlay: true,
          ).paint(Canvas(recorder, Offset.zero & sz), sz);
          final pic = recorder.endRecording();
          final img = await pic.toImage(400, 300);
          pic.dispose();
          img.dispose();
          return;
        }

        await Directory(outDir).create(recursive: true);
        final wanted = (quadEnv == null || quadEnv.isEmpty || quadEnv == 'all')
            ? Tsuma2dCamera.quadrantBoxes.map((q) => q.id).toSet()
            : quadEnv.split(',').map((s) => s.trim()).toSet();

        const renderSize = Size(1600, 1100);
        for (final q in Tsuma2dCamera.quadrantBoxes) {
          if (!wanted.contains(q.id)) continue;

          final cam = Tsuma2dCamera()
            ..frameUvBox(q.uMin, q.vMin, q.uMax, q.vMax, renderSize);

          final overlaps = TsumaLayoutValidator.findOverlaps(
            TsumaMapData.buildings,
            onlyQuadrants: {q.id},
          );
          final waterIssues = TsumaLayoutValidator.findWaterEncroachments(
            TsumaMapData.buildings,
            onlyQuadrants: {q.id},
          );

          await _renderToPng(
            painter: Tsuma2dPainter(
              camera: cam,
              cartographicAssets: carto,
              boatAtlases: boats,
              animTime: 0,
              showDistrictLabels: false,
              useWindShader: false,
            ),
            size: renderSize,
            outPath: '$outDir/${q.id}_${tag}_render.png',
          );

          await _renderToPng(
            painter: Tsuma2dPainter(
              camera: cam,
              cartographicAssets: carto,
              boatAtlases: boats,
              animTime: 0,
              showDistrictLabels: false,
              useWindShader: false,
              debugOverlay: true,
              debugOverlaps: overlaps,
            ),
            size: renderSize,
            outPath: '$outDir/${q.id}_${tag}_debug.png',
          );

          final badIds = <String>{
            for (final o in overlaps) ...[o.buildingA, o.buildingB],
          };
          final qBuildings = TsumaMapData.buildings
              .where((b) => b.quadrant == q.id)
              .toList();
          final projectedBuildings = <Map<String, Object?>>[
            for (final b in qBuildings)
              () {
                final bx = TsumaMapData.mapUToX(b.u);
                final bz = TsumaMapData.mapVToZ(b.v);
                final by = TsumaBuildingRenderer.groundYForBuilding(b, bx, bz);
                final sp = cam.project(bx, by + 0.15, bz, renderSize);
                return <String, Object?>{
                  'id': b.id,
                  'quadrant': b.quadrant,
                  'sx': double.parse(sp.dx.toStringAsFixed(1)),
                  'sy': double.parse(sp.dy.toStringAsFixed(1)),
                  'isOverlap': badIds.contains(b.id),
                };
              }(),
          ];
          final uTicks = <Map<String, Object?>>[
            for (var ui = 10; ui <= 94; ui += 2)
              () {
                final u = ui / 100.0;
                final sp = cam.project(
                  TsumaMapData.mapUToX(u),
                  0,
                  TsumaMapData.mapVToZ(q.vMin),
                  renderSize,
                );
                return <String, Object?>{
                  'label': u.toStringAsFixed(2),
                  'sx': double.parse(sp.dx.toStringAsFixed(1)),
                };
              }(),
          ];
          final vTicks = <Map<String, Object?>>[
            for (var vi = 24; vi <= 94; vi += 2)
              () {
                final v = vi / 100.0;
                final sp = cam.project(
                  TsumaMapData.mapUToX(q.uMin),
                  0,
                  TsumaMapData.mapVToZ(v),
                  renderSize,
                );
                return <String, Object?>{
                  'label': v.toStringAsFixed(2),
                  'sy': double.parse(sp.dy.toStringAsFixed(1)),
                };
              }(),
          ];

          final report = <String, Object?>{
            'quadrant': q.id,
            'label': q.label,
            'tag': tag,
            'buildingCount': qBuildings.length,
            'overlapCount': overlaps.length,
            'overlaps': [
              for (final o in overlaps)
                {
                  'a': o.buildingA,
                  'b': o.buildingB,
                  'districtA': o.districtA,
                  'districtB': o.districtB,
                  'penetrationMeters': double.parse(
                    o.penetrationMeters.toStringAsFixed(2),
                  ),
                },
            ],
            'waterEncroachmentCount': waterIssues.length,
            'waterEncroachments': [
              for (final w in waterIssues)
                {
                  'id': w.buildingId,
                  'district': w.district,
                  'minSignedDist': double.parse(
                    w.minSignedDist.toStringAsFixed(2),
                  ),
                },
            ],
            'projectedBuildings': projectedBuildings,
            'uTicks': uTicks,
            'vTicks': vTicks,
          };
          await File(
            '$outDir/${q.id}_${tag}_report.json',
          ).writeAsString(const JsonEncoder.withIndent('  ').convert(report));
        }

        if (wanted.contains('overview')) {
          const overviewSize = Size(2000, 1300);
          final cam = Tsuma2dCamera()
            ..frameUvBox(0.09, 0.25, 0.95, 0.94, overviewSize);

          final allOverlaps = TsumaLayoutValidator.findOverlaps(
            TsumaMapData.buildings,
          );
          final allWater = TsumaLayoutValidator.findWaterEncroachments(
            TsumaMapData.buildings,
          );

          await _renderToPng(
            painter: Tsuma2dPainter(
              camera: cam,
              cartographicAssets: carto,
              boatAtlases: boats,
              animTime: 0,
              waterProgram: waterProg,
              showDistrictLabels: false,
              useWindShader: false,
            ),
            size: overviewSize,
            outPath: '$outDir/overview_${tag}_render.png',
          );

          await _renderToPng(
            painter: Tsuma2dPainter(
              camera: cam,
              cartographicAssets: carto,
              boatAtlases: boats,
              animTime: 0,
              waterProgram: waterProg,
              useWindShader: false,
            ),
            size: overviewSize,
            outPath: '$outDir/overview_${tag}_labeled.png',
          );

          await _renderToPng(
            painter: Tsuma2dPainter(
              camera: cam,
              cartographicAssets: carto,
              boatAtlases: boats,
              animTime: 0,
              waterProgram: waterProg,
              showDistrictLabels: false,
              useWindShader: false,
              debugOverlay: true,
              debugOverlaps: allOverlaps,
            ),
            size: overviewSize,
            outPath: '$outDir/overview_${tag}_debug.png',
          );

          final byQuadrant = <String, int>{};
          for (final b in TsumaMapData.buildings) {
            byQuadrant[b.quadrant] = (byQuadrant[b.quadrant] ?? 0) + 1;
          }

          final overviewReport = <String, Object?>{
            'buildingCount': TsumaMapData.buildings.length,
            'overlapCount': allOverlaps.length,
            'overlaps': [
              for (final o in allOverlaps)
                {
                  'a': o.buildingA,
                  'b': o.buildingB,
                  'districtA': o.districtA,
                  'districtB': o.districtB,
                  'penetrationMeters': double.parse(
                    o.penetrationMeters.toStringAsFixed(2),
                  ),
                },
            ],
            'waterEncroachmentCount': allWater.length,
            'waterEncroachments': [
              for (final w in allWater)
                {
                  'id': w.buildingId,
                  'district': w.district,
                  'minSignedDist': double.parse(
                    w.minSignedDist.toStringAsFixed(2),
                  ),
                },
            ],
            'byQuadrant': byQuadrant,
          };
          await File('$outDir/overview_${tag}_report.json').writeAsString(
            const JsonEncoder.withIndent('  ').convert(overviewReport),
          );
        }

        if (wanted.contains('angles')) {
          const angleSize = Size(1440, 960);
          final shots = [
            (
              file: 'angle_magistrate_north.png',
              u: 0.195,
              v: 0.425,
              zoom: 3.5,
              yaw: 0.0,
            ),
            (
              file: 'angle_magistrate_south.png',
              u: 0.195,
              v: 0.425,
              zoom: 3.5,
              yaw: math.pi,
            ),
            (
              file: 'angle_harbor_water.png',
              u: 0.39,
              v: 0.82,
              zoom: 2.6,
              yaw: 0.0,
            ),
            (
              file: 'angle_academy_ground.png',
              u: 0.82,
              v: 0.62,
              zoom: 2.5,
              yaw: 0.0,
            ),
            (
              file: 'angle_amaterasu_ground.png',
              u: 0.39,
              v: 0.40,
              zoom: 2.5,
              yaw: 0.0,
            ),
            (
              file: 'angle_mountains_north.png',
              u: 0.42,
              v: 0.28,
              zoom: 1.85,
              yaw: 0.0,
            ),
            (
              file: 'angle_mountains_south.png',
              u: 0.42,
              v: 0.30,
              zoom: 1.85,
              yaw: math.pi,
            ),
            (
              file: 'angle_east_90.png',
              u: 0.68,
              v: 0.50,
              zoom: 2.3,
              yaw: math.pi * 0.5,
            ),
            (
              file: 'angle_amaterasu_side.png',
              u: 0.39,
              v: 0.40,
              zoom: 3.0,
              yaw: -0.9634,
            ),
            (
              file: 'angle_amaterasu_back.png',
              u: 0.39,
              v: 0.40,
              zoom: 3.0,
              yaw: 2.18,
            ),
            (
              file: 'angle_academy_close.png',
              u: 0.80,
              v: 0.63,
              zoom: 3.6,
              yaw: 0.0,
            ),
            (
              file: 'angle_academy_rotated.png',
              u: 0.80,
              v: 0.63,
              zoom: 3.4,
              yaw: 1.57,
            ),
          ];
          for (final s in shots) {
            final cam = Tsuma2dCamera(
              targetX: TsumaMapData.mapUToX(s.u),
              targetZ: TsumaMapData.mapVToZ(s.v),
              zoom: s.zoom,
              yaw: s.yaw,
            );
            await _renderToPng(
              painter: Tsuma2dPainter(
                camera: cam,
                cartographicAssets: carto,
                boatAtlases: boats,
                animTime: 0.8,
                waterProgram: waterProg,
                showDistrictLabels: false,
                useWindShader: false,
              ),
              size: angleSize,
              outPath: '$outDir/${s.file}',
            );
          }
        }
      } finally {
        carto.dispose();
        boats.dispose();
      }
    });
  });
}
