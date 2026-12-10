import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show rootBundle;
import 'package:kage_no_machi/tsuma_2d/data/courts_of_stone_data.dart';
import 'package:kage_no_machi/tsuma_2d/data/tsuma_map_data.dart';
import 'package:kage_no_machi/tsuma_2d/render/tsuma_2d_camera.dart';
import 'package:material_ui/material_ui.dart';

typedef CartoPt = ({double x, double z});
typedef CartoChain = ({
  double minX,
  double maxX,
  double minZ,
  double maxZ,
  List<CartoPt> pts,
});

class CartographicAssets {
  new({
    required this.baseMapImage,
    required this.regionMapImage,
    required this.hatchTileImage,
    required this.hatchShader,
    required this.shorelineContours,
    required this.innerRippleContours,
    required this.outerRippleContours,
    required this.regionalShorelineChains,
    required this.regionalRippleChains,
    required this.bakeMillis,
    this.pineSprite,
    this.blossomSprite,
    this.willowSprite,
    this.cragSprite,
  });

  final ui.Image baseMapImage;
  final ui.Image regionMapImage;
  final ui.Image hatchTileImage;
  final ui.ImageShader hatchShader;
  final List<List<CartoPt>> shorelineContours;
  final List<List<CartoPt>> innerRippleContours;
  final List<List<CartoPt>> outerRippleContours;
  final List<CartoChain> regionalShorelineChains;
  final List<CartoChain> regionalRippleChains;
  final int bakeMillis;
  final ui.Image? pineSprite;
  final ui.Image? blossomSprite;
  final ui.Image? willowSprite;
  final ui.Image? cragSprite;

