import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:kage_no_machi/tsuma_2d/data/tsuma_map_data.dart';
import 'package:kage_no_machi/tsuma_2d/render/tsuma_2d_camera.dart';
import 'package:material_ui/material_ui.dart';

typedef CartoPt = ({double x, double z});

class CartographicAssets {
  new({
    required this.baseMapImage,
    required this.hatchTileImage,
    required this.hatchShader,
    required this.shorelineContours,
    required this.innerRippleContours,
    required this.outerRippleContours,
    required this.bakeMillis,
    this.pineSprite,
    this.blossomSprite,
    this.willowSprite,
    this.cragSprite,
  });

  final ui.Image baseMapImage;
  final ui.Image hatchTileImage;
  final ui.ImageShader hatchShader;
  final List<List<CartoPt>> shorelineContours;
  final List<List<CartoPt>> innerRippleContours;
  final List<List<CartoPt>> outerRippleContours;
  final int bakeMillis;
  final ui.Image? pineSprite;
  final ui.Image? blossomSprite;
  final ui.Image? willowSprite;
  final ui.Image? cragSprite;

  void dispose() {
    baseMapImage.dispose();
    hatchTileImage.dispose();
    hatchShader.dispose();
    pineSprite?.dispose();
    blossomSprite?.dispose();
    willowSprite?.dispose();
    cragSprite?.dispose();
  }
}

abstract final class CartographicPalette {
  static const Color landParchment = Color(0xFFDFD7BF);
  static const Color townFloor = Color(0xFFD5CCB2);
  static const Color plazaStone = Color(0xFFCEC4A8);
  static const Color coastOliveFringe = Color(0xFFC2CBA5);
  static const Color waterBase = Color(0xFF91AEB9);
  static const Color waterDeep = Color(0xFF7596A6);
  static const Color waterShoreShadow = Color(0xFF889AA7);
  static const Color inkDark = Color(0xFF242320);
  static const Color inkSoft = Color(0xFF474E54);
  static const Color rhumbLine = Color(0x52252D34);
  static const Color waterLabel = Color(0x4E243440);
  static const Color plasterLit = Color(0xFFF0ECE0);
  static const Color plasterShade = Color(0xFFCEC6B4);
  static const Color craneSlateLit = Color(0xFF4E6882);
  static const Color craneSlateShade = Color(0xFF32475D);
  static const Color crimsonLit = Color(0xFF94363A);
  static const Color crimsonShade = Color(0xFF682024);
  static const Color plumLit = Color(0xFF743B4B);
  static const Color plumShade = Color(0xFF512432);
  static const Color cedarRoofLit = Color(0xFF8C7960);
  static const Color cedarRoofShade = Color(0xFF695842);
  static const Color goldOrb = Color(0xFFD7AA48);
  static const Color goldOrbShade = Color(0xFFA87D29);
  static const Color vermilionTorii = Color(0xFFB53B2B);
  static const Color slateTorii = Color(0xFF3E4F61);
  static const Color pierTimber = Color(0xFF5D4C3C);
  static const Color pierTimberShade = Color(0xFF42352A);
  static const Color quayStone = Color(0xFFA9A08C);
  static const Color quayStoneShade = Color(0xFF847C6A);
}

class CartographicBaseBaker {
  static const double bakeMinX = -1040;
  static const double bakeMaxX = 1040;
  static const double bakeMinZ = -760;
  static const double bakeMaxZ = 940;
  static const int bakeWidth = 2200;
  static const int bakeHeight = 1740;

  static const double _poolU = 0.890;
  static const double _poolV = 0.594;
  static const double _poolYaw = -0.06;
  static const double _poolHalfW = 14.5;
  static const double _poolHalfH = 12.5;
  static const double _poolCopingPad = 2.2;

  static const double _zenU = 0.876;
  static const double _zenV = 0.664;
  static const double _zenYaw = -0.06;
  static const double _zenHalfW = 29;
  static const double _zenHalfH = 23;
  static const double _zenCurbPad = 2;

  static Future<CartographicAssets> bakeAll() async {
    final sw = Stopwatch()..start();
    final baseFuture = _bakeBaseMap();
    final hatchFuture = _bakeHatchTile();

    final grid = _sampleWaterGrid(3.4);
    final shorelineContours = _extractContoursFromGrid(grid, 0);
    final innerRippleContours = _extractContoursFromGrid(grid, -2.5);
    final outerRippleContours = _extractContoursFromGrid(grid, -5.6);

    final baseImage = await baseFuture;
    final hatchImage = await hatchFuture;
    final hatchShader = ui.ImageShader(
      hatchImage,
      ui.TileMode.repeated,
      ui.TileMode.repeated,
      Float64List.fromList(Matrix4.identity().storage),
    );
    sw.stop();
    return CartographicAssets(
      baseMapImage: baseImage,
      hatchTileImage: hatchImage,
      hatchShader: hatchShader,
      shorelineContours: shorelineContours,
      innerRippleContours: innerRippleContours,
      outerRippleContours: outerRippleContours,
      bakeMillis: sw.elapsedMilliseconds,
    );
  }

