import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:kage_no_machi/tsuma_2d/ships/boat_archetypes.dart';
import 'package:kage_no_machi/tsuma_2d/ships/boat_slice_painter.dart';
import 'package:material_ui/material_ui.dart';

class BakedBoatAtlas {
  new({
    required this.archetype,
    required this.hullSheet,
    required this.sailSheet,
    required this.shadowSheet,
    required this.cellSize,
    required this.pixelsPerMeter,
  });

  static const int headingsCount = 64;
  static const int gridCols = 8;

  final BoatArchetype archetype;
  final ui.Image hullSheet;
  final ui.Image sailSheet;
  final ui.Image shadowSheet;
  final int cellSize;
  final double pixelsPerMeter;

  void dispose() {
    hullSheet.dispose();
    sailSheet.dispose();
    shadowSheet.dispose();
  }
}

class BoatAtlasCollection {
  new({required this.atlases, required this.bakeMillis, this.sailProgram});

  final Map<BoatArchetypeId, BakedBoatAtlas> atlases;
  final int bakeMillis;
  final ui.FragmentProgram? sailProgram;

  int get totalSpriteCount =>
      atlases.length * BakedBoatAtlas.headingsCount * 3; // hull + sail + shadow

  void dispose() {
    for (final a in atlases.values) {
      a.dispose();
    }
  }
}

class BoatAtlasBaker {
  static Future<BoatAtlasCollection> bakeAll() async {
    final sw = Stopwatch()..start();
    ui.FragmentProgram? sailProgram;
    try {
      sailProgram = await ui.FragmentProgram.fromAsset(
        'shaders/sail_cloth.frag',
      );
    } on Exception {
      sailProgram = null;
    }

    final map = <BoatArchetypeId, BakedBoatAtlas>{};
    for (final arch in BoatArchetype.all) {
      map[arch.id] = await _bakeArchetype(arch);
    }
    sw.stop();
    return BoatAtlasCollection(
      atlases: map,
      bakeMillis: sw.elapsedMilliseconds,
      sailProgram: sailProgram,
    );
  }

  static Future<BakedBoatAtlas> _bakeArchetype(BoatArchetype arch) async {
    const cellSize = 144;
    const cols = BakedBoatAtlas.gridCols;
    const sheetPx = cellSize * cols; // 1152 x 1152

    // Choose pixelsPerMeter so longest ship & tall sail fit inside 144px cell
    final maxSpan = math.max(arch.lengthMeters * 1.35, 16);
    final ppm = (cellSize * 0.72) / maxSpan;

    final hullRec = ui.PictureRecorder();
    final sailRec = ui.PictureRecorder();
    final shadowRec = ui.PictureRecorder();

    final hullCanvas = Canvas(hullRec);
    final sailCanvas = Canvas(sailRec);
    final shadowCanvas = Canvas(shadowRec);

    for (var i = 0; i < BakedBoatAtlas.headingsCount; i++) {
      final col = i % cols;
      final row = i ~/ cols;
      final heading = (i / BakedBoatAtlas.headingsCount) * math.pi * 2.0;

      // Anchor hull waterline slightly low in cell so masts stay inside bounds
      final anchor = Offset(
        col * cellSize + cellSize * 0.5,
        row * cellSize + cellSize * 0.68,
      );

      // 1. Hull sheet (18 stacked slices, deck, crew, cabin/gunwales)
      BoatSlicePainter.paintShipStack(
        canvas: hullCanvas,
        center: anchor,
        archetype: arch,
        headingRad: heading,
        pixelsPerMeter: ppm,
        showSails: false,
      );

      // 2. Neutral sail sheet (ready for runtime shader wind + tint)
      BoatSlicePainter.paintShipStack(
        canvas: sailCanvas,
        center: anchor,
        archetype: arch,
        headingRad: heading,
        pixelsPerMeter: ppm,
        showHull: false,
        neutralSailsForAtlas: true,
      );

      // 3. Soft oblique water shadow silhouette skewed toward SW
      shadowCanvas
        ..save()
        ..translate(anchor.dx - 4.0, anchor.dy + 5.0)
        ..scale(1.04, 0.92)
        ..translate(-anchor.dx, -anchor.dy);
      BoatSlicePainter.paintShipStack(
        canvas: shadowCanvas,
        center: anchor,
        archetype: arch,
        headingRad: heading,
        pixelsPerMeter: ppm,
        neutralSailsForAtlas: true,
      );
      shadowCanvas.restore();
    }

    final hullPic = hullRec.endRecording();
    final sailPic = sailRec.endRecording();
    final shadowPic = shadowRec.endRecording();

    final hullImg = await hullPic.toImage(sheetPx, sheetPx);
    final sailImg = await sailPic.toImage(sheetPx, sheetPx);
    final shadowImg = await shadowPic.toImage(sheetPx, sheetPx);

    hullPic.dispose();
    sailPic.dispose();
    shadowPic.dispose();

    return BakedBoatAtlas(
      archetype: arch,
      hullSheet: hullImg,
      sailSheet: sailImg,
      shadowSheet: shadowImg,
      cellSize: cellSize,
      pixelsPerMeter: ppm,
    );
  }

