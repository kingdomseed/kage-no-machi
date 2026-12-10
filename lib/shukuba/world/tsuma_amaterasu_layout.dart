import 'dart:math' as math;

import 'package:kage_no_machi/shukuba/world/tsuma_terrain.dart'
    show TsumaTerrain;

/// Reusable Torii scale presets preserved across Tsuma & future districts.
enum TsumaToriiScaleVariant {
  smallShrine(scale: 1, widthMeters: 6.4),
  mediumGrand(scale: 1.64, widthMeters: 10.5),
  colossalOtorii(scale: 2.58, widthMeters: 23.63);

  new({required this.scale, required this.widthMeters});

  final double scale;
  final double widthMeters;
}

/// Unified `1.35×` Grand Scale layout for the **Temple to Amaterasu** complex
/// matching Jason's 67-piece aerial simple-shapes specification:
/// - **Flat Ground Level (`L0 = 3.80 m`):** Approach forecourt, `C1` NW ground
///   yard, `C2` broad SE garden yard, `C3` SW inner ground court, `C4` NE rear
///   inner lane, and enclosed cloister garth `CL1` all sit flat at `L0` inside
///   a continuously enclosed 4-sided 2–4 story outer perimeter wall whose full
///   battered white masonry base is visible both inside and out.
/// - **Elevated Inner Structure (`P1`, `L2 = 13.00 m`):** Rises cleanly from
///   flat `L0`, topped by the `49.3 m` Ø Sun Rotunda (`R1`), corner turrets
///   (`V1–V4`), rear cloister (`W5`), parapets (`W2/W4/W6/W7/W8`), and small
///   roofed stair portals (`T10/T11`).
/// - **7 Wide Grand Torii (`T1–T7`):** `T1–T4` stand on flat `L0`; `S1` begins
///   inside the first outer wall behind `T4` and climbs beneath `T5–T7`, with
///   all Torii pillars wider than `S1`'s outer curbs.
abstract final class TsumaAmaterasuLayout {
  static const TsumaToriiScaleVariant activeToriiVariant =
      TsumaToriiScaleVariant.colossalOtorii;

  static const double scale = TsumaTerrain.worldScale; // 1.35

  // Temple local frame centered on the Level 2 Sun Rotunda (`R1`).
  static const double originX = -86 * scale; // -116.1
  static const double originZ = 128 * scale; // 172.8
  static const double fx = 0.8210783;
  static const double fz = 0.5708156;
  static const double rx = 0.5708156;
  static const double rz = -0.8210783;
  static const double yawForward = 0.963356;

  static const double mapSpanX = TsumaTerrain.mapSpanX;
  static const double mapSpanZ = TsumaTerrain.mapSpanZ;

  static const double level0Y = 3.80;
  static const double level2Y = 13;
  static const double outerBaseTopY = level0Y + 4.60 * scale; // 10.01 m
  static const double outerGalleryTopY =
      outerBaseTopY + 4.40 * scale; // 15.95 m

  // Outer perimeter wall centerlines (in base 1.0x units & live 1.35x meters).
  static const double w1BaseR = -52;
  static const double w2LBaseF = -43;
  static const double w2RBaseF = -42.5;
  static const double w3BaseR = 63.5;
  static const double w4BaseF = 33.5;

  static const double w1R = w1BaseR * scale;
  static const double w2LF = w2LBaseF * scale;
  static const double w2RF = w2RBaseF * scale;
  static const double w3R = w3BaseR * scale;
  static const double w4F = w4BaseF * scale;

  // Elevated Inner Structure P1 (top outer wall boundary).
  static const double p1BaseFMin = -23.5;
  static const double p1BaseFMax = 24.5;
  static const double p1BaseRMin = -21;
  static const double p1BaseRMax = 23.5;

  static const double p1FMin = p1BaseFMin * scale; // -31.725
  static const double p1FMax = p1BaseFMax * scale; // +33.075
  static const double p1RMin = p1BaseRMin * scale; // -28.350
  static const double p1RMax = p1BaseRMax * scale; // +31.725
  static const double p1Batter = 1.65;

  // Grand Ceremonial Staircase S1 (starts INSIDE W2 behind T4).
  static const double giantStairBaseStartF = -40.5;
  static const double giantStairBaseEndF = -23.5;
  static const double giantStairStartF =
      giantStairBaseStartF * scale; // -54.675
  static const double giantStairEndF = giantStairBaseEndF * scale; // -31.725
  static const double giantStairTreadWidth = 8.0 * scale; // 10.80 m
  static const double giantStairCurbWidth = 0.85 * scale; // 1.1475 m
  static const double giantStairOuterHalfR =
      giantStairTreadWidth * 0.5 + giantStairCurbWidth; // 6.5475 m

