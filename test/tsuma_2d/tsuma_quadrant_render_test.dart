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
    final renderInteriors =
        Platform.environment['TSUMA_RENDER_INTERIORS'] == 'true';
    final renderWaterwheel =
        Platform.environment['TSUMA_RENDER_WATERWHEEL'] == 'true';
    final buildingsEnv = Platform.environment['TSUMA_RENDER_BUILDINGS'];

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
          // Fast smoke check with small viewport across town & regional presets
          const sz = Size(400, 300);
          for (final presetId in const [
            'overview',
            'kakita_region',
            'courts_of_stone',
          ]) {
            final preset = Tsuma2dCamera.presets.firstWhere(
              (p) => p.id == presetId,
            );
            final cam = Tsuma2dCamera()..applyPreset(preset);
            final recorder = ui.PictureRecorder();
            Tsuma2dPainter(
              camera: cam,
              cartographicAssets: carto,
              boatAtlases: boats,
              animTime: 0,
              showDistrictLabels: presetId != 'overview',
              debugOverlay: presetId == 'overview',
            ).paint(Canvas(recorder, Offset.zero & sz), sz);
            final pic = recorder.endRecording();
            final img = await pic.toImage(400, 300);
            pic.dispose();
            img.dispose();
          }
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
              waterProgram: waterProg,
              showDistrictLabels: false,
              useWindShader: false,
            ),
            size: renderSize,
            outPath: '$outDir/${q.id}_${tag}_render.png',
          );

          if (renderInteriors) {
            await _renderToPng(
              painter: Tsuma2dPainter(
                camera: cam,
                cartographicAssets: carto,
                boatAtlases: boats,
                animTime: 0,
                waterProgram: waterProg,
                showDistrictLabels: false,
                showInteriors: true,
                useWindShader: false,
              ),
              size: renderSize,
              outPath: '$outDir/${q.id}_${tag}_interior.png',
            );
          }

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
        if (wanted.contains('bridges')) {
          const bridgeSize = Size(1200, 860);
          const bridgeShots = [
            (
              file: 'bridge_waterwheel_default.png',
              u: 0.474,
              v: 0.820,
              zoom: 5.8,
              yaw: 0.0,
            ),
            (
              file: 'bridge_waterwheel_front.png',
              u: 0.474,
              v: 0.820,
              zoom: 6.0,
              yaw: 3.95,
            ),
            (
              file: 'bridge_waterwheel_back.png',
              u: 0.474,
              v: 0.820,
              zoom: 5.8,
              yaw: 0.55,
            ),
            (
              file: 'bridge_central_covered.png',
              u: 0.478,
              v: 0.569,
              zoom: 6.2,
              yaw: 0.0,
            ),
            (
              file: 'bridge_east_covered_arch.png',
              u: 0.658,
              v: 0.674,
              zoom: 6.2,
              yaw: 0.0,
            ),
            (
              file: 'bridge_west_twins.png',
              u: 0.155,
              v: 0.738,
              zoom: 5.0,
              yaw: 0.0,
            ),
            (
              file: 'bridge_gate_of_tsuma.png',
              u: 0.136,
              v: 0.569,
              zoom: 6.2,
              yaw: 0.0,
            ),
            (
              file: 'bridge_shrine_moat.png',
              u: 0.522,
              v: 0.490,
              zoom: 5.6,
              yaw: 0.0,
            ),
          ];
          for (final s in bridgeShots) {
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
              size: bridgeSize,
              outPath: '$outDir/${s.file}',
            );
          }
        }
        if (wanted.contains('region')) {
          const regionSize = Size(1600, 1000);
          const regionShots = [
            (
              file: 'region_default.png',
              u: 0.34,
              v: 0.90,
              zoom: 0.29,
              yaw: 0.0,
              labels: true,
            ),
            (
              file: 'region_rotated_322.png',
              u: 0.34,
              v: 0.90,
              zoom: 0.29,
              yaw: 5.62,
              labels: true,
            ),
            (
              file: 'region_kyuden_doji.png',
              u: 1.06,
              v: 2.02,
              zoom: 1.65,
              yaw: 0.0,
              labels: true,
            ),
          ];
          for (final s in regionShots) {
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
                showDistrictLabels: s.labels,
                useWindShader: false,
              ),
              size: regionSize,
              outPath: '$outDir/${s.file}',
            );
          }
        }
        if (renderWaterwheel) {
          const wwSize = Size(1200, 860);
          final wwShots = [
            (file: 'waterwheel_se_0.png', zoom: 11.5, yaw: 0.0),
            (file: 'waterwheel_nw_180.png', zoom: 11.0, yaw: 2.8),
          ];
          for (final s in wwShots) {
            final cam = Tsuma2dCamera(
              targetX: TsumaMapData.mapUToX(0.471),
              targetZ: TsumaMapData.mapVToZ(0.816),
              zoom: s.zoom,
              yaw: s.yaw,
            );
            await _renderToPng(
              painter: Tsuma2dPainter(
                camera: cam,
                cartographicAssets: carto,
                boatAtlases: boats,
                animTime: 0.35,
                waterProgram: waterProg,
                showDistrictLabels: false,
                useWindShader: false,
              ),
              size: wwSize,
              outPath: '$outDir/${s.file}',
            );
          }
        }
        if (buildingsEnv != null && buildingsEnv.isNotEmpty) {
          const heroSize = Size(900, 720);
          for (final rawId in buildingsEnv.split(',')) {
            final id = rawId.trim();
            if (id.isEmpty) continue;
            final b = TsumaMapData.buildings
                .cast<Tsuma2dBuilding?>()
                .firstWhere((e) => e?.id == id, orElse: () => null);
            if (b == null) {
              throw StateError(
                'Unknown building id in TSUMA_RENDER_BUILDINGS: $id',
              );
            }
            final maxSpan = math.max(b.widthMeters, b.depthMeters);
            final zoom = (340.0 / math.max(maxSpan, 8.0)).clamp(6.0, 22.0);
            final tx = TsumaMapData.mapUToX(b.u);
            final tz = TsumaMapData.mapVToZ(b.v);
            for (final shot in [
              (file: '${id}_ext_0.png', yaw: 0.0, cutaway: false),
              (file: '${id}_ext_180.png', yaw: math.pi, cutaway: false),
              (file: '${id}_int_0.png', yaw: 0.0, cutaway: true),
            ]) {
              final cam = Tsuma2dCamera(
                targetX: tx,
                targetZ: tz,
                zoom: zoom,
                yaw: shot.yaw,
              );
              await _renderToPng(
                painter: Tsuma2dPainter(
                  camera: cam,
                  cartographicAssets: carto,
                  boatAtlases: boats,
                  animTime: 0.35,
                  waterProgram: waterProg,
                  showDistrictLabels: false,
                  cutawayBuildingId: shot.cutaway ? id : null,
                  useWindShader: false,
                ),
                size: heroSize,
                outPath: '$outDir/${shot.file}',
              );
            }
          }
        }
      } finally {
        carto.dispose();
        boats.dispose();
      }
    });
  });
}
