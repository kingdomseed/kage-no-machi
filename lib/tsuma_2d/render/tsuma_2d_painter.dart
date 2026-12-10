import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:kage_no_machi/tsuma_2d/data/courts_of_stone_data.dart';
import 'package:kage_no_machi/tsuma_2d/data/tsuma_map_data.dart';
import 'package:kage_no_machi/tsuma_2d/render/cartographic_base_baker.dart';
import 'package:kage_no_machi/tsuma_2d/render/tsuma_2d_camera.dart';
import 'package:kage_no_machi/tsuma_2d/render/tsuma_building_detail_renderer.dart';
import 'package:kage_no_machi/tsuma_2d/render/tsuma_building_renderer.dart';
import 'package:kage_no_machi/tsuma_2d/render/tsuma_infrastructure_renderer.dart';
import 'package:kage_no_machi/tsuma_2d/render/tsuma_landscape_renderer.dart';
import 'package:kage_no_machi/tsuma_2d/ships/boat_archetypes.dart';
import 'package:kage_no_machi/tsuma_2d/ships/boat_atlas_baker.dart';
import 'package:kage_no_machi/tsuma_2d/verify/tsuma_layout_validator.dart';
import 'package:material_ui/material_ui.dart';

class Tsuma2dPainter extends CustomPainter {
  new({
    required this.camera,
    required this.cartographicAssets,
    required this.boatAtlases,
    required this.animTime,
    this.paperProgram,
    this.waterProgram,
    this.showDistrictLabels = true,
    this.showHatchShadows = true,
    this.showInteriors = false,
    this.cutawayBuildingId,
    this.useWindShader = true,
    this.hoveredLabel,
    this.hoveredWorldPos,
    this.selectedWorldPos,
    this.debugOverlay = false,
    this.debugOverlaps = const [],
  });

  final Tsuma2dCamera camera;
  final CartographicAssets cartographicAssets;
  final BoatAtlasCollection boatAtlases;
  final double animTime;
  final ui.FragmentProgram? paperProgram;
  final ui.FragmentProgram? waterProgram;
  final bool showDistrictLabels;
  final bool showHatchShadows;
  final bool showInteriors;
  final String? cutawayBuildingId;
  final bool useWindShader;
  final String? hoveredLabel;
  final ({double x, double z})? hoveredWorldPos;
  final ({double x, double z})? selectedWorldPos;
  final bool debugOverlay;
  final List<Tsuma2dOverlapIssue> debugOverlaps;