  // Option A Wide-Pillar Torii T1-T7 scale & pillar clearance.
  static const double toriiWideScaleX = 2.58;
  static const double toriiWideScaleY = 2.75;
  static const double toriiWideScaleZ = 2.58;
  static const double toriiWideInnerHalfSpanMeters = 2.718 * toriiWideScaleX;

  /// Base `1.0×` F-positions for T1–T7: T1–T4 stand on flat ground `L0`;
  /// T5–T7 ascend `S1`.
  static const List<double> toriiGateBaseF = [
    -64.0,
    -57.5,
    -51.0,
    -42.5,
    -36.5,
    -31.5,
    -26.5,
  ];

  /// World-meter F-positions (`1.35×`) for T1–T7.
  static const List<double> toriiGateF = [
    -64.0 * scale,
    -57.5 * scale,
    -51.0 * scale,
    -42.5 * scale,
    -36.5 * scale,
    -31.5 * scale,
    -26.5 * scale,
  ];

  // Compact SE staircases S2 (into broad C2) and S3 (into cloister CL1).
  static const double s2BaseF = -15;
  static const double s2TreadWidth = 3.2 * scale; // 4.32 m
  static const double s2CurbWidth = 0.45 * scale;
  static const double s2RTop = 23.5 * scale;
  static const double s2RFoot = 31.0 * scale;

  static const double s3BaseF = 13.5;
  static const double s3TreadWidth = 3.6 * scale; // 4.86 m
  static const double s3CurbWidth = 0.45 * scale;
  static const double s3RTop = 23.5 * scale;
  static const double s3RFoot = 31.2 * scale;

  /// Converts local world-meter `(f, r)` to world XZ coordinates.
  static ({double x, double z}) frToXZ(double f, double r) =>
      (x: originX + f * fx + r * rx, z: originZ + f * fz + r * rz);

  /// Converts base `1.0×` aerial layout `(baseF, baseR)` to live `1.35×` XZ.
  static ({double x, double z}) baseFRToXZ(double baseF, double baseR) =>
      frToXZ(baseF * scale, baseR * scale);

  static ({double f, double r}) xzToFR(double x, double z) {
    final dx = x - originX;
    final dz = z - originZ;
    return (f: dx * fx + dz * fz, r: dx * rx + dz * rz);
  }

  static ({double f, double r}) xzToBaseFR(double x, double z) {
    final fr = xzToFR(x, z);
    return (f: fr.f / scale, r: fr.r / scale);
  }

  static ({double u, double v}) frToUV(double f, double r) {
    final p = frToXZ(f, r);
    return (u: p.x / mapSpanX + 0.50, v: 0.58 - p.z / mapSpanZ);
  }

  static ({double u, double v}) baseFRToUV(double baseF, double baseR) =>
      frToUV(baseF * scale, baseR * scale);

  /// Elevation along `S1` centerline: flat `level0Y` for `f <= startF`
  /// (so T1–T4 stand strictly on L0), monotonic rise on `[startF, endF]`,
  /// and `level2Y` atop `P1`.
  static double giantStairSurfaceY(double f) {
    if (f <= giantStairStartF) {
      return level0Y;
    }
    if (f >= giantStairEndF) {
      return level2Y;
    }
    final t = (f - giantStairStartF) / (giantStairEndF - giantStairStartF);
    return level0Y + (level2Y - level0Y) * t;
  }

  /// Walkable structural surface height for hero characters standing on `S1`
  /// treads or `P1` upper courtyard.
  static double sampleWalkableSurfaceY(double x, double z, double terrainY) {
    final fr = xzToFR(x, z);
    if (fr.f >= giantStairStartF &&
        fr.f <= giantStairEndF &&
        fr.r.abs() <= giantStairTreadWidth * 0.5 + 0.4) {
      return giantStairSurfaceY(fr.f);
    }
    if (fr.f >= p1FMin && fr.f <= p1FMax && fr.r >= p1RMin && fr.r <= p1RMax) {
      return level2Y;
    }
    return terrainY;
  }