  static double _hash(int x, int y) {
    var n = x * 374761393 + y * 668265263;
    n = (n ^ (n >> 13)) * 1274126177;
    return ((n ^ (n >> 16)) & 0x7fffffff) / 2147483647.0;
  }

  static double _smoothNoise(double x, double y) {
    final ix = x.floor();
    final iy = y.floor();
    final fx = x - ix;
    final fy = y - iy;
    final ux = fx * fx * (3.0 - 2.0 * fx);
    final uy = fy * fy * (3.0 - 2.0 * fy);
    final a = _hash(ix, iy);
    final b = _hash(ix + 1, iy);
    final c = _hash(ix, iy + 1);
    final d = _hash(ix + 1, iy + 1);
    return a + (b - a) * ux + ((c + (d - c) * ux) - (a + (b - a) * ux)) * uy;
  }

  static double _fbm(double x, double y) {
    return _smoothNoise(x, y) * 0.6 +
        _smoothNoise(x * 2.13, y * 2.13) * 0.28 +
        _smoothNoise(x * 4.41, y * 4.41) * 0.12;
  }

  static int _lerpByte(int a, int b, double t) =>
      (a + (b - a) * t.clamp(0.0, 1.0)).round().clamp(0, 255);

  static ({double lx, double lz}) _toLocalFrame(
    double x,
    double z,
    double u,
    double v,
    double yaw,
  ) {
    final cx = TsumaMapData.mapUToX(u);
    final cz = TsumaMapData.mapVToZ(v);
    final dx = x - cx;
    final dz = z - cz;
    final c = math.cos(yaw);
    final s = math.sin(yaw);
    return (lx: dx * c - dz * s, lz: dx * s + dz * c);
  }