  static void drawBakedBoat({
    required Canvas canvas,
    required BakedBoatAtlas atlas,
    required Offset waterScreenPos,
    required double relativeHeadingRad,
    required double cameraZoom,
    required double animTime,
    required Color sailTint,
    ui.FragmentProgram? sailProgram,
    double bobMeters = 0.0,
    bool useWindShader = true,
  }) {
    final norm =
        ((relativeHeadingRad % (math.pi * 2)) + math.pi * 2) % (math.pi * 2);
    final headingIndex =
        ((norm / (math.pi * 2)) * BakedBoatAtlas.headingsCount).round() %
        BakedBoatAtlas.headingsCount;

    final col = headingIndex % BakedBoatAtlas.gridCols;
    final row = headingIndex ~/ BakedBoatAtlas.gridCols;
    final cs = atlas.cellSize.toDouble();
    final src = Rect.fromLTWH(col * cs, row * cs, cs, cs);

    final scale = cameraZoom / atlas.pixelsPerMeter;
    final dstSize = cs * scale;
    final bobPx = bobMeters * cameraZoom * BoatSlicePainter.heightScale;

    final dstLeft = waterScreenPos.dx - dstSize * 0.5;
    final dstTop = waterScreenPos.dy - dstSize * 0.68 - bobPx;
    final dst = Rect.fromLTWH(dstLeft, dstTop, dstSize, dstSize);

    // 1. Elliptical broken ink wake ripples around hull
    final wakeW = atlas.archetype.lengthMeters * 0.60 * cameraZoom;
    final wakeH =
        atlas.archetype.beamMeters *
        0.72 *
        cameraZoom *
        BoatSlicePainter.pitchRatio;
    final wakePaint = Paint()
      ..color = const Color(0x55364652)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas
      ..save()
      ..translate(waterScreenPos.dx, waterScreenPos.dy)
      ..rotate(relativeHeadingRad)
      ..drawArc(
        Rect.fromCenter(
          center: Offset.zero,
          width: wakeW * 2,
          height: wakeH * 2,
        ),
        0.2,
        2.3,
        false,
        wakePaint,
      )
      ..drawArc(
        Rect.fromCenter(
          center: Offset.zero,
          width: wakeW * 2.25,
          height: wakeH * 2.35,
        ),
        3.4,
        2.1,
        false,
        wakePaint,
      )
      ..restore();

    // 2. Water shadow sprite (tinted flat cool slate)
    final shadowDst = dst.shift(Offset(-3.0 * scale, 3.5 * scale));
    final shadowPaint = Paint()
      ..colorFilter = const ColorFilter.mode(Color(0x46233240), BlendMode.srcIn)
      ..filterQuality = FilterQuality.medium;
    canvas.drawImageRect(atlas.shadowSheet, src, shadowDst, shadowPaint);

    // 3. Hull sprite
    final hullPaint = Paint()..filterQuality = FilterQuality.medium;
    canvas.drawImageRect(atlas.hullSheet, src, dst, hullPaint);

    // 4. Neutral sail sprite -> bent & tinted by sail_cloth.frag or fallback
    if (atlas.archetype.mastCount > 0) {
      if (useWindShader && sailProgram != null) {
        final shader = sailProgram.fragmentShader();
        final sheetDim = (atlas.cellSize * BakedBoatAtlas.gridCols).toDouble();
        shader
          ..setFloat(0, dst.left)
          ..setFloat(1, dst.top)
          ..setFloat(2, dst.width)
          ..setFloat(3, dst.height)
          ..setFloat(4, (col * cs) / sheetDim)
          ..setFloat(5, (row * cs) / sheetDim)
          ..setFloat(6, cs / sheetDim)
          ..setFloat(7, cs / sheetDim)
          ..setFloat(8, animTime)
          ..setFloat(9, 1)
          ..setFloat(10, norm)
          ..setFloat(11, sailTint.r)
          ..setFloat(12, sailTint.g)
          ..setFloat(13, sailTint.b)
          ..setFloat(14, sailTint.a)
          ..setImageSampler(0, atlas.sailSheet);
        canvas.drawRect(dst, Paint()..shader = shader);
      } else {
        final tintPaint = Paint()
          ..colorFilter = ColorFilter.mode(sailTint, BlendMode.modulate)
          ..filterQuality = FilterQuality.medium;
        canvas.drawImageRect(atlas.sailSheet, src, dst, tintPaint);
      }
    }
  }
}