  static bool isInsideAmaterasuCompound(double x, double z) {
    final bfr = xzToBaseFR(x, z);
    return bfr.f >= -70 && bfr.f <= 78 && bfr.r >= -66 && bfr.r <= 94;
  }

  /// Returns `true` inside Amaterasu's flat `L0` courtyards, SW torii approach,
  /// and East Gate apron for sandstone courtyard shading on terrain.
  static bool isInsideAmaterasuCourtyard(double x, double z) {
    final bfr = xzToBaseFR(x, z);
    final bf = bfr.f;
    final br = bfr.r;
    if (bf >= w2LBaseF && bf <= w4BaseF && br >= w1BaseR && br <= w3BaseR) {
      return true;
    }
    if (bf >= -67.0 && bf <= -42.0 && br.abs() <= 11.5) {
      return true;
    }
    if (bf >= w4BaseF && bf <= 42.5 && br >= 4.5 && br <= 13.5) {
      return true;
    }
    return false;
  }

  static double _quintic(double t) {
    final c = t < 0 ? 0.0 : (t > 1 ? 1.0 : t);
    return c * c * c * (c * (c * 6 - 15) + 10);
  }

  static double _sdBox(
    double f,
    double r,
    double f0,
    double f1,
    double r0,
    double r1,
  ) {
    final df = math.max(f0 - f, f - f1);
    final dr = math.max(r0 - r, r - r1);
    if (df > 0.0 && dr > 0.0) {
      return math.sqrt(df * df + dr * dr);
    }
    return math.max(df, dr);
  }

  /// Shapes Tsuma's Amaterasu terrain so the entire compound interior
  /// (`C1/C2/C3/C4/CL1`) and SW approach sit **flat on Ground Level `L0`**,
  /// only the interior core of `P1` rises inside its masonry walls to `L2`,
  /// and the northern mountain skirt rises cleanly behind `T8` (`fBase >= 44`).
  static double applyTwoLevelHillTerrain(
    double x,
    double z,
    double baseLandY,
  ) {
    final bfr = xzToBaseFR(x, z);
    final bf = bfr.f;
    final br = bfr.r;
    if (bf < -84.0 || bf > 110.0 || br < -82.0 || br > 98.0) {
      return baseLandY;
    }

    var y = baseLandY;

    // 1. Flat L0 plateau covering SW approach, ALL interior yards (C1, C2,
    // C3, C4, CL1), and East Gate apron out to fBase = 42.0, with a subtle
    // courtyard drainage crown so chunk plane groups stay cleanly distinct.
    final sdFlatCompound = _sdBox(bf, br, -70, 42, -58, 70);
    if (sdFlatCompound < 10.0) {
      final w0 = _quintic(((10.0 - sdFlatCompound) / 10.0).clamp(0.0, 1.0));
      final targetL0 =
          level0Y -
          0.00003 * (bf * bf + br * br) +
          0.00045 * bf -
          0.00035 * br;
      y = y + (targetL0 - y) * w0;
    }

    // 2. Gentle rising mountain bench behind T8 (fBase >= 44.0) supporting the
    // NE village cluster (A1-A3, B1-B5) without spilling into C4 or W4.
    if (bf > 41.5) {
      final sdBack = _sdBox(bf, br, 44, 82, -68, 42);
      if (sdBack < 12.0) {
        final wBack = _quintic(((12.0 - sdBack) / 12.0).clamp(0.0, 1.0));
        final fClimb = math.max<double>(0, bf - 43.0) * 0.13;
        final rClimb =
            math.max<double>(0, -25.0 - br) *
            0.09 *
            _quintic(((bf - 44.0) / 12.0).clamp(0.0, 1.0));
        final target = level0Y + fClimb + rClimb;
        if (target > y) {
          y = y + (target - y) * wBack;
        }
      }
    }

    // 3. Elevated Inner Structure P1 core (inset cleanly behind P1's battered
    // masonry retaining walls and below the 13.00 m deck so terrain never
    // overlaps P1 retaining walls or plaza foundations).
    final sdP1Core = _sdBox(
      bf,
      br,
      p1BaseFMin + 4.8,
      p1BaseFMax - 4.8,
      p1BaseRMin + 4.8,
      p1BaseRMax - 4.8,
    );
    if (sdP1Core < 2.2) {
      final wP1 = _quintic(((2.2 - sdP1Core) / 2.2).clamp(0.0, 1.0));
      y = y + (level2Y - 0.80 - y) * wP1;
    }

    return y;
  }
}