  static Future<ui.Image> _bakeBaseMap() {
    final pixels = Uint8List(bakeWidth * bakeHeight * 4);
    const spanX = bakeMaxX - bakeMinX;
    const spanZ = bakeMaxZ - bakeMinZ;

    final shrineX = TsumaMapData.mapUToX(0.877);
    final shrineZ = TsumaMapData.mapVToZ(0.654);

    final arenaCenters = <(double, double, double, double)>[
      (TsumaMapData.mapUToX(0.761), TsumaMapData.mapVToZ(0.599), 25.0, 19.0),
      (TsumaMapData.mapUToX(0.763), TsumaMapData.mapVToZ(0.681), 16.0, 14.0),
      (TsumaMapData.mapUToX(0.816), TsumaMapData.mapVToZ(0.681), 14.0, 13.0),
    ];

    for (var py = 0; py < bakeHeight; py++) {
      final z = bakeMaxZ - (py + 0.5) / bakeHeight * spanZ;
      final rowOffset = py * bakeWidth * 4;
      for (var px = 0; px < bakeWidth; px++) {
        final x = bakeMinX + (px + 0.5) / bakeWidth * spanX;
        final idx = rowOffset + px * 4;

        final paperMottle = (_fbm(x * 0.042, z * 0.042) - 0.5) * 14.0;
        final fineTooth = (_hash(px, py) - 0.5) * 6.0;
        final grain = paperMottle + fineTooth;

        // 1. Check Academy East Reflecting Pool cutout first
        final lp = _toLocalFrame(x, z, _poolU, _poolV, _poolYaw);
        final poolDx = lp.lx.abs();
        final poolDz = lp.lz.abs();
        if (poolDx <= _poolHalfW && poolDz <= _poolHalfH) {
          pixels[idx] = 0;
          pixels[idx + 1] = 0;
          pixels[idx + 2] = 0;
          pixels[idx + 3] = 0;
          continue;
        }
        if (poolDx <= _poolHalfW + _poolCopingPad &&
            poolDz <= _poolHalfH + _poolCopingPad) {
          pixels[idx] = (214 + grain * 0.8).round().clamp(0, 255);
          pixels[idx + 1] = (208 + grain * 0.8).round().clamp(0, 255);
          pixels[idx + 2] = (192 + grain * 0.8).round().clamp(0, 255);
          pixels[idx + 3] = 255;
          continue;
        }

        final wf = TsumaMapData.sampleWaterField(x, z);
        final d = wf.signedDist;

        // 2. Live animated GLSL water shows cleanly through transparent pixels
        if (d < -0.55) {
          pixels[idx] = 0;
          pixels[idx + 1] = 0;
          pixels[idx + 2] = 0;
          pixels[idx + 3] = 0;
          continue;
        }

        // 3. Dry & shoreline land with rich biomes, roads, plazas & gardens
        final alpha = d <= 0.45
            ? ((d + 0.55) / 1.0 * 255.0).round().clamp(0, 255)
            : 255;

        final meadowMottle = _fbm(x * 0.017 + 7.2, z * 0.017 - 3.9);
        final mask = TsumaMapData.sampleRoadAndPlazaMask(x, z);

        // Sunlit parkland olive-sage meadow base blending into warm town earth
        var r = _lerpByte(196, 210, meadowMottle);
        var g = _lerpByte(204, 216, meadowMottle);
        var b = _lerpByte(166, 180, meadowMottle);

        final urbanMix = math.max(mask.roadFactor * 1.15, mask.stoneFactor);
        if (urbanMix > 0.02) {
          r = _lerpByte(r, 224, urbanMix);
          g = _lerpByte(g, 215, urbanMix);
          b = _lerpByte(b, 190, urbanMix);
        }

        // Paved / compacted road ribbon & warm sepia road-edge curbstones
        if (mask.roadFactor > 0.32 && mask.roadFactor < 0.56) {
          final curbW =
              (1.0 - ((mask.roadFactor - 0.44).abs() / 0.12).clamp(0.0, 1.0)) *
              0.42;
          r = _lerpByte(r, 198, curbW);
          g = _lerpByte(g, 186, curbW);
          b = _lerpByte(b, 160, curbW);
        } else if (mask.roadFactor >= 0.56) {
          final roadT = ((mask.roadFactor - 0.56) / 0.44).clamp(0.0, 1.0);
          r = _lerpByte(r, 232, roadT * 0.85);
          g = _lerpByte(g, 224, roadT * 0.85);
          b = _lerpByte(b, 200, roadT * 0.85);
        }

        // Flagstone plazas & courtyards
        if (mask.stoneFactor > 0.12) {
          final stoneT = ((mask.stoneFactor - 0.12) / 0.88).clamp(0.0, 1.0);
          r = _lerpByte(r, 215, stoneT * 0.78);
          g = _lerpByte(g, 207, stoneT * 0.78);
          b = _lerpByte(b, 183, stoneT * 0.78);
        }

        if (Amaterasu2dLayout.isInsideAmaterasuCourtyard(x, z)) {
          r = _lerpByte(r, 214, 0.78);
          g = _lerpByte(g, 206, 0.78);
          b = _lerpByte(b, 184, 0.78);
        }

        // Academy SE Raked White-Sand Zen Garden (aligned to quadrangle)
        final zl = _toLocalFrame(x, z, _zenU, _zenV, _zenYaw);
        final zenDx = zl.lx.abs();
        final zenDz = zl.lz.abs();
        if (zenDx <= _zenHalfW && zenDz <= _zenHalfH) {
          final ds = math.sqrt(
            (x - shrineX) * (x - shrineX) + (z - shrineZ) * (z - shrineZ),
          );
          final ringT = 1.0 - ((ds - 6.0) / 8.5).clamp(0.0, 1.0);
          final groove = math.sin(zl.lz * 1.45) * 3.6;
          final concentric = math.sin(ds * 1.65) * 4.4;
          final rake = groove * (1.0 - ringT) + concentric * ringT;
          r = (233 + rake).round().clamp(0, 255);
          g = (226 + rake).round().clamp(0, 255);
          b = (206 + rake).round().clamp(0, 255);
        } else if (zenDx <= _zenHalfW + _zenCurbPad &&
            zenDz <= _zenHalfH + _zenCurbPad) {
          r = 212;
          g = 205;
          b = 188;
        }

        // Academy courtyard sandy sparring arenas
        for (final ac in arenaCenters) {
          final adx = (x - ac.$1) / ac.$3;
          final adz = (z - ac.$2) / ac.$4;
          final ar = adx * adx + adz * adz;
          if (ar < 1.0) {
            final aw = (1.0 - ar).clamp(0.0, 1.0) * 0.72;
            r = _lerpByte(r, 229, aw);
            g = _lerpByte(g, 220, aw);
            b = _lerpByte(b, 193, aw);
          }
        }

        // Signature Captain Contraband olive-sage coastal moss fringe
        if (d < 4.4) {
          final coastT = 1.0 - ((d - 0.45) / 3.95).clamp(0.0, 1.0);
          final fringeW = coastT * coastT * 0.86;
          r = _lerpByte(r, 182, fringeW);
          g = _lerpByte(g, 197, fringeW);
          b = _lerpByte(b, 152, fringeW);
        }

        // Foothill elevation wash + gentle cartographic contour rings
        final elev = TsumaMapData.sampleElevation(x, z);
        if (elev > 7.5) {
          final hillT = ((elev - 7.5) / 48.0).clamp(0.0, 0.34);
          r = _lerpByte(r, 174, hillT);
          g = _lerpByte(g, 166, hillT);
          b = _lerpByte(b, 142, hillT);
          for (final ringH in const [12.0, 22.0, 34.0, 48.0]) {
            final rd = (elev - ringH).abs();
            if (rd < 0.7) {
              final rw = (1.0 - rd / 0.7) * 0.24;
              r = _lerpByte(r, 98, rw);
              g = _lerpByte(g, 92, rw);
              b = _lerpByte(b, 78, rw);
            }
          }
        }

        pixels[idx] = (r + grain).round().clamp(0, 255);
        pixels[idx + 1] = (g + grain * 0.95).round().clamp(0, 255);
        pixels[idx + 2] = (b + grain * 0.85).round().clamp(0, 255);
        pixels[idx + 3] = alpha;
      }
    }

    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      pixels,
      bakeWidth,
      bakeHeight,
      ui.PixelFormat.rgba8888,
      completer.complete,
    );
    return completer.future;
  }

  static ({int cols, int rows, double step, Float64List values})
  _sampleWaterGrid(double step) {
    final cols = ((bakeMaxX - bakeMinX) / step).ceil();
    final rows = ((bakeMaxZ - bakeMinZ) / step).ceil();
    final values = Float64List((cols + 1) * (rows + 1));
    for (var iz = 0; iz <= rows; iz++) {
      final z = bakeMinZ + iz * step;
      final rowOff = iz * (cols + 1);
      for (var ix = 0; ix <= cols; ix++) {
        final x = bakeMinX + ix * step;
        values[rowOff + ix] = TsumaMapData.sampleWaterField(x, z).signedDist;
      }
    }
    return (cols: cols, rows: rows, step: step, values: values);
  }

  static List<List<CartoPt>> _extractContoursFromGrid(
    ({int cols, int rows, double step, Float64List values}) grid,
    double iso,
  ) {
    final cols = grid.cols;
    final rows = grid.rows;
    final step = grid.step;
    final stride = cols + 1;
    final vals = grid.values;
    final vOffset = (rows + 2) * stride;

    final edgePts = <int, CartoPt>{};
    final adj = <int, List<int>>{};

    void addSeg(int ka, CartoPt pa, int kb, CartoPt pb) {
      if (ka == kb) return;
      edgePts
        ..putIfAbsent(ka, () => pa)
        ..putIfAbsent(kb, () => pb);
      (adj[ka] ??= <int>[]).add(kb);
      (adj[kb] ??= <int>[]).add(ka);
    }

    CartoPt interp(
      double ax,
      double az,
      double va,
      double bx,
      double bz,
      double vb,
    ) {
      final denom = vb - va;
      final t = denom.abs() < 1e-9 ? 0.5 : ((iso - va) / denom).clamp(0.0, 1.0);
      return (x: ax + (bx - ax) * t, z: az + (bz - az) * t);
    }

    for (var iz = 0; iz < rows; iz++) {
      final z0 = bakeMinZ + iz * step;
      final z1 = z0 + step;
      final r0 = iz * stride;
      final r1 = (iz + 1) * stride;
      for (var ix = 0; ix < cols; ix++) {
        final x0 = bakeMinX + ix * step;
        final x1 = x0 + step;
        final v00 = vals[r0 + ix];
        final v10 = vals[r0 + ix + 1];
        final v11 = vals[r1 + ix + 1];
        final v01 = vals[r1 + ix];

        var mask = 0;
        if (v00 >= iso) mask |= 1;
        if (v10 >= iso) mask |= 2;
        if (v11 >= iso) mask |= 4;
        if (v01 >= iso) mask |= 8;
        if (mask == 0 || mask == 15) continue;

        final kB = r0 + ix;
        final kR = vOffset + r0 + ix + 1;
        final kT = r1 + ix;
        final kL = vOffset + r0 + ix;

        CartoPt pEdge(int e) => switch (e) {
          0 => interp(x0, z0, v00, x1, z0, v10),
          1 => interp(x1, z0, v10, x1, z1, v11),
          2 => interp(x0, z1, v01, x1, z1, v11),
          _ => interp(x0, z0, v00, x0, z1, v01),
        };
        int kEdge(int e) => switch (e) {
          0 => kB,
          1 => kR,
          2 => kT,
          _ => kL,
        };

        void emit(int e0, int e1) =>
            addSeg(kEdge(e0), pEdge(e0), kEdge(e1), pEdge(e1));

        switch (mask) {
          case 1:
          case 14:
            emit(3, 0);
          case 2:
          case 13:
            emit(0, 1);
          case 3:
          case 12:
            emit(3, 1);
          case 4:
          case 11:
            emit(1, 2);
          case 5:
            final center = (v00 + v10 + v11 + v01) * 0.25;
            if (center >= iso) {
              emit(3, 2);
              emit(0, 1);
            } else {
              emit(3, 0);
              emit(1, 2);
            }
          case 6:
          case 9:
            emit(0, 2);
          case 7:
          case 8:
            emit(3, 2);
          case 10:
            final center = (v00 + v10 + v11 + v01) * 0.25;
            if (center >= iso) {
              emit(0, 3);
              emit(1, 2);
            } else {
              emit(0, 1);
              emit(2, 3);
            }
        }
      }
    }

    // Walk segments into ordered polylines
    final visitedEdges = <int>{};
    int edgeId(int a, int b) => a < b ? (a << 24) | b : (b << 24) | a;

    final chains = <List<CartoPt>>[];
    final endpoints = adj.entries
        .where((e) => e.value.length == 1)
        .map((e) => e.key)
        .toList();

    void traceFrom(int startKey) {
      final pathKeys = <int>[startKey];
      var curr = startKey;
      while (true) {
        final nbrs = adj[curr];
        if (nbrs == null) break;
        int? nextKey;
        for (final n in nbrs) {
          final eid = edgeId(curr, n);
          if (!visitedEdges.contains(eid)) {
            visitedEdges.add(eid);
            nextKey = n;
            break;
          }
        }
        if (nextKey == null) break;
        pathKeys.add(nextKey);
        curr = nextKey;
        if (curr == startKey) break;
      }
      if (pathKeys.length >= 3) {
        final raw = [for (final k in pathKeys) edgePts[k]!];
        chains.add(_chaikinSmooth(raw));
      }
    }

    endpoints.forEach(traceFrom);
    for (final k in adj.keys) {
      final nbrs = adj[k]!;
      for (final n in nbrs) {
        if (!visitedEdges.contains(edgeId(k, n))) {
          traceFrom(k);
        }
      }
    }
    return chains;
  }

  static List<CartoPt> _chaikinSmooth(List<CartoPt> pts) {
    if (pts.length < 4) return pts;
    final closed =
        (pts.first.x - pts.last.x).abs() < 1e-4 &&
        (pts.first.z - pts.last.z).abs() < 1e-4;
    final out = <CartoPt>[];
    if (!closed) out.add(pts.first);
    for (var i = 0; i < pts.length - 1; i++) {
      final a = pts[i];
      final b = pts[i + 1];
      out
        ..add((x: a.x * 0.75 + b.x * 0.25, z: a.z * 0.75 + b.z * 0.25))
        ..add((x: a.x * 0.25 + b.x * 0.75, z: a.z * 0.25 + b.z * 0.75));
    }
    if (!closed) {
      out.add(pts.last);
    } else if (out.isNotEmpty) {
      out.add(out.first);
    }
    return out;
  }

  /// Seamless 32x32 parallel ink-hatch tile (angle ~60deg) for land shadows.
  static Future<ui.Image> _bakeHatchTile() async {
    const size = 32;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final bgPaint = Paint()..color = const Color(0x1E262018);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.toDouble(), size.toDouble()),
      bgPaint,
    );

    final stroke = Paint()
      ..color = const Color(0x8E2A231B)
      ..strokeWidth = 1.15
      ..isAntiAlias = true;

    const spacing = 4.0;
    for (var offset = -size * 2.0; offset < size * 3.0; offset += spacing) {
      canvas.drawLine(
        Offset(offset, size.toDouble() + 2),
        Offset(offset + size * 0.55, -2),
        stroke,
      );
    }

    final picture = recorder.endRecording();
    final image = await picture.toImage(size, size);
    picture.dispose();
    return image;
  }

  static void drawBakedBaseMap(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    ui.Image baseMapImage,
  ) {
    canvas
      ..save()
      ..translate(viewport.width * 0.5, viewport.height * 0.5)
      ..scale(1, camera.pitchRatio)
      ..rotate(-camera.yaw)
      ..scale(camera.zoom, camera.zoom)
      ..translate(-camera.targetX, camera.targetZ);

    final src = Rect.fromLTWH(
      0,
      0,
      baseMapImage.width.toDouble(),
      baseMapImage.height.toDouble(),
    );
    const dst = Rect.fromLTRB(bakeMinX, -bakeMaxZ, bakeMaxX, -bakeMinZ);
    final paint = Paint()..filterQuality = FilterQuality.medium;
    canvas
      ..drawImageRect(baseMapImage, src, dst, paint)
      ..restore();
  }

  static void drawVectorCoastlinesAndWater(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    CartographicAssets assets,
    double animTime,
  ) {
    bool onScreen(Offset a, Offset b) {
      const pad = 45.0;
      if (a.dx < -pad && b.dx < -pad) return false;
      if (a.dx > viewport.width + pad && b.dx > viewport.width + pad) {
        return false;
      }
      if (a.dy < -pad && b.dy < -pad) return false;
      if (a.dy > viewport.height + pad && b.dy > viewport.height + pad) {
        return false;
      }
      return true;
    }

    // 1. Waterward coastal shoal/bank shadow along shorelines
    final shoalPaint = Paint()
      ..color = const Color(0x3C2A495C)
      ..strokeWidth = (2.6 * camera.zoom).clamp(2.4, 8.5)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final inkPaint = Paint()
      ..color = CartographicPalette.inkDark
      ..strokeWidth = (0.36 * camera.zoom).clamp(1.05, 1.85)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final shorePath = Path();
    for (final chain in assets.shorelineContours) {
      if (chain.length < 2) continue;
      Offset? prev;
      var move = true;
      for (final pt in chain) {
        final sp = camera.project(pt.x, 0, pt.z, viewport);
        if (prev != null && onScreen(prev, sp)) {
          if (move) {
            shorePath.moveTo(prev.dx, prev.dy);
            move = false;
          }
          shorePath.lineTo(sp.dx, sp.dy);
        } else {
          move = true;
        }
        prev = sp;
      }
    }
    canvas
      ..drawPath(shorePath, shoalPaint)
      ..drawPath(shorePath, inkPaint);

    // 2. Animated broken-ink shore ripples
    void drawRipples(
      List<List<CartoPt>> contours,
      Color color,
      double width,
      double speed,
    ) {
      final paint = Paint()
        ..color = color
        ..strokeWidth = width
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      final p = Path();
      final phase = animTime * speed;
      for (var c = 0; c < contours.length; c++) {
        final chain = contours[c];
        for (var i = 0; i < chain.length - 1; i++) {
          final wave = math.sin(i * 0.42 + c * 1.7 + phase);
          if (wave < 0.05) continue;
          final a = camera.project(chain[i].x, 0, chain[i].z, viewport);
          final b = camera.project(chain[i + 1].x, 0, chain[i + 1].z, viewport);
          if (!onScreen(a, b)) continue;
          p
            ..moveTo(a.dx, a.dy)
            ..lineTo(b.dx, b.dy);
        }
      }
      canvas.drawPath(p, paint);
    }

    drawRipples(
      assets.innerRippleContours,
      const Color(0x88213A4B),
      (0.29 * camera.zoom).clamp(0.85, 1.45),
      0.7,
    );
    drawRipples(
      assets.outerRippleContours,
      const Color(0x52314E61),
      (0.24 * camera.zoom).clamp(0.7, 1.2),
      -0.45,
    );

    // 3. Academy East Reflecting Pool & SE Zen Garden stone-curb ink borders
    Path quadPoly(double cu, double cv, double yaw, double hw, double hh) {
      final cx = TsumaMapData.mapUToX(cu);
      final cz = TsumaMapData.mapVToZ(cv);
      final c = math.cos(yaw);
      final s = math.sin(yaw);
      final corners = [(-hw, -hh), (hw, -hh), (hw, hh), (-hw, hh)];
      final path = Path();
      for (var i = 0; i < 4; i++) {
        final wx = cx + corners[i].$1 * c + corners[i].$2 * s;
        final wz = cz - corners[i].$1 * s + corners[i].$2 * c;
        final sp = camera.project(wx, 0, wz, viewport);
        if (i == 0) {
          path.moveTo(sp.dx, sp.dy);
        } else {
          path.lineTo(sp.dx, sp.dy);
        }
      }
      path.close();
      return path;
    }

    final curbInk = Paint()
      ..color = CartographicPalette.inkDark
      ..strokeWidth = (0.30 * camera.zoom).clamp(0.85, 1.45)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas
      ..drawPath(
        quadPoly(_poolU, _poolV, _poolYaw, _poolHalfW, _poolHalfH),
        inkPaint,
      )
      ..drawPath(
        quadPoly(
          _poolU,
          _poolV,
          _poolYaw,
          _poolHalfW + _poolCopingPad,
          _poolHalfH + _poolCopingPad,
        ),
        curbInk,
      )
      ..drawPath(quadPoly(_zenU, _zenV, _zenYaw, _zenHalfW, _zenHalfH), curbInk)
      ..drawPath(
        quadPoly(
          _zenU,
          _zenV,
          _zenYaw,
          _zenHalfW + _zenCurbPad,
          _zenHalfH + _zenCurbPad,
        ),
        curbInk,
      );

    final shrineX = TsumaMapData.mapUToX(0.877);
    final shrineZ = TsumaMapData.mapVToZ(0.654);
    final rakeInk = Paint()
      ..color = const Color(0x38574C3A)
      ..strokeWidth = 0.8
      ..style = PaintingStyle.stroke;
    for (final radiusM in const [8.5, 11.2, 13.8]) {
      final path = Path();
      for (var step = 0; step <= 24; step++) {
        final ang = step * math.pi * 2 / 24;
        final sp = camera.project(
          shrineX + math.cos(ang) * radiusM,
          0,
          shrineZ + math.sin(ang) * radiusM,
          viewport,
        );
        if (step == 0) {
          path.moveTo(sp.dx, sp.dy);
        } else {
          path.lineTo(sp.dx, sp.dy);
        }
      }
      canvas.drawPath(path, rakeInk);
    }

    // 4. Flowing river currents + swirling NW rapids foam & wave streaks
    final currentPaint = Paint()
      ..color = const Color(0x6CEAF4F6)
      ..strokeWidth = (0.34 * camera.zoom).clamp(0.95, 1.75)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final eddyPaint = Paint()
      ..color = const Color(0x5E284556)
      ..strokeWidth = (0.26 * camera.zoom).clamp(0.8, 1.4)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    const channels = [
      TsumaMapData.riverWestUV,
      TsumaMapData.shrineMoatUV,
      TsumaMapData.riverCentralCanalUV,
      TsumaMapData.riverEastUV,
    ];
    final currentPath = Path();
    final eddyPath = Path();

    for (var chIdx = 0; chIdx < channels.length; chIdx++) {
      final ch = channels[chIdx];
      for (var i = 0; i < ch.length - 1; i++) {
        final ax = TsumaMapData.mapUToX(ch[i].$1);
        final az = TsumaMapData.mapVToZ(ch[i].$2);
        final bx = TsumaMapData.mapUToX(ch[i + 1].$1);
        final bz = TsumaMapData.mapVToZ(ch[i + 1].$2);
        final dx = bx - ax;
        final dz = bz - az;
        final len = math.sqrt(dx * dx + dz * dz);
        if (len < 1.0) continue;
        final nx = -dz / len;
        final nz = dx / len;
        final halfW = (ch[i].$3 + ch[i + 1].$3) * 0.5 * TsumaMapData.worldScale;

        for (final lane in const [-0.36, 0.0, 0.36]) {
          final flow = (animTime * 0.38 + i * 0.31 + lane * 1.4) % 1.0;
          final t0 = (flow * 0.72).clamp(0.0, 0.85);
          final t1 = (t0 + 0.22).clamp(0.0, 1.0);
          final p0 = camera.project(
            ax + dx * t0 + nx * (halfW * lane),
            0,
            az + dz * t0 + nz * (halfW * lane),
            viewport,
          );
          final p1 = camera.project(
            ax + dx * t1 + nx * (halfW * lane),
            0,
            az + dz * t1 + nz * (halfW * lane),
            viewport,
          );
          if (!onScreen(p0, p1)) continue;
          currentPath
            ..moveTo(p0.dx, p0.dy)
            ..lineTo(p1.dx, p1.dy);
        }

        // Organic S-wave rapids streaks in NW rapids (channel 0, segs 1..5)
        if (chIdx == 0 && i >= 1 && i <= 5) {
          for (var k = 0; k < 3; k++) {
            final flow = (animTime * 0.55 + i * 0.43 + k * 0.33) % 1.0;
            final lat = (k - 1) * halfW * 0.42;
            final t0 = (flow * 0.72).clamp(0.0, 0.76);
            Offset? prevFoam;
            Offset? prevTrough;
            var visible = false;
            for (var s = 0; s < 4; s++) {
              final f = s / 3.0;
              final ts = t0 + f * 0.18;
              final wig = math.sin(f * math.pi * 2 + i + k) * 1.5;
              final wx = ax + dx * ts + nx * (lat + wig);
              final wz = az + dz * ts + nz * (lat + wig);
              final foamPt = camera.project(wx, 0, wz, viewport);
              final troughPt = camera.project(
                wx + nx * 1.1,
                0,
                wz + nz * 1.1,
                viewport,
              );
              if (s == 0) {
                visible =
                    foamPt.dx >= -40 &&
                    foamPt.dx <= viewport.width + 40 &&
                    foamPt.dy >= -40 &&
                    foamPt.dy <= viewport.height + 40;
                if (!visible) break;
              } else {
                currentPath
                  ..moveTo(prevFoam!.dx, prevFoam.dy)
                  ..lineTo(foamPt.dx, foamPt.dy);
                eddyPath
                  ..moveTo(prevTrough!.dx, prevTrough.dy)
                  ..lineTo(troughPt.dx, troughPt.dy);
              }
              prevFoam = foamPt;
              prevTrough = troughPt;
            }
          }
        }
      }
    }
    canvas
      ..drawPath(currentPath, currentPaint)
      ..drawPath(eddyPath, eddyPaint);

    // 5. Animated boat harbor wake rings
    final wakePaint = Paint()
      ..color = const Color(0x5ADEECEF)
      ..strokeWidth = (0.28 * camera.zoom).clamp(0.8, 1.5)
      ..style = PaintingStyle.stroke;
    for (var i = 0; i < TsumaMapData.boats.length; i++) {
      final boat = TsumaMapData.boats[i];
      final bx = TsumaMapData.mapUToX(boat.u);
      final bz = TsumaMapData.mapVToZ(boat.v);
      final center = camera.project(bx, 0, bz, viewport);
      if (center.dx < -80 ||
          center.dx > viewport.width + 80 ||
          center.dy < -80 ||
          center.dy > viewport.height + 80) {
        continue;
      }
      final pulse = (animTime * 0.5 + i * 0.37) % 1.0;
      final rx = (boat.lengthMeters * 0.62 + pulse * 4.2) * camera.zoom;
      final ry = rx * camera.pitchRatio * 0.58;
      canvas.drawArc(
        Rect.fromCenter(center: center, width: rx * 2, height: ry * 2),
        boat.yawRadians - camera.yaw + 0.35,
        math.pi * 1.35,
        false,
        wakePaint,
      );
    }
  }

  static void drawSeaChartOverlays(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera camera,
    double animTime, {
    bool showWaterLabels = true,
  }) {
    // 1. Diagonal sea-chart rhumb lines clipped to water regions
    final rhumbPaint = Paint()
      ..color = CartographicPalette.rhumbLine
      ..strokeWidth = 0.95
      ..isAntiAlias = true;

    const roseU = 0.145;
    const roseV = 0.915;
    final roseX = TsumaMapData.mapUToX(roseU);
    final roseZ = TsumaMapData.mapVToZ(roseV);

    for (var i = 0; i < 16; i++) {
      final ang = i * math.pi / 8.0;
      final dx = math.cos(ang);
      final dz = math.sin(ang);
      const step = 12.0;
      for (var d = 0.0; d < 980.0; d += step) {
        final x0 = roseX + dx * d;
        final z0 = roseZ + dz * d;
        final x1 = roseX + dx * (d + step);
        final z1 = roseZ + dz * (d + step);
        if (x0 < bakeMinX || x0 > bakeMaxX || z0 < bakeMinZ || z0 > bakeMaxZ) {
          continue;
        }
        final wf = TsumaMapData.sampleWaterField(
          (x0 + x1) * 0.5,
          (z0 + z1) * 0.5,
        );
        if (wf.signedDist < -0.5) {
          final p0 = camera.project(x0, 0, z0, viewport);
          final p1 = camera.project(x1, 0, z1, viewport);
          canvas.drawLine(p0, p1, rhumbPaint);
        }
      }
    }

    // 2. Vintage 16-point Compass Rose in the SW open harbor water
    final roseCenter = camera.project(roseX, 0, roseZ, viewport);
    final roseRadius = (16.0 * camera.zoom).clamp(18.0, 72.0);
    _drawCompassRose(canvas, roseCenter, roseRadius, -camera.yaw);

    // 3. Faint italic water labels on the chart
    if (showWaterLabels) {
      for (final lbl in TsumaMapData.districtLabels.where((e) => e.isWater)) {
        final wx = TsumaMapData.mapUToX(lbl.u);
        final wz = TsumaMapData.mapVToZ(lbl.v);
        final pos = camera.project(wx, 0, wz, viewport);
        if (pos.dx < -120 ||
            pos.dx > viewport.width + 120 ||
            pos.dy < -60 ||
            pos.dy > viewport.height + 60) {
          continue;
        }
        final fontSize = (7.5 * camera.zoom).clamp(11.0, 24.0);
        final tp = TextPainter(
          text: TextSpan(
            text: lbl.text,
            style: TextStyle(
              color: CartographicPalette.waterLabel,
              fontSize: fontSize,
              fontStyle: FontStyle.italic,
              fontFamily: 'Georgia',
              letterSpacing: 1.4,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        canvas
          ..save()
          ..translate(pos.dx, pos.dy)
          ..rotate(-0.18);
        tp.paint(canvas, Offset(-tp.width * 0.5, -tp.height * 0.5));
        canvas.restore();
      }
    }
  }

  static void _drawCompassRose(
    Canvas canvas,
    Offset center,
    double radius,
    double rotation,
  ) {
    canvas
      ..save()
      ..translate(center.dx, center.dy)
      ..scale(1, 0.62)
      ..rotate(rotation);

    final ringPaint = Paint()
      ..color = const Color(0x88262B30)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas
      ..drawCircle(Offset.zero, radius * 0.68, ringPaint)
      ..drawCircle(Offset.zero, radius * 0.54, ringPaint..strokeWidth = 0.8);

    final darkFill = Paint()..color = const Color(0x9E24272B);
    final lightFill = Paint()..color = const Color(0xAADCD4BE);

    for (var i = 0; i < 8; i++) {
      final a = i * math.pi / 4.0;
      final len = i.isEven ? radius : radius * 0.74;
      final w = i.isEven ? radius * 0.16 : radius * 0.11;
      final tip = Offset(math.cos(a) * len, math.sin(a) * len);
      final left = Offset(
        math.cos(a + math.pi / 2) * w,
        math.sin(a + math.pi / 2) * w,
      );
      final right = -left;

      final pLeft = Path()
        ..moveTo(0, 0)
        ..lineTo(tip.dx, tip.dy)
        ..lineTo(left.dx, left.dy)
        ..close();
      final pRight = Path()
        ..moveTo(0, 0)
        ..lineTo(tip.dx, tip.dy)
        ..lineTo(right.dx, right.dy)
        ..close();

      canvas
        ..drawPath(pLeft, darkFill)
        ..drawPath(pRight, lightFill)
        ..drawPath(pLeft, ringPaint..strokeWidth = 0.8)
        ..drawPath(pRight, ringPaint);
    }
    canvas.restore();
  }
}
