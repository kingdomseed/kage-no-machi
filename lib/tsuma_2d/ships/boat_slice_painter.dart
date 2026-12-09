import 'dart:math' as math;

import 'package:kage_no_machi/tsuma_2d/render/cartographic_base_baker.dart';
import 'package:kage_no_machi/tsuma_2d/ships/boat_archetypes.dart';
import 'package:material_ui/material_ui.dart';

class BoatSlicePainter {
  static const int totalSlices = 18;
  static const int deckSliceIndex = 12; // slice #13 (1-based)
  static const double pitchRatio = 0.62;
  static const double heightScale = 0.78;

  static Offset _projectLocal(
    Offset center,
    double lx,
    double ly,
    double lz,
    double cosH,
    double sinH,
    double scale,
  ) {
    final rx = lx * cosH - lz * sinH;
    final rz = lx * sinH + lz * cosH;
    return Offset(
      center.dx + rx * scale,
      center.dy + rz * scale * pitchRatio - ly * scale * heightScale,
    );
  }

  static List<Offset> _hullOutline(double length, double beam) {
    final halfL = length * 0.5;
    final halfB = beam * 0.5;
    // Teardrop transom stern (-halfL) to pointed bow (+halfL)
    return [
      Offset(-halfL * 0.94, -halfB * 0.58),
      Offset(-halfL * 0.55, -halfB * 0.92),
      Offset(0, -halfB),
      Offset(halfL * 0.50, -halfB * 0.78),
      Offset(halfL, 0),
      Offset(halfL * 0.50, halfB * 0.78),
      Offset(0, halfB),
      Offset(-halfL * 0.55, halfB * 0.92),
      Offset(-halfL * 0.94, halfB * 0.58),
    ];
  }