  @override
  void paint(Canvas canvas, Size size) {
    final tsumaCam = camera.toTsumaLocalCamera();

    // 1. Live animated sea-chart water wash & baked land biome map
    if (waterProgram != null) {
      final waterShader = waterProgram!.fragmentShader()
        ..setFloat(0, size.width)
        ..setFloat(1, size.height)
        ..setFloat(2, camera.targetX)
        ..setFloat(3, camera.targetZ)
        ..setFloat(4, camera.zoom)
        ..setFloat(5, camera.yaw)
        ..setFloat(6, camera.pitchRatio)
        ..setFloat(7, animTime);
      canvas.drawRect(Offset.zero & size, Paint()..shader = waterShader);
    } else {
      canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              CartographicPalette.waterBase,
              CartographicPalette.waterDeep,
            ],
          ).createShader(Offset.zero & size),
      );
    }
    CartographicBaseBaker.drawBakedBaseMap(
      canvas,
      size,
      camera,
      cartographicAssets,
    );

    // 2. Vector shorelines, broken-ink shore ripples, river currents & overlays
    CartographicBaseBaker.drawVectorCoastlinesAndWater(
      canvas,
      size,
      camera,
      tsumaCam,
      cartographicAssets,
      animTime,
    );
    CartographicBaseBaker.drawSeaChartOverlays(
      canvas,
      size,
      camera,
      tsumaCam,
      animTime,
      showWaterLabels: showDistrictLabels,
    );

    // 2.5. Courtyard stone terraces, gravel raking, and estate grounds
    if (camera.zoom >= 0.14) {
      TsumaBuildingDetailRenderer.drawCompoundYards(canvas, size, tsumaCam);
    }

    // 3. Land parallel ink-hatched shadows
    final hatchPaint = showHatchShadows
        ? (Paint()..shader = cartographicAssets.hatchShader)
        : null;
    if (hatchPaint != null) {
      if (camera.zoom >= 0.10) {
        TsumaBuildingRenderer.drawHatchedShadows(
          canvas,
          size,
          tsumaCam,
          hatchPaint,
        );
        TsumaInfrastructureRenderer.drawHatchedShadows(
          canvas,
          size,
          tsumaCam,
          hatchPaint,
        );
        TsumaLandscapeRenderer.drawHatchedShadows(
          canvas,
          size,
          tsumaCam,
          hatchPaint,
        );
      }
      TsumaBuildingRenderer.drawRegionalHatchedShadows(
        canvas,
        size,
        camera,
        hatchPaint,
      );
      TsumaInfrastructureRenderer.drawRegionalHatchedShadows(
        canvas,
        size,
        camera,
        hatchPaint,
      );
      TsumaLandscapeRenderer.drawRegionalHatchedShadows(
        canvas,
        size,
        camera,
        hatchPaint,
      );
    }

    // 4. Unified depth-sorted 2.5D render list (far -> near)
    final items = <Tsuma2dDrawItem>[];
    TsumaLandscapeRenderer.collectRegionalDrawItems(
      items,
      size,
      camera,
      cartographicAssets,
    );
    TsumaInfrastructureRenderer.collectRegionalDrawItems(
      items,
      size,
      camera,
      animTime,
    );
    TsumaBuildingRenderer.collectRegionalDrawItems(items, size, camera);

    if (camera.zoom >= 0.09) {
      TsumaLandscapeRenderer.collectDrawItems(
        items,
        size,
        tsumaCam,
        cartographicAssets,
      );
      TsumaInfrastructureRenderer.collectDrawItems(
        items,
        size,
        tsumaCam,
        animTime,
        hatchPaint: hatchPaint,
        showInteriors: showInteriors,
      );
      TsumaBuildingRenderer.collectDrawItems(
        items,
        size,
        tsumaCam,
        showInteriors: showInteriors,
        cutawayBuildingId: cutawayBuildingId,
      );
    } else {
      TsumaBuildingRenderer.collectTsumaFarPlaceholder(items, size, camera);
    }

    // Add all 7 town boats (Tsuma-local) + sea-chart coastal vessels (world)
    if (camera.zoom >= 0.10) {
      for (var i = 0; i < TsumaMapData.boats.length; i++) {
        final boat = TsumaMapData.boats[i];
        final bx = TsumaMapData.mapUToX(boat.u);
        final bz = TsumaMapData.mapVToZ(boat.v);
        final p = tsumaCam.project(bx, 0, bz, size);
        if (p.dx < -180 ||
            p.dx > size.width + 180 ||
            p.dy < -180 ||
            p.dy > size.height + 180) {
          continue;
        }
        final arch = BoatArchetype.forBoat(boat);
        final atlas = boatAtlases.atlases[arch.id];
        if (atlas == null) continue;

        final bob = math.sin(animTime * 1.9 + i * 1.3) * 0.14;
        final driftYaw = math.sin(animTime * 0.45 + i * 2.1) * 0.03;
        final relHeading = boat.yawRadians - tsumaCam.yaw + driftYaw;

        items.add((
          depth: tsumaCam.depthKey(bx, bz),
          draw: (c) => BoatAtlasBaker.drawBakedBoat(
            canvas: c,
            atlas: atlas,
            waterScreenPos: p,
            relativeHeadingRad: relHeading,
            cameraZoom: tsumaCam.zoom,
            animTime: animTime,
            sailTint: arch.defaultSailTint,
            sailProgram: boatAtlases.sailProgram,
            bobMeters: bob,
            useWindShader: useWindShader,
          ),
        ));
      }
    }

    for (var i = 0; i < CourtsOfStoneData.seaVessels.length; i++) {
      final boat = CourtsOfStoneData.seaVessels[i];
      final bx = CourtsOfStoneData.fxToWorldX(boat.u);
      final bz = CourtsOfStoneData.fyToWorldZ(boat.v);
      final p = camera.project(bx, 0, bz, size);
      if (p.dx < -180 ||
          p.dx > size.width + 180 ||
          p.dy < -180 ||
          p.dy > size.height + 180) {
        continue;
      }
      final arch = (boat.id.contains('galleon') || boat.id.contains('mantis'))
          ? BoatArchetype.estuarySailer
          : BoatArchetype.merchantTwinSail;
      final atlas = boatAtlases.atlases[arch.id];
      if (atlas == null) continue;

      final bob = math.sin(animTime * 1.6 + i * 1.7) * 0.25;
      final driftYaw = math.sin(animTime * 0.40 + i * 1.9) * 0.03;
      final relHeading = boat.yawRadians - camera.yaw + driftYaw;
      final scaledZoom = (camera.zoom * (boat.lengthMeters / arch.lengthMeters))
          .clamp(0.28, 3.2);

      items.add((
        depth: camera.depthKey(bx, bz),
        draw: (c) => BoatAtlasBaker.drawBakedBoat(
          canvas: c,
          atlas: atlas,
          waterScreenPos: p,
          relativeHeadingRad: relHeading,
          cameraZoom: scaledZoom,
          animTime: animTime,
          sailTint: arch.defaultSailTint,
          sailProgram: boatAtlases.sailProgram,
          bobMeters: bob,
          useWindShader: useWindShader,
        ),
      ));
    }

    items.sort((a, b) => b.depth.compareTo(a.depth));
    for (final item in items) {
      item.draw(canvas);
    }

    // 5. Optional hovered / selected entity highlight rings
    if (hoveredWorldPos != null) {
      final hp = camera.project(
        hoveredWorldPos!.x,
        0,
        hoveredWorldPos!.z,
        size,
      );
      canvas.drawCircle(
        hp,
        (7.5 * camera.zoom).clamp(12, 34),
        Paint()
          ..color = const Color(0xAAB53B2B)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0,
      );
    }
    if (selectedWorldPos != null) {
      final sp = camera.project(
        selectedWorldPos!.x,
        0,
        selectedWorldPos!.z,
        size,
      );
      canvas.drawCircle(
        sp,
        (9.5 * camera.zoom).clamp(16, 42),
        Paint()
          ..color = CartographicPalette.goldOrb
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6,
      );
    }

    // 6. Optional parchment district cartouche labels (3-tier LOD)
    if (showDistrictLabels) {
      _drawDistrictCartouches(canvas, size, tsumaCam);
    }

    // 7. Subtle cotton-rag parchment tooth + warm chart vignette shader
    if (paperProgram != null) {
      final shader = paperProgram!.fragmentShader()
        ..setFloat(0, size.width)
        ..setFloat(1, size.height)
        ..setFloat(2, camera.targetX)
        ..setFloat(3, camera.targetZ)
        ..setFloat(4, camera.zoom);
      canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = shader
          ..blendMode = BlendMode.multiply,
      );
    }

    // 8. Optional verification overlay (0.02 UV grid + OBBs + overlap alerts)
    if (debugOverlay) {
      _drawDebugOverlay(canvas, size, tsumaCam);
    }
  }

  void _drawDebugOverlay(Canvas canvas, Size size, Tsuma2dCamera tsumaCam) {
    final gridPaint = Paint()
      ..color = const Color(0x709A2620)
      ..strokeWidth = 1.0;

    for (var ui = 10; ui <= 94; ui += 2) {
      final u = ui / 100.0;
      final wx = TsumaMapData.mapUToX(u);
      final p0 = tsumaCam.project(wx, 0, TsumaMapData.mapVToZ(0.20), size);
      final p1 = tsumaCam.project(wx, 0, TsumaMapData.mapVToZ(0.96), size);
      if ((p0.dx < -20 && p1.dx < -20) ||
          (p0.dx > size.width + 20 && p1.dx > size.width + 20)) {
        continue;
      }
      canvas.drawLine(p0, p1, gridPaint);
    }

    for (var vi = 24; vi <= 94; vi += 2) {
      final v = vi / 100.0;
      final wz = TsumaMapData.mapVToZ(v);
      final p0 = tsumaCam.project(TsumaMapData.mapUToX(0.05), 0, wz, size);
      final p1 = tsumaCam.project(TsumaMapData.mapUToX(0.97), 0, wz, size);
      if ((p0.dy < -20 && p1.dy < -20) ||
          (p0.dy > size.height + 20 && p1.dy > size.height + 20)) {
        continue;
      }
      canvas.drawLine(p0, p1, gridPaint);
    }

    final badIds = <String>{
      for (final o in debugOverlaps) ...[o.buildingA, o.buildingB],
    };
    final okStroke = Paint()
      ..color = const Color(0xCC008B9B)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final badFill = Paint()..color = const Color(0x55E52525);
    final badStroke = Paint()
      ..color = const Color(0xFFFF1A1A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4;
    final okDot = Paint()..color = const Color(0xFF005C66);
    final badDot = Paint()..color = const Color(0xFFFF1A1A);

    for (final b in TsumaMapData.buildings) {
      if (b.kind == Tsuma2dBuildingKind.pond ||
          b.kind == Tsuma2dBuildingKind.skybridge) {
        continue;
      }
      final cx = TsumaMapData.mapUToX(b.u);
      final cz = TsumaMapData.mapVToZ(b.v);
      final baseY = TsumaBuildingRenderer.groundYForBuilding(b, cx, cz);
      final center = tsumaCam.project(cx, baseY, cz, size);
      if (center.dx < -160 ||
          center.dx > size.width + 160 ||
          center.dy < -160 ||
          center.dy > size.height + 160) {
        continue;
      }
      final isBad = badIds.contains(b.id);
      for (final obb in TsumaLayoutValidator.decomposeBuilding(b)) {
        final corners = TsumaLayoutValidator.obbCorners(obb);
        final poly = Path();
        for (var i = 0; i < corners.length; i++) {
          final sp = tsumaCam.project(corners[i].x, baseY, corners[i].z, size);
          if (i == 0) {
            poly.moveTo(sp.dx, sp.dy);
          } else {
            poly.lineTo(sp.dx, sp.dy);
          }
        }
        poly.close();
        if (isBad) {
          canvas
            ..drawPath(poly, badFill)
            ..drawPath(poly, badStroke);
        } else {
          canvas.drawPath(poly, okStroke);
        }
      }
      canvas.drawCircle(center, 2.5, isBad ? badDot : okDot);
    }
  }

  void _drawDistrictCartouches(
    Canvas canvas,
    Size size,
    Tsuma2dCamera tsumaCam,
  ) {
    if (camera.zoom < 0.85) {
      _drawRegionalCartouches(canvas, size);
      return;
    }
    final fontSize = (camera.zoom < 1.3 ? 9.0 : 10.5);
    for (final lbl in TsumaMapData.districtLabels.where((e) => !e.isWater)) {
      final wx = TsumaMapData.mapUToX(lbl.u);
      final wz = TsumaMapData.mapVToZ(lbl.v);
      final pos = tsumaCam.project(wx, 0, wz, size);
      if (pos.dx < -140 ||
          pos.dx > size.width + 140 ||
          pos.dy < -50 ||
          pos.dy > size.height + 50) {
        continue;
      }

      final tp = TextPainter(
        text: TextSpan(
          text: lbl.text,
          style: TextStyle(
            color: CartographicPalette.inkDark,
            fontSize: fontSize,
            fontFamily: 'Georgia',
            fontWeight: FontWeight.w700,
            letterSpacing: 0.7,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      final box = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: pos,
          width: tp.width + 16,
          height: tp.height + 8,
        ),
        const Radius.circular(3),
      );

      canvas
        ..drawRRect(
          box.shift(const Offset(1.5, 2)),
          Paint()..color = const Color(0x40201C16),
        )
        ..drawRRect(box, Paint()..color = const Color(0xEAF2EAD6))
        ..drawRRect(
          box,
          Paint()
            ..color = CartographicPalette.inkDark
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.0,
        );
      tp.paint(
        canvas,
        Offset(pos.dx - tp.width * 0.5, pos.dy - tp.height * 0.5),
      );
    }
  }

  void _drawRegionalCartouches(Canvas canvas, Size size) {
    // 1. Calligraphic sea & region watermarks
    for (final lbl in CourtsOfStoneData.cosCalligraphyLabels) {
      final wx = CourtsOfStoneData.fxToWorldX(lbl.fx);
      final wz = CourtsOfStoneData.fyToWorldZ(lbl.fy);
      final pos = camera.project(wx, 0, wz, size);
      if (pos.dx < -220 ||
          pos.dx > size.width + 220 ||
          pos.dy < -100 ||
          pos.dy > size.height + 100) {
        continue;
      }
      final isAllCaps = lbl.text == lbl.text.toUpperCase();
      final tp = TextPainter(
        text: TextSpan(
          text: lbl.text,
          style: TextStyle(
            color: lbl.isSea
                ? const Color(0x98203440)
                : (isAllCaps
                      ? const Color(0x9A26231D)
                      : const Color(0x88352F26)),
            fontSize: isAllCaps ? (camera.zoom < 0.11 ? 12.5 : 14.0) : 10.5,
            fontStyle: isAllCaps ? FontStyle.normal : FontStyle.italic,
            fontWeight: isAllCaps ? FontWeight.w700 : FontWeight.w500,
            fontFamily: 'Georgia',
            letterSpacing: isAllCaps ? 2.2 : 1.1,
          ),
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
      )..layout();
      canvas
        ..save()
        ..translate(pos.dx, pos.dy)
        ..rotate(lbl.tiltRad - camera.yaw);
      tp.paint(canvas, Offset(-tp.width * 0.5, -tp.height * 0.5));
      canvas.restore();
    }

    // 2. Settlements with LOD tiers and greedy de-overlap (TSUMA hero first)
    int priority(CosSettlement s) {
      if (s.id == 'set_tsuma') return 0;
      if (s.id == 'set_kyuden_doji') return 1;
      if (s.isPrimary) return 2;
      return 3;
    }

    final candidates =
        CourtsOfStoneData.cosSettlements
            .where((s) => camera.zoom >= 0.11 || s.isPrimary)
            .toList()
          ..sort((a, b) => priority(a).compareTo(priority(b)));

    final placed = <Rect>[];
    for (final s in candidates) {
      final wx = CourtsOfStoneData.fxToWorldX(s.fx);
      final wz = CourtsOfStoneData.fyToWorldZ(s.fy);
      final pos = camera.project(wx, 0, wz, size);
      if (pos.dx < -180 ||
          pos.dx > size.width + 180 ||
          pos.dy < -80 ||
          pos.dy > size.height + 80) {
        continue;
      }

      if (s.isWaterLandmark) {
        final tp = TextPainter(
          text: TextSpan(
            text: s.name,
            style: const TextStyle(
              color: Color(0x98203440),
              fontSize: 9.8,
              fontStyle: FontStyle.italic,
              fontWeight: FontWeight.w500,
              fontFamily: 'Georgia',
              letterSpacing: 0.9,
            ),
          ),
          textAlign: TextAlign.center,
          textDirection: TextDirection.ltr,
        )..layout();
        final r = Rect.fromCenter(
          center: pos,
          width: tp.width + 8,
          height: tp.height + 6,
        );
        if (placed.any((p) => p.overlaps(r))) continue;
        placed.add(r);
        tp.paint(
          canvas,
          Offset(pos.dx - tp.width * 0.5, pos.dy - tp.height * 0.5),
        );
        continue;
      }

      final isHero = s.id == 'set_tsuma';
      final isFar = camera.zoom < 0.11;
      final labelText = isHero
          ? 'TSUMA'
          : (isFar && s.id == 'set_kyuden_doji'
                ? 'KYŪDEN DOJI'
                : s.name.toUpperCase());
      final tp = TextPainter(
        text: TextSpan(
          text: labelText,
          style: TextStyle(
            color: CartographicPalette.inkDark,
            fontSize: isHero ? (isFar ? 10.5 : 13.5) : (isFar ? 8.2 : 9.0),
            fontFamily: 'Georgia',
            fontWeight: FontWeight.w700,
            letterSpacing: isHero ? 2.0 : 0.7,
          ),
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
      )..layout();

      final boxW = tp.width + (isHero ? (isFar ? 16 : 22) : 12);
      final boxH = tp.height + (isHero ? (isFar ? 7 : 10) : 6);
      final pad = isFar ? 2.0 : 6.0;
      final collideRect = Rect.fromCenter(
        center: pos,
        width: boxW + pad,
        height: boxH + pad,
      );
      if (!isHero && placed.any((p) => p.overlaps(collideRect))) continue;
      placed.add(collideRect);

      final box = RRect.fromRectAndRadius(
        Rect.fromCenter(center: pos, width: boxW, height: boxH),
        Radius.circular(isHero ? 4 : 3),
      );
      canvas
        ..drawRRect(
          box.shift(const Offset(1.5, 2)),
          Paint()..color = const Color(0x40201C16),
        )
        ..drawRRect(
          box,
          Paint()
            ..color = isHero
                ? const Color(0xF5F6EED9)
                : const Color(0xE2EEE5CE),
        )
        ..drawRRect(
          box,
          Paint()
            ..color = CartographicPalette.inkDark
            ..style = PaintingStyle.stroke
            ..strokeWidth = isHero ? 1.4 : 0.85,
        );
      tp.paint(
        canvas,
        Offset(pos.dx - tp.width * 0.5, pos.dy - tp.height * 0.5),
      );
    }
  }

  @override
  bool shouldRepaint(covariant Tsuma2dPainter oldDelegate) =>
      oldDelegate.animTime != animTime ||
      oldDelegate.camera.targetX != camera.targetX ||
      oldDelegate.camera.targetZ != camera.targetZ ||
      oldDelegate.camera.zoom != camera.zoom ||
      oldDelegate.camera.yaw != camera.yaw ||
      oldDelegate.showDistrictLabels != showDistrictLabels ||
      oldDelegate.showHatchShadows != showHatchShadows ||
      oldDelegate.showInteriors != showInteriors ||
      oldDelegate.cutawayBuildingId != cutawayBuildingId ||
      oldDelegate.useWindShader != useWindShader ||
      oldDelegate.hoveredLabel != hoveredLabel ||
      oldDelegate.selectedWorldPos != selectedWorldPos ||
      oldDelegate.debugOverlay != debugOverlay ||
      oldDelegate.debugOverlaps.length != debugOverlaps.length;
}