  void dispose() {
    baseMapImage.dispose();
    regionMapImage.dispose();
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
  static const double bakeMinZ = -880;
  static const double bakeMaxZ = 940;
  static const int bakeWidth = 2200;
  static const int bakeHeight = 1860;
  static const double edgeFadeMeters = 160;
  static const double tsumaHoleMinX = bakeMinX + edgeFadeMeters;
  static const double tsumaHoleMaxX = bakeMaxX - edgeFadeMeters;
  static const double tsumaHoleMinZ = bakeMinZ + edgeFadeMeters;
  static const double tsumaHoleMaxZ = bakeMaxZ - edgeFadeMeters;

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
    final sdf = await CourtsOfStoneSdf.ensureInitialized();
    final regionFuture = _loadRegionMapImage();
    final baseFuture = _bakeBaseMap();
    final hatchFuture = _bakeHatchTile();

    final grid = _sampleWaterGrid(
      tsumaHoleMinX,
      tsumaHoleMaxX,
      tsumaHoleMinZ,
      tsumaHoleMaxZ,
      3.4,
    );
    final shorelineContours = _extractContoursFromGrid(grid, 0);
    final innerRippleContours = _extractContoursFromGrid(grid, -2.5);
    final outerRippleContours = _extractContoursFromGrid(grid, -5.6);

    final regionalShorelineChains = <CartoChain>[];
    final regionalRippleChains = <CartoChain>[];
    if (sdf != null) {
      final regGrid = _sampleRegionalSdfGrid(sdf);
      for (final c in _extractContoursFromGrid(regGrid, 0)) {
        final wrapped = _wrapChain(c);
        if (wrapped != null) regionalShorelineChains.add(wrapped);
      }
      for (final c in _extractContoursFromGrid(regGrid, -36)) {
        final wrapped = _wrapChain(c);
        if (wrapped != null) regionalRippleChains.add(wrapped);
      }
    }

    final baseImage = await baseFuture;
    final regionImage = await regionFuture;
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
      regionMapImage: regionImage,
      hatchTileImage: hatchImage,
      hatchShader: hatchShader,
      shorelineContours: shorelineContours,
      innerRippleContours: innerRippleContours,
      outerRippleContours: outerRippleContours,
      regionalShorelineChains: regionalShorelineChains,
      regionalRippleChains: regionalRippleChains,
      bakeMillis: sw.elapsedMilliseconds,
    );
  }

  static Future<ui.Image> _loadRegionMapImage() async {
    const path = 'assets/tsuma_2d/region/courts_of_stone_land.png';
    Uint8List bytes;
    try {
      final data = await rootBundle.load(path);
      bytes = data.buffer.asUint8List();
    } on Object {
      bytes = File(path).readAsBytesSync();
    }
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    codec.dispose();
    return frame.image;
  }

  static CartoChain? _wrapChain(List<CartoPt> pts) {
    if (pts.length < 2) return null;
    var minX = double.infinity;
    var maxX = -double.infinity;
    var minZ = double.infinity;
    var maxZ = -double.infinity;
    for (final p in pts) {
      if (p.x < minX) minX = p.x;
      if (p.x > maxX) maxX = p.x;
      if (p.z < minZ) minZ = p.z;
      if (p.z > maxZ) maxZ = p.z;
    }
    return (minX: minX, maxX: maxX, minZ: minZ, maxZ: maxZ, pts: pts);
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

  static Future<ui.Image> _bakeBaseMap() => _bakeTerrainRect(
    minX: bakeMinX,
    maxX: bakeMaxX,
    minZ: bakeMinZ,
    maxZ: bakeMaxZ,
    width: bakeWidth,
    height: bakeHeight,
    edgeFadeMeters: edgeFadeMeters,
    isInnerTown: true,
  );

  static Future<ui.Image> _bakeTerrainRect({
    required double minX,
    required double maxX,
    required double minZ,
    required double maxZ,
    required int width,
    required int height,
    required double edgeFadeMeters,
    required bool isInnerTown,
  }) {
    final pixels = Uint8List(width * height * 4);
    final spanX = maxX - minX;
    final spanZ = maxZ - minZ;

    final shrineX = TsumaMapData.mapUToX(0.877);
    final shrineZ = TsumaMapData.mapVToZ(0.654);

    final arenaCenters = <(double, double, double, double)>[
      (TsumaMapData.mapUToX(0.761), TsumaMapData.mapVToZ(0.599), 25.0, 19.0),
      (TsumaMapData.mapUToX(0.763), TsumaMapData.mapVToZ(0.681), 16.0, 14.0),
      (TsumaMapData.mapUToX(0.816), TsumaMapData.mapVToZ(0.681), 14.0, 13.0),
    ];

    for (var py = 0; py < height; py++) {
      final z = maxZ - (py + 0.5) / height * spanZ;
      final edgeZ = math.min<double>((z - minZ).abs(), (maxZ - z).abs());
      final rowOffset = py * width * 4;
      for (var px = 0; px < width; px++) {
        final x = minX + (px + 0.5) / width * spanX;
        final idx = rowOffset + px * 4;

        final paperMottle = (_fbm(x * 0.042, z * 0.042) - 0.5) * 14.0;
        final fineTooth = (_hash(px, py) - 0.5) * 6.0;
        final grain = paperMottle + fineTooth;

        if (isInnerTown) {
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

        // 3. Dry & shoreline land with feathering at rect perimeter
        var alpha = d <= 0.45
            ? ((d + 0.55) / 1.0 * 255.0).round().clamp(0, 255)
            : 255;
        final edgeX = math.min<double>((x - minX).abs(), (maxX - x).abs());
        final edgeMin = math.min<double>(edgeX, edgeZ);
        if (edgeMin < edgeFadeMeters) {
          final edgeT = (edgeMin / edgeFadeMeters).clamp(0.0, 1.0);
          alpha = (alpha * edgeT).round().clamp(0, 255);
        }
        if (alpha == 0) {
          pixels[idx] = 0;
          pixels[idx + 1] = 0;
          pixels[idx + 2] = 0;
          pixels[idx + 3] = 0;
          continue;
        }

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

        if (isInnerTown) {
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
        }

        // Olive coastal bank fringe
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

        final cr = (r + grain).round().clamp(0, 255);
        final cg = (g + grain * 0.95).round().clamp(0, 255);
        final cb = (b + grain * 0.85).round().clamp(0, 255);
        if (alpha < 255) {
          pixels[idx] = (cr * alpha + 127) ~/ 255;
          pixels[idx + 1] = (cg * alpha + 127) ~/ 255;
          pixels[idx + 2] = (cb * alpha + 127) ~/ 255;
        } else {
          pixels[idx] = cr;
          pixels[idx + 1] = cg;
          pixels[idx + 2] = cb;
        }
        pixels[idx + 3] = alpha;
      }
    }

    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      pixels,
      width,
      height,
      ui.PixelFormat.rgba8888,
      completer.complete,
    );
    return completer.future;
  }

  static ({
    double minX,
    double minZ,
    int cols,
    int rows,
    double stepX,
    double stepZ,
    Float64List values,
  })
  _sampleWaterGrid(
    double minX,
    double maxX,
    double minZ,
    double maxZ,
    double step,
  ) {
    final cols = ((maxX - minX) / step).ceil();
    final rows = ((maxZ - minZ) / step).ceil();
    final values = Float64List((cols + 1) * (rows + 1));
    for (var iz = 0; iz <= rows; iz++) {
      final z = minZ + iz * step;
      final rowOff = iz * (cols + 1);
      for (var ix = 0; ix <= cols; ix++) {
        final x = minX + ix * step;
        values[rowOff + ix] = TsumaMapData.sampleWaterField(x, z).signedDist;
      }
    }
    return (
      minX: minX,
      minZ: minZ,
      cols: cols,
      rows: rows,
      stepX: step,
      stepZ: step,
      values: values,
    );
  }

  static ({
    double minX,
    double minZ,
    int cols,
    int rows,
    double stepX,
    double stepZ,
    Float64List values,
  })
  _sampleRegionalSdfGrid(CourtsOfStoneSdf sdf) {
    final cols = sdf.width - 1;
    final rows = sdf.height - 1;
    const minX = CourtsOfStoneData.cosMinX;
    const minZ = CourtsOfStoneData.cosMinZ;
    final stepX = CourtsOfStoneData.cosSpanX / cols;
    final stepZ = CourtsOfStoneData.cosSpanZ / rows;
    final values = Float64List((cols + 1) * (rows + 1));
    for (var iz = 0; iz <= rows; iz++) {
      final iy = rows - iz;
      final rowOff = iz * (cols + 1);
      for (var ix = 0; ix <= cols; ix++) {
        values[rowOff + ix] = sdf.cellAt(ix, iy);
      }
    }
    return (
      minX: minX,
      minZ: minZ,
      cols: cols,
      rows: rows,
      stepX: stepX,
      stepZ: stepZ,
      values: values,
    );
  }

  static List<List<CartoPt>> _extractContoursFromGrid(
    ({
      double minX,
      double minZ,
      int cols,
      int rows,
      double stepX,
      double stepZ,
      Float64List values,
    })
    grid,
    double iso, {
    double? skipMinX,
    double? skipMaxX,
    double? skipMinZ,
    double? skipMaxZ,
  }) {
    final cols = grid.cols;
    final rows = grid.rows;
    final stepX = grid.stepX;
    final stepZ = grid.stepZ;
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
      final z0 = grid.minZ + iz * stepZ;
      final z1 = z0 + stepZ;
      final r0 = iz * stride;
      final r1 = (iz + 1) * stride;
      for (var ix = 0; ix < cols; ix++) {
        final x0 = grid.minX + ix * stepX;
        final x1 = x0 + stepX;
        if (skipMinX != null &&
            skipMaxX != null &&
            skipMinZ != null &&
            skipMaxZ != null) {
          final cx = x0 + stepX * 0.5;
          final cz = z0 + stepZ * 0.5;
          if (cx > skipMinX &&
              cx < skipMaxX &&
              cz > skipMinZ &&
              cz < skipMaxZ) {
            continue;
          }
        }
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
    CartographicAssets assets,
  ) {
    const regDst = Rect.fromLTRB(
      CourtsOfStoneData.cosMinX,
      -CourtsOfStoneData.cosMaxZ,
      CourtsOfStoneData.cosMaxX,
      -CourtsOfStoneData.cosMinZ,
    );
    final northCutoffX = CourtsOfStoneData.fxToWorldX(0.66);
    final southCrabX = CourtsOfStoneData.fxToWorldX(0.17);
    final continentPaint = Paint()
      ..color = const Color(0xFFCDD3B0)
      ..style = PaintingStyle.fill;

    canvas
      ..save()
      ..translate(viewport.width * 0.5, viewport.height * 0.5)
      ..scale(1, camera.pitchRatio)
      ..rotate(-camera.yaw)
      ..scale(camera.zoom, camera.zoom)
      ..translate(-camera.targetX, camera.targetZ)
      ..save()
      ..clipRect(regDst.deflate(55), clipOp: ui.ClipOp.difference)
      ..drawRect(
        const Rect.fromLTRB(
          CourtsOfStoneData.cosMinX - 18000,
          -CourtsOfStoneData.cosMaxZ - 14000,
          CourtsOfStoneData.cosMinX + 40,
          -CourtsOfStoneData.cosMinZ + 4000,
        ),
        continentPaint,
      )
      ..drawRect(
        Rect.fromLTRB(
          CourtsOfStoneData.cosMinX - 18000,
          -CourtsOfStoneData.cosMaxZ - 14000,
          northCutoffX,
          -CourtsOfStoneData.cosMaxZ + 40,
        ),
        continentPaint,
      )
      ..drawRect(
        Rect.fromLTRB(
          CourtsOfStoneData.cosMinX - 18000,
          -CourtsOfStoneData.cosMinZ - 40,
          southCrabX,
          -CourtsOfStoneData.cosMinZ + 12000,
        ),
        continentPaint,
      )
      ..restore();

    final regImg = assets.regionMapImage;
    final regSrc = Rect.fromLTWH(
      0,
      0,
      regImg.width.toDouble(),
      regImg.height.toDouble(),
    );
    final paint = Paint()..filterQuality = FilterQuality.medium;
    if (camera.zoom >= 0.10) {
      canvas
        ..save()
        ..rotate(-CourtsOfStoneData.tsumaWorldYaw)
        ..clipRect(
          const Rect.fromLTRB(
            tsumaHoleMinX,
            -tsumaHoleMaxZ,
            tsumaHoleMaxX,
            -tsumaHoleMinZ,
          ),
          clipOp: ui.ClipOp.difference,
        )
        ..rotate(CourtsOfStoneData.tsumaWorldYaw)
        ..drawImageRect(regImg, regSrc, regDst, paint)
        ..restore();
    } else {
      canvas.drawImageRect(regImg, regSrc, regDst, paint);
    }

    if (camera.zoom >= 0.10) {
      final baseImg = assets.baseMapImage;
      final baseSrc = Rect.fromLTWH(
        0,
        0,
        baseImg.width.toDouble(),
        baseImg.height.toDouble(),
      );
      const baseDst = Rect.fromLTRB(bakeMinX, -bakeMaxZ, bakeMaxX, -bakeMinZ);
      canvas
        ..save()
        ..rotate(-CourtsOfStoneData.tsumaWorldYaw)
        ..drawImageRect(baseImg, baseSrc, baseDst, paint)
        ..restore();
    }
    canvas.restore();
  }

  static void drawVectorCoastlinesAndWater(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera worldCam,
    Tsuma2dCamera tsumaCam,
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

    bool chainOnScreen(CartoChain ch) {
      const pad = 90.0;
      final c0 = worldCam.project(ch.minX, 0, ch.minZ, viewport);
      final c1 = worldCam.project(ch.maxX, 0, ch.minZ, viewport);
      final c2 = worldCam.project(ch.minX, 0, ch.maxZ, viewport);
      final c3 = worldCam.project(ch.maxX, 0, ch.maxZ, viewport);
      final minSx = math.min(math.min(c0.dx, c1.dx), math.min(c2.dx, c3.dx));
      final maxSx = math.max(math.max(c0.dx, c1.dx), math.max(c2.dx, c3.dx));
      final minSy = math.min(math.min(c0.dy, c1.dy), math.min(c2.dy, c3.dy));
      final maxSy = math.max(math.max(c0.dy, c1.dy), math.max(c2.dy, c3.dy));
      return maxSx >= -pad &&
          minSx <= viewport.width + pad &&
          maxSy >= -pad &&
          minSy <= viewport.height + pad;
    }

    // 0. Smooth curved regional roads across Northern/Southern Crane Lands
    _drawSmoothCosRoads(canvas, viewport, worldCam);

    // 1. Waterward coastal shoal/bank shadow & ink outlines (regional + Tsuma)
    final shoalPaint = Paint()
      ..color = const Color(0x3C2A495C)
      ..strokeWidth = (2.6 * worldCam.zoom).clamp(1.6, 8.5)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final inkPaint = Paint()
      ..color = CartographicPalette.inkDark
      ..strokeWidth = (0.36 * worldCam.zoom).clamp(0.75, 1.85)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final skipTsumaCore = worldCam.zoom >= 0.10;
    bool inTsumaContourHole(double wx, double wz) {
      if (!skipTsumaCore) return false;
      final tl = CourtsOfStoneData.worldToTsumaLocal(wx, wz);
      return tl.x > tsumaHoleMinX &&
          tl.x < tsumaHoleMaxX &&
          tl.z > tsumaHoleMinZ &&
          tl.z < tsumaHoleMaxZ;
    }

    CartoPt clipSegToHoleEdge(CartoPt aW, CartoPt bW) {
      final aL = CourtsOfStoneData.worldToTsumaLocal(aW.x, aW.z);
      final bL = CourtsOfStoneData.worldToTsumaLocal(bW.x, bW.z);
      final dx = bL.x - aL.x;
      final dz = bL.z - aL.z;
      var bestT = 0.5;
      void testT(double t) {
        if (t <= 0.0 || t >= 1.0) return;
        final x = aL.x + dx * t;
        final z = aL.z + dz * t;
        if (x >= tsumaHoleMinX - 1e-3 &&
            x <= tsumaHoleMaxX + 1e-3 &&
            z >= tsumaHoleMinZ - 1e-3 &&
            z <= tsumaHoleMaxZ + 1e-3) {
          bestT = t;
        }
      }

      if (dx.abs() > 1e-6) {
        testT((tsumaHoleMinX - aL.x) / dx);
        testT((tsumaHoleMaxX - aL.x) / dx);
      }
      if (dz.abs() > 1e-6) {
        testT((tsumaHoleMinZ - aL.z) / dz);
        testT((tsumaHoleMaxZ - aL.z) / dz);
      }
      final w = CourtsOfStoneData.tsumaLocalToWorld(
        aL.x + dx * bestT,
        aL.z + dz * bestT,
      );
      return (x: w.x, z: w.z);
    }

    final regShorePath = Path();
    for (final ch in assets.regionalShorelineChains) {
      if (!chainOnScreen(ch)) continue;
      final chain = ch.pts;
      Offset? prev;
      var move = true;
      for (var i = 0; i < chain.length; i++) {
        final pt = chain[i];
        final sp = worldCam.project(pt.x, 0, pt.z, viewport);
        final prevPt = i > 0 ? chain[i - 1] : null;
        if (prev != null && prevPt != null && onScreen(prev, sp)) {
          final prevIn = inTsumaContourHole(prevPt.x, prevPt.z);
          final currIn = inTsumaContourHole(pt.x, pt.z);
          if (!prevIn && !currIn) {
            if (move) {
              regShorePath.moveTo(prev.dx, prev.dy);
              move = false;
            }
            regShorePath.lineTo(sp.dx, sp.dy);
          } else if (prevIn != currIn) {
            final hit = clipSegToHoleEdge(prevPt, pt);
            final hp = worldCam.project(hit.x, 0, hit.z, viewport);
            if (prevIn) {
              regShorePath
                ..moveTo(hp.dx, hp.dy)
                ..lineTo(sp.dx, sp.dy);
              move = false;
            } else {
              if (move) {
                regShorePath.moveTo(prev.dx, prev.dy);
              }
              regShorePath.lineTo(hp.dx, hp.dy);
              move = true;
            }
          } else {
            move = true;
          }
        } else {
          move = true;
        }
        prev = sp;
      }
    }
    canvas
      ..drawPath(regShorePath, shoalPaint)
      ..drawPath(regShorePath, inkPaint);

    final regRipplePaint = Paint()
      ..color = const Color(0x5E213A4B)
      ..strokeWidth = (0.28 * worldCam.zoom).clamp(0.55, 1.35)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final regRipplePath = Path();
    final regPhase = animTime * 0.55;
    for (var c = 0; c < assets.regionalRippleChains.length; c++) {
      final ch = assets.regionalRippleChains[c];
      if (!chainOnScreen(ch)) continue;
      final chain = ch.pts;
      for (var i = 0; i < chain.length - 1; i++) {
        if (math.sin(i * 0.42 + c * 1.7 + regPhase) < 0.05) continue;
        if (inTsumaContourHole(chain[i].x, chain[i].z) ||
            inTsumaContourHole(chain[i + 1].x, chain[i + 1].z)) {
          continue;
        }
        final a = worldCam.project(chain[i].x, 0, chain[i].z, viewport);
        final b = worldCam.project(chain[i + 1].x, 0, chain[i + 1].z, viewport);
        if (!onScreen(a, b)) continue;
        regRipplePath
          ..moveTo(a.dx, a.dy)
          ..lineTo(b.dx, b.dy);
      }
    }
    canvas.drawPath(regRipplePath, regRipplePaint);

    if (worldCam.zoom < 0.10) return;

    // Tsuma detailed vector shorelines, ripples, pool curbs, currents & wakes
    final tsumaShorePath = Path();
    for (final chain in assets.shorelineContours) {
      if (chain.length < 2) continue;
      Offset? prev;
      var move = true;
      for (final pt in chain) {
        final sp = tsumaCam.project(pt.x, 0, pt.z, viewport);
        if (prev != null && onScreen(prev, sp)) {
          if (move) {
            tsumaShorePath.moveTo(prev.dx, prev.dy);
            move = false;
          }
          tsumaShorePath.lineTo(sp.dx, sp.dy);
        } else {
          move = true;
        }
        prev = sp;
      }
    }
    canvas
      ..drawPath(tsumaShorePath, shoalPaint)
      ..drawPath(tsumaShorePath, inkPaint);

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
          final a = tsumaCam.project(chain[i].x, 0, chain[i].z, viewport);
          final b = tsumaCam.project(
            chain[i + 1].x,
            0,
            chain[i + 1].z,
            viewport,
          );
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
      (0.29 * tsumaCam.zoom).clamp(0.85, 1.45),
      0.7,
    );
    drawRipples(
      assets.outerRippleContours,
      const Color(0x52314E61),
      (0.24 * tsumaCam.zoom).clamp(0.7, 1.2),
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
        final sp = tsumaCam.project(wx, 0, wz, viewport);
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
      ..strokeWidth = (0.30 * tsumaCam.zoom).clamp(0.85, 1.45)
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
        final sp = tsumaCam.project(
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
      ..strokeWidth = (0.34 * tsumaCam.zoom).clamp(0.95, 1.75)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final eddyPaint = Paint()
      ..color = const Color(0x5E284556)
      ..strokeWidth = (0.26 * tsumaCam.zoom).clamp(0.8, 1.4)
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
          final p0 = tsumaCam.project(
            ax + dx * t0 + nx * (halfW * lane),
            0,
            az + dz * t0 + nz * (halfW * lane),
            viewport,
          );
          final p1 = tsumaCam.project(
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

        // Foaming mountain cascades & rapids streaks (downhill progression)
        if ((chIdx == 0 && i <= 9) ||
            (chIdx == 1 && i <= 3) ||
            (chIdx == 3 && i <= 3)) {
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
              final foamPt = tsumaCam.project(wx, 0, wz, viewport);
              final troughPt = tsumaCam.project(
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
      ..strokeWidth = (0.28 * tsumaCam.zoom).clamp(0.8, 1.5)
      ..style = PaintingStyle.stroke;
    for (var i = 0; i < TsumaMapData.boats.length; i++) {
      final boat = TsumaMapData.boats[i];
      final bx = TsumaMapData.mapUToX(boat.u);
      final bz = TsumaMapData.mapVToZ(boat.v);
      final center = tsumaCam.project(bx, 0, bz, viewport);
      if (center.dx < -80 ||
          center.dx > viewport.width + 80 ||
          center.dy < -80 ||
          center.dy > viewport.height + 80) {
        continue;
      }
      final pulse = (animTime * 0.5 + i * 0.37) % 1.0;
      final rx = (boat.lengthMeters * 0.62 + pulse * 4.2) * tsumaCam.zoom;
      final ry = rx * tsumaCam.pitchRatio * 0.58;
      canvas.drawArc(
        Rect.fromCenter(center: center, width: rx * 2, height: ry * 2),
        boat.yawRadians - tsumaCam.yaw + 0.35,
        math.pi * 1.35,
        false,
        wakePaint,
      );
    }
  }

  static ({double x, double z}) _catmullRomXZ(
    ({double x, double z}) p0,
    ({double x, double z}) p1,
    ({double x, double z}) p2,
    ({double x, double z}) p3,
    double t,
  ) {
    final t2 = t * t;
    final t3 = t2 * t;
    final x =
        0.5 *
        ((2.0 * p1.x) +
            (-p0.x + p2.x) * t +
            (2.0 * p0.x - 5.0 * p1.x + 4.0 * p2.x - p3.x) * t2 +
            (-p0.x + 3.0 * p1.x - 3.0 * p2.x + p3.x) * t3);
    final z =
        0.5 *
        ((2.0 * p1.z) +
            (-p0.z + p2.z) * t +
            (2.0 * p0.z - 5.0 * p1.z + 4.0 * p2.z - p3.z) * t2 +
            (-p0.z + 3.0 * p1.z - 3.0 * p2.z + p3.z) * t3);
    return (x: x, z: z);
  }

  static void _drawSmoothCosRoads(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera worldCam,
  ) {
    final sdf = CourtsOfStoneSdf.maybeInstance;
    final borderPaint = Paint()
      ..color = const Color(0x786F624D)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final pavedPaint = Paint()
      ..color = const Color(0xD8E4DAC0)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final trailPaint = Paint()
      ..color = const Color(0xC2D7CCA9)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final bridgeCenters = <({double x, double z})>[
      for (final sp in CourtsOfStoneData.placeholderSpans)
        if (sp.isBridge)
          (
            x: CourtsOfStoneData.fxToWorldX((sp.u0 + sp.u1) * 0.5),
            z: CourtsOfStoneData.fyToWorldZ((sp.v0 + sp.v1) * 0.5),
          ),
    ];

    for (final road in CourtsOfStoneData.worldCosRoads) {
      if (road.pts.length < 2) continue;
      final pts = road.pts;
      var minSx = double.infinity;
      var maxSx = -double.infinity;
      var minSy = double.infinity;
      var maxSy = -double.infinity;
      var avgW = 0.0;
      for (final p in pts) {
        final sp = worldCam.project(p.$1, 0, p.$3, viewport);
        avgW += p.$2;
        if (sp.dx < minSx) minSx = sp.dx;
        if (sp.dx > maxSx) maxSx = sp.dx;
        if (sp.dy < minSy) minSy = sp.dy;
        if (sp.dy > maxSy) maxSy = sp.dy;
      }
      if (maxSx < -120 ||
          minSx > viewport.width + 120 ||
          maxSy < -120 ||
          minSy > viewport.height + 120) {
        continue;
      }
      avgW /= pts.length;
      final pxWidth = (avgW * 0.30 * worldCam.zoom).clamp(1.6, 22.0);
      final path = Path();
      var drawing = false;
      const subSteps = 10;

      for (var i = 0; i < pts.length - 1; i++) {
        final p0 = (
          x: i == 0 ? pts[0].$1 : pts[i - 1].$1,
          z: i == 0 ? pts[0].$3 : pts[i - 1].$3,
        );
        final p1 = (x: pts[i].$1, z: pts[i].$3);
        final p2 = (x: pts[i + 1].$1, z: pts[i + 1].$3);
        final p3 = (
          x: i + 2 >= pts.length ? pts.last.$1 : pts[i + 2].$1,
          z: i + 2 >= pts.length ? pts.last.$3 : pts[i + 2].$3,
        );

        var prevW = p1;
        var prevS = worldCam.project(p1.x, 0, p1.z, viewport);
        for (var k = 1; k <= subSteps; k++) {
          final currW = _catmullRomXZ(p0, p1, p2, p3, k / subSteps);
          final currS = worldCam.project(currW.x, 0, currW.z, viewport);
          final mx = (prevW.x + currW.x) * 0.5;
          final mz = (prevW.z + currW.z) * 0.5;
          final tl = CourtsOfStoneData.worldToTsumaLocal(mx, mz);
          final insideTsumaTown =
              tl.x > -433 && tl.x < 249 && tl.z > -320 && tl.z < 300;
          var inUnbridgedWater = false;
          if (sdf != null && sdf.sampleWaterDist(mx, mz) < -15.0) {
            final nearBridge = bridgeCenters.any(
              (b) => (mx - b.x) * (mx - b.x) + (mz - b.z) * (mz - b.z) < 67600,
            );
            inUnbridgedWater = !nearBridge;
          }
          if (insideTsumaTown || inUnbridgedWater) {
            drawing = false;
          } else {
            if (!drawing) {
              path.moveTo(prevS.dx, prevS.dy);
              drawing = true;
            }
            path.lineTo(currS.dx, currS.dy);
          }
          prevW = currW;
          prevS = currS;
        }
      }
      canvas
        ..drawPath(path, borderPaint..strokeWidth = pxWidth + 1.6)
        ..drawPath(
          path,
          (road.paved ? pavedPaint : trailPaint)..strokeWidth = pxWidth,
        );
    }
  }

  static void drawSeaChartOverlays(
    Canvas canvas,
    Size viewport,
    Tsuma2dCamera worldCam,
    Tsuma2dCamera tsumaCam,
    double animTime, {
    bool showWaterLabels = true,
  }) {
    // 1. Diagonal sea-chart rhumb lines clipped to open water via regional SDF
    final rhumbPaint = Paint()
      ..color = CartographicPalette.rhumbLine
      ..strokeWidth = 0.9
      ..isAntiAlias = true;

    final roseW = CourtsOfStoneData.fxFyToWorld(0.74, 0.43);
    final sdf = CourtsOfStoneSdf.maybeInstance;
    const step = 240.0;
    for (var i = 0; i < 16; i++) {
      final ang = i * math.pi / 8.0;
      final dx = math.cos(ang);
      final dz = math.sin(ang);
      for (var d = 260.0; d < 18000.0; d += step) {
        final x0 = roseW.x + dx * d;
        final z0 = roseW.z + dz * d;
        final x1 = roseW.x + dx * (d + step);
        final z1 = roseW.z + dz * (d + step);
        if (x0 < CourtsOfStoneData.cosMinX ||
            x0 > CourtsOfStoneData.cosMaxX ||
            z0 < CourtsOfStoneData.cosMinZ ||
            z0 > CourtsOfStoneData.cosMaxZ) {
          continue;
        }
        final mx = (x0 + x1) * 0.5;
        final mz = (z0 + z1) * 0.5;
        if (sdf == null || sdf.sampleWaterDist(mx, mz) < -20.0) {
          final p0 = worldCam.project(x0, 0, z0, viewport);
          final p1 = worldCam.project(x1, 0, z1, viewport);
          if ((p0.dx >= -20 && p0.dx <= viewport.width + 20 ||
                  p1.dx >= -20 && p1.dx <= viewport.width + 20) &&
              (p0.dy >= -20 && p0.dy <= viewport.height + 20 ||
                  p1.dy >= -20 && p1.dy <= viewport.height + 20)) {
            canvas.drawLine(p0, p1, rhumbPaint);
          }
        }
      }
    }

    // 2. Vintage 16-point Compass Rose in open Eastern Sea
    final roseCenter = worldCam.project(roseW.x, 0, roseW.z, viewport);
    if (roseCenter.dx > -120 &&
        roseCenter.dx < viewport.width + 120 &&
        roseCenter.dy > -120 &&
        roseCenter.dy < viewport.height + 120) {
      final roseRadius = (460.0 * worldCam.zoom).clamp(22.0, 74.0);
      _drawCompassRose(canvas, roseCenter, roseRadius, -worldCam.yaw);
    }

    // 2.5. Inked Whirlpool of the Great Sea Spider spiral vortex
    final whirlW = CourtsOfStoneData.fxFyToWorld(0.398, 0.670);
    final whirlCenter = worldCam.project(whirlW.x, 0, whirlW.z, viewport);
    if (whirlCenter.dx > -100 &&
        whirlCenter.dx < viewport.width + 100 &&
        whirlCenter.dy > -100 &&
        whirlCenter.dy < viewport.height + 100) {
      _drawSeaWhirlpool(
        canvas,
        whirlCenter,
        (240.0 * worldCam.zoom).clamp(8.0, 52.0),
        -worldCam.yaw + animTime * 0.22,
      );
    }

    // 3. Faint italic town water labels when zoomed in (`>= 0.85`)
    if (showWaterLabels && worldCam.zoom >= 0.85) {
      for (final lbl in TsumaMapData.districtLabels.where((e) => e.isWater)) {
        final wx = TsumaMapData.mapUToX(lbl.u);
        final wz = TsumaMapData.mapVToZ(lbl.v);
        final pos = tsumaCam.project(wx, 0, wz, viewport);
        if (pos.dx < -120 ||
            pos.dx > viewport.width + 120 ||
            pos.dy < -60 ||
            pos.dy > viewport.height + 60) {
          continue;
        }
        final fontSize = (7.5 * tsumaCam.zoom).clamp(11.0, 24.0);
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

  static void _drawSeaWhirlpool(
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
    final vortexPaint = Paint()
      ..color = const Color(0x88203846)
      ..style = PaintingStyle.stroke
      ..strokeWidth = (radius * 0.08).clamp(0.9, 2.0)
      ..strokeCap = StrokeCap.round;
    final foamPaint = Paint()
      ..color = const Color(0x6CEAF4F6)
      ..style = PaintingStyle.stroke
      ..strokeWidth = (radius * 0.05).clamp(0.7, 1.4)
      ..strokeCap = StrokeCap.round;

    for (var arm = 0; arm < 2; arm++) {
      final path = Path();
      final baseAngle = arm * math.pi;
      const steps = 30;
      for (var i = 0; i <= steps; i++) {
        final t = i / steps;
        final a = baseAngle + t * math.pi * 3.4;
        final r = radius * (0.08 + 0.92 * t);
        final pt = Offset(math.cos(a) * r, math.sin(a) * r);
        if (i == 0) {
          path.moveTo(pt.dx, pt.dy);
        } else {
          path.lineTo(pt.dx, pt.dy);
        }
      }
      canvas.drawPath(path, arm == 0 ? vortexPaint : foamPaint);
    }
    canvas.restore();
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