  static Path _projectPolygon(
    Offset center,
    List<Offset> localPts,
    double y,
    double cosH,
    double sinH,
    double scale,
  ) {
    final path = Path();
    for (var i = 0; i < localPts.length; i++) {
      final p = _projectLocal(
        center,
        localPts[i].dx,
        y,
        localPts[i].dy,
        cosH,
        sinH,
        scale,
      );
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    return path..close();
  }

  static void paintShipStack({
    required Canvas canvas,
    required Offset center,
    required BoatArchetype archetype,
    required double headingRad,
    required double pixelsPerMeter,
    double sliceSpread = 1.0,
    bool showHull = true,
    bool showSails = true,
    bool showAnnotations = false,
    bool neutralSailsForAtlas = false,
    double windPhase = 0.0,
    Color? sailColorOverride,
  }) {
    final cosH = math.cos(headingRad);
    final sinH = math.sin(headingRad);
    final len = archetype.lengthMeters;
    final beam = archetype.beamMeters;
    final sliceStep = (archetype.hullHeightMeters / totalSlices) * sliceSpread;
    final inkWidth = (0.14 * pixelsPerMeter).clamp(0.85, 1.8);
    final inkPaint = Paint()
      ..color = CartographicPalette.inkDark
      ..style = PaintingStyle.stroke
      ..strokeWidth = inkWidth
      ..strokeJoin = StrokeJoin.round;

    if (showHull) {
      // Slices 1..13 form the solid tapering timber hull up to the deck.
      for (var i = 0; i <= deckSliceIndex; i++) {
        final t = i / deckSliceIndex;
        final widthFactor = 0.72 + 0.28 * math.pow(t, 0.7);
        final lengthFactor = 0.84 + 0.16 * math.pow(t, 0.7);
        final y = i * sliceStep;
        final pts = _hullOutline(len * lengthFactor, beam * widthFactor);
        final path = _projectPolygon(
          center,
          pts,
          y,
          cosH,
          sinH,
          pixelsPerMeter,
        );

        Color fillColor;
        if (i == 0) {
          fillColor = const Color(0xFF362820);
        } else if (i == deckSliceIndex) {
          fillColor = archetype.deckColor;
        } else {
          fillColor = Color.lerp(
            archetype.hullBaseColor,
            archetype.hullLightColor,
            i.isEven ? 0.22 : 0.68,
          )!;
        }

        canvas
          ..drawPath(path, Paint()..color = fillColor)
          ..drawPath(
            path,
            Paint()
              ..color = i == deckSliceIndex
                  ? CartographicPalette.inkDark
                  : const Color(0x8824201C)
              ..style = PaintingStyle.stroke
              ..strokeWidth = i == deckSliceIndex ? inkWidth : inkWidth * 0.75,
          );
      }

      // Deck planks, cargo hatch grate, and crew sprites on slice #13
      final deckY = deckSliceIndex * sliceStep;
      final plankPaint = Paint()
        ..color = const Color(0x552E2219)
        ..strokeWidth = math.max(0.6, inkWidth * 0.6);
      for (final zFrac in const [-0.55, -0.28, 0.0, 0.28, 0.55]) {
        final p0 = _projectLocal(
          center,
          -len * 0.38,
          deckY,
          beam * 0.36 * zFrac,
          cosH,
          sinH,
          pixelsPerMeter,
        );
        final p1 = _projectLocal(
          center,
          len * 0.38,
          deckY,
          beam * 0.36 * zFrac,
          cosH,
          sinH,
          pixelsPerMeter,
        );
        canvas.drawLine(p0, p1, plankPaint);
      }

      // Dark cargo hatch grate near forward-center deck
      final hatchPts = [
        Offset(len * 0.04, -beam * 0.20),
        Offset(len * 0.20, -beam * 0.20),
        Offset(len * 0.20, beam * 0.20),
        Offset(len * 0.04, beam * 0.20),
      ];
      final hatchPath = _projectPolygon(
        center,
        hatchPts,
        deckY + 0.02,
        cosH,
        sinH,
        pixelsPerMeter,
      );
      canvas
        ..drawPath(hatchPath, Paint()..color = const Color(0xFF282624))
        ..drawPath(hatchPath, inkPaint..strokeWidth = inkWidth * 0.7);

      // Hand-inked 2D crew sprites standing on deck
      for (var c = 0; c < archetype.crewCount; c++) {
        final cx = -len * 0.34 + c * (len * 0.21);
        final cz = (c.isEven ? -1 : 1) * beam * 0.16;
        final foot = _projectLocal(
          center,
          cx,
          deckY,
          cz,
          cosH,
          sinH,
          pixelsPerMeter,
        );
        final head = _projectLocal(
          center,
          cx,
          deckY + 1.55,
          cz,
          cosH,
          sinH,
          pixelsPerMeter,
        );
        final bodyPaint = Paint()
          ..color = c == 0 ? const Color(0xFF3E5673) : const Color(0xFF6B5342)
          ..strokeWidth = math.max(1.8, 0.42 * pixelsPerMeter)
          ..strokeCap = StrokeCap.round;
        canvas
          ..drawLine(foot, Offset(head.dx, head.dy + 1.5), bodyPaint)
          ..drawCircle(
            head,
            math.max(1.2, 0.28 * pixelsPerMeter),
            Paint()..color = const Color(0xFFD8BE9E),
          )
          ..drawCircle(
            head,
            math.max(1.2, 0.28 * pixelsPerMeter),
            inkPaint..strokeWidth = math.max(0.6, inkWidth * 0.6),
          );
      }

      if (archetype.hasCabin) {
        // Yakatabune enclosed cream-plaster cabin + Crane blue-slate roof
        for (var i = deckSliceIndex + 1; i < totalSlices; i++) {
          final y = i * sliceStep;
          final isRoof = i >= totalSlices - 2;
          final cabLen = len * (isRoof ? 0.56 : 0.50);
          final cabBeam = beam * (isRoof ? 0.88 : 0.74);
          final pts = [
            Offset(-cabLen * 0.5, -cabBeam * 0.5),
            Offset(cabLen * 0.5, -cabBeam * 0.5),
            Offset(cabLen * 0.5, cabBeam * 0.5),
            Offset(-cabLen * 0.5, cabBeam * 0.5),
          ];
          final p = _projectPolygon(center, pts, y, cosH, sinH, pixelsPerMeter);
          canvas
            ..drawPath(
              p,
              Paint()
                ..color = isRoof
                    ? (i == totalSlices - 1
                          ? CartographicPalette.craneSlateLit
                          : CartographicPalette.craneSlateShade)
                    : CartographicPalette.plasterLit,
            )
            ..drawPath(p, inkPaint..strokeWidth = inkWidth * 0.8);
        }
      } else {
        // Slices 14..18 form hollow gunwale/bulwark railing rings + broadsides
        for (var i = deckSliceIndex + 1; i < totalSlices; i++) {
          final y = i * sliceStep;
          final pts = _hullOutline(len * 1.01, beam * 1.01);
          final ring = _projectPolygon(
            center,
            pts,
            y,
            cosH,
            sinH,
            pixelsPerMeter,
          );
          canvas.drawPath(
            ring,
            Paint()
              ..color = i == totalSlices - 1
                  ? CartographicPalette.inkDark
                  : const Color(0xAA4D3B30)
              ..style = PaintingStyle.stroke
              ..strokeWidth = i == totalSlices - 1
                  ? inkWidth * 1.15
                  : inkWidth * 0.85,
          );
        }

        // Broadside cannon barrels & bowsprit spar
        if (archetype.lengthMeters >= 11.0) {
          final portCount = archetype.lengthMeters >= 15.0 ? 5 : 4;
          final railY = (deckSliceIndex + 1.5) * sliceStep;
          for (var p = 0; p < portCount; p++) {
            final cx = -len * 0.28 + p * (len * 0.56 / (portCount - 1));
            for (final side in const [-1.0, 1.0]) {
              final port = _projectLocal(
                center,
                cx,
                railY,
                side * beam * 0.49,
                cosH,
                sinH,
                pixelsPerMeter,
              );
              canvas.drawCircle(
                port,
                math.max(1.1, 0.22 * pixelsPerMeter),
                Paint()..color = const Color(0xFF282725),
              );
            }
          }
        }
      }

      // Bowsprit spar protruding ahead of stem
      final stemBase = _projectLocal(
        center,
        len * 0.46,
        (deckSliceIndex + 2) * sliceStep,
        0,
        cosH,
        sinH,
        pixelsPerMeter,
      );
      final bowspritTip = _projectLocal(
        center,
        len * 0.68,
        (deckSliceIndex + 4) * sliceStep,
        0,
        cosH,
        sinH,
        pixelsPerMeter,
      );
      canvas.drawLine(
        stemBase,
        bowspritTip,
        Paint()
          ..color = const Color(0xFF5D4638)
          ..strokeWidth = math.max(1.5, 0.30 * pixelsPerMeter)
          ..strokeCap = StrokeCap.round,
      );
    }

    if (showSails && archetype.mastCount > 0) {
      final sailTint = neutralSailsForAtlas
          ? const Color(0xFFEAE6DC)
          : (sailColorOverride ?? archetype.defaultSailTint);
      final baseDeckY = deckSliceIndex * sliceStep;
      final mastPositions = switch (archetype.mastCount) {
        1 => [0.04 * len],
        2 => [-0.18 * len, 0.22 * len],
        _ => [-0.26 * len, 0.04 * len, 0.28 * len],
      };

      // Sort masts back-to-front by projected depth so near sails occlude far
      final mastIndices = List<int>.generate(mastPositions.length, (i) => i)
        ..sort((a, b) {
          final rza = mastPositions[a] * sinH;
          final rzb = mastPositions[b] * sinH;
          return rzb.compareTo(rza);
        });

      for (final idx in mastIndices) {
        final mx = mastPositions[idx];
        final isMain = idx == (mastPositions.length ~/ 2);
        final mastH = archetype.sailHeightMeters * (isMain ? 1.0 : 0.86);
        final sailW =
            beam * 0.92 * archetype.sailChordFactor * (isMain ? 1.0 : 0.84);

        final mastFoot = _projectLocal(
          center,
          mx,
          baseDeckY,
          0,
          cosH,
          sinH,
          pixelsPerMeter,
        );
        final mastTop = _projectLocal(
          center,
          mx,
          baseDeckY + mastH,
          0,
          cosH,
          sinH,
          pixelsPerMeter,
        );

        // Standing rigging stays
        final stayPaint = Paint()
          ..color = const Color(0x9935322F)
          ..strokeWidth = math.max(0.6, inkWidth * 0.55);
        for (final side in const [-1.0, 1.0]) {
          final shroudAnchor = _projectLocal(
            center,
            mx - len * 0.06,
            baseDeckY + 0.4,
            side * beam * 0.44,
            cosH,
            sinH,
            pixelsPerMeter,
          );
          canvas.drawLine(mastTop, shroudAnchor, stayPaint);
        }

        // Timber mast
        canvas.drawLine(
          mastFoot,
          mastTop,
          Paint()
            ..color = const Color(0xFF5A4434)
            ..strokeWidth = math.max(1.6, 0.32 * pixelsPerMeter)
            ..strokeCap = StrokeCap.round,
        );

        // Two tiers of lofted hand-drawn square sails (course + topsail)
        final tiers = <(double, double, double)>[
          (0.22, 0.56, 1.0),
          (0.60, 0.92, 0.80),
        ];
        for (final tier in tiers) {
          final yLow = baseDeckY + mastH * tier.$1;
          final yHigh = baseDeckY + mastH * tier.$2;
          final halfSpan = sailW * tier.$3;
          final windOffset =
              math.sin(windPhase * 2.8 + mx) * 0.18 + archetype.sailBelly;
          final bellyX = mx + windOffset * halfSpan * 0.52;

          final yardLeft = _projectLocal(
            center,
            mx,
            yHigh,
            -halfSpan,
            cosH,
            sinH,
            pixelsPerMeter,
          );
          final yardRight = _projectLocal(
            center,
            mx,
            yHigh,
            halfSpan,
            cosH,
            sinH,
            pixelsPerMeter,
          );
          final footLeft = _projectLocal(
            center,
            mx + 0.15,
            yLow,
            -halfSpan * 0.94,
            cosH,
            sinH,
            pixelsPerMeter,
          );
          final footRight = _projectLocal(
            center,
            mx + 0.15,
            yLow,
            halfSpan * 0.94,
            cosH,
            sinH,
            pixelsPerMeter,
          );
          final midLeft = _projectLocal(
            center,
            bellyX,
            (yLow + yHigh) * 0.5,
            -halfSpan * 0.98,
            cosH,
            sinH,
            pixelsPerMeter,
          );
          final midRight = _projectLocal(
            center,
            bellyX,
            (yLow + yHigh) * 0.5,
            halfSpan * 0.98,
            cosH,
            sinH,
            pixelsPerMeter,
          );

          final sailPath = Path()
            ..moveTo(yardLeft.dx, yardLeft.dy)
            ..lineTo(yardRight.dx, yardRight.dy)
            ..quadraticBezierTo(
              midRight.dx,
              midRight.dy,
              footRight.dx,
              footRight.dy,
            )
            ..lineTo(footLeft.dx, footLeft.dy)
            ..quadraticBezierTo(
              midLeft.dx,
              midLeft.dy,
              yardLeft.dx,
              yardLeft.dy,
            )
            ..close();

          // Cel-shaded sail base + subtle shaded side fold
          final seamMidTop = Offset.lerp(yardLeft, yardRight, 0.5)!;
          final seamMidBot = Offset.lerp(footLeft, footRight, 0.5)!;
          final seamCtrl = Offset.lerp(midLeft, midRight, 0.5)!;

          // Subtle vertical cloth seam stitching + yardarm timber bar
          final seamPath = Path()
            ..moveTo(seamMidTop.dx, seamMidTop.dy)
            ..quadraticBezierTo(
              seamCtrl.dx,
              seamCtrl.dy,
              seamMidBot.dx,
              seamMidBot.dy,
            );
          canvas
            ..drawPath(sailPath, Paint()..color = sailTint)
            ..drawPath(
              seamPath,
              Paint()
                ..color = const Color(0x6622201E)
                ..style = PaintingStyle.stroke
                ..strokeWidth = math.max(0.6, inkWidth * 0.65),
            )
            ..drawPath(sailPath, inkPaint..strokeWidth = inkWidth * 0.9)
            ..drawLine(
              yardLeft,
              yardRight,
              Paint()
                ..color = const Color(0xFF4F3B2D)
                ..strokeWidth = math.max(1.4, 0.24 * pixelsPerMeter)
                ..strokeCap = StrokeCap.round,
            );
        }
      }

      // Aft spanker sail on multi-mast ships
      if (archetype.mastCount >= 2) {
        final aftX = mastPositions.first;
        final boomTop = _projectLocal(
          center,
          aftX - len * 0.16,
          baseDeckY + archetype.sailHeightMeters * 0.72,
          0,
          cosH,
          sinH,
          pixelsPerMeter,
        );
        final mastHi = _projectLocal(
          center,
          aftX,
          baseDeckY + archetype.sailHeightMeters * 0.64,
          0,
          cosH,
          sinH,
          pixelsPerMeter,
        );
        final mastLo = _projectLocal(
          center,
          aftX,
          baseDeckY + 0.8,
          0,
          cosH,
          sinH,
          pixelsPerMeter,
        );
        final boomEnd = _projectLocal(
          center,
          aftX - len * 0.22,
          baseDeckY + 1.1,
          0,
          cosH,
          sinH,
          pixelsPerMeter,
        );
        final spanker = Path()
          ..moveTo(mastHi.dx, mastHi.dy)
          ..lineTo(boomTop.dx, boomTop.dy)
          ..lineTo(boomEnd.dx, boomEnd.dy)
          ..lineTo(mastLo.dx, mastLo.dy)
          ..close();
        canvas
          ..drawPath(spanker, Paint()..color = sailTint)
          ..drawPath(spanker, inkPaint..strokeWidth = inkWidth * 0.9);
      }

      // Small spritsail on bowsprit when enabled
      if (archetype.hasBowspritSail) {
        final spritBase = _projectLocal(
          center,
          len * 0.62,
          baseDeckY + 1.2,
          0,
          cosH,
          sinH,
          pixelsPerMeter,
        );
        final spritL = _projectLocal(
          center,
          len * 0.64,
          baseDeckY + 1.2,
          -beam * 0.28,
          cosH,
          sinH,
          pixelsPerMeter,
        );
        final spritR = _projectLocal(
          center,
          len * 0.64,
          baseDeckY + 1.2,
          beam * 0.28,
          cosH,
          sinH,
          pixelsPerMeter,
        );
        final spritBot = _projectLocal(
          center,
          len * 0.66,
          baseDeckY + 0.1,
          0,
          cosH,
          sinH,
          pixelsPerMeter,
        );
        final spritPath = Path()
          ..moveTo(spritL.dx, spritL.dy)
          ..lineTo(spritR.dx, spritR.dy)
          ..lineTo(spritBot.dx, spritBot.dy)
          ..close();
        canvas
          ..drawPath(spritPath, Paint()..color = sailTint)
          ..drawPath(spritPath, inkPaint..strokeWidth = inkWidth * 0.8)
          ..drawLine(
            spritBase,
            spritL,
            Paint()..color = CartographicPalette.inkDark,
          );
      }
    }

    if (showAnnotations) {
      _paintSliceAnnotations(
        canvas,
        center,
        archetype,
        pixelsPerMeter,
        sliceStep,
      );
    }
  }

  static void _paintSliceAnnotations(
    Canvas canvas,
    Offset center,
    BoatArchetype archetype,
    double pixelsPerMeter,
    double sliceStep,
  ) {
    final len = archetype.lengthMeters;
    final beam = archetype.beamMeters;

    // "the one drawing" flat top-down hull callout box above stacked ship
    final boxCenter = Offset(
      center.dx,
      center.dy -
          (totalSlices * sliceStep + archetype.sailHeightMeters + 4.2) *
              pixelsPerMeter *
              heightScale,
    );
    final boxW = len * pixelsPerMeter * 1.15;
    final boxH = beam * pixelsPerMeter * 1.45;
    final frameRect = Rect.fromCenter(
      center: boxCenter,
      width: boxW,
      height: boxH,
    );
    canvas
      ..drawRect(frameRect, Paint()..color = const Color(0xFFEBE5D5))
      ..drawRect(
        frameRect,
        Paint()
          ..color = CartographicPalette.inkDark
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );

    final topHullPts = _hullOutline(len * 0.92, beam * 0.92);
    final topHull = Path();
    for (var i = 0; i < topHullPts.length; i++) {
      final p = Offset(
        boxCenter.dx + topHullPts[i].dx * pixelsPerMeter,
        boxCenter.dy + topHullPts[i].dy * pixelsPerMeter,
      );
      if (i == 0) {
        topHull.moveTo(p.dx, p.dy);
      } else {
        topHull.lineTo(p.dx, p.dy);
      }
    }
    topHull.close();
    canvas
      ..drawPath(topHull, Paint()..color = archetype.hullBaseColor)
      ..drawPath(
        topHull,
        Paint()
          ..color = CartographicPalette.inkDark
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1,
      );

    _drawCalloutText(
      canvas,
      'the one drawing',
      Offset(boxCenter.dx, frameRect.top - 14),
      italic: true,
    );

    // Numbered slice ticks (1, 3, 5, 7, 9, 11, 13, 15, 17, 18) on right side
    final tickX = center.dx + len * 0.56 * pixelsPerMeter;
    const labeled = {0, 2, 4, 6, 8, 10, 12, 14, 16, 17};
    final tickPaint = Paint()
      ..color = CartographicPalette.inkDark
      ..strokeWidth = 1.0;
    for (final idx in labeled) {
      final sy = center.dy - idx * sliceStep * pixelsPerMeter * heightScale;
      canvas.drawLine(Offset(tickX, sy), Offset(tickX + 18, sy), tickPaint);
      _drawCalloutText(
        canvas,
        '${idx + 1}',
        Offset(tickX + 26, sy),
        alignLeft: true,
      );
    }
    final topLabelY =
        center.dy -
        (totalSlices * sliceStep + 1.8) * pixelsPerMeter * heightScale;
    _drawCalloutText(
      canvas,
      '18 slices',
      Offset(tickX + 22, topLabelY),
      italic: true,
      alignLeft: true,
    );
  }

  static void _drawCalloutText(
    Canvas canvas,
    String text,
    Offset pos, {
    bool italic = false,
    bool alignLeft = false,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: CartographicPalette.inkDark,
          fontSize: 12.5,
          fontFamily: 'Georgia',
          fontStyle: italic ? FontStyle.italic : FontStyle.normal,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final dx = alignLeft ? pos.dx : pos.dx - tp.width * 0.5;
    tp.paint(canvas, Offset(dx, pos.dy - tp.height * 0.5));
  }
}
