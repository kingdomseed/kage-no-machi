import 'dart:math' as math;

import 'package:kage_no_machi/tsuma_2d/data/courts_of_stone_data.dart';
import 'package:kage_no_machi/tsuma_2d/data/quadrants/q1_nw_estates.dart';
import 'package:kage_no_machi/tsuma_2d/data/quadrants/q2_amaterasu.dart';
import 'package:kage_no_machi/tsuma_2d/data/quadrants/q3_west_town.dart';
import 'package:kage_no_machi/tsuma_2d/data/quadrants/q4_ne_shrine.dart';
import 'package:kage_no_machi/tsuma_2d/data/quadrants/q5_central_west.dart';
import 'package:kage_no_machi/tsuma_2d/data/quadrants/q6_central_east.dart';
import 'package:kage_no_machi/tsuma_2d/data/quadrants/q7_east_academy.dart';
import 'package:kage_no_machi/tsuma_2d/data/quadrants/q8_south_harbor.dart';
import 'package:kage_no_machi/tsuma_2d/data/tsuma_building_spec.dart';

export 'package:kage_no_machi/tsuma_2d/data/tsuma_building_spec.dart';

enum Tsuma2dGateKind { cityGate, estateGate, torii }

enum Tsuma2dFloraKind { crag, pine, blossom, willow, reeds }

typedef Tsuma2dRoadSpline = ({
  String id,
  bool pavedStone,
  List<(double, double, double)> pointsUV,
});

typedef Tsuma2dPlaza = ({
  String id,
  double u,
  double v,
  double radiusXMeters,
  double radiusZMeters,
  double yawRadians,
});

typedef Tsuma2dSpan = ({
  String id,
  double u0,
  double v0,
  double u1,
  double v1,
  double widthMeters,
  double deckY,
  bool covered,
  bool isBridge,
  bool hasWaterwheel,
});

typedef Tsuma2dGate = ({
  String id,
  Tsuma2dGateKind kind,
  double u,
  double v,
  double widthMeters,
  double depthMeters,
  double heightMeters,
  double yawRadians,
});

typedef Tsuma2dWallRun = ({
  String id,
  double heightMeters,
  double thicknessMeters,
  bool isStoneSeawall,
  List<(double, double)> pointsUV,
});

typedef Tsuma2dBoat = ({
  String id,
  double u,
  double v,
  double lengthMeters,
  double beamMeters,
  double yawRadians,
  bool hasCabin,
  double sailHeightMeters,
});

typedef Tsuma2dFlora = ({
  String id,
  Tsuma2dFloraKind kind,
  double x,
  double y,
  double z,
  double yaw,
  double scale,
});

typedef Tsuma2dDistrictLabel = ({
  String text,
  double u,
  double v,
  bool isWater,
});

abstract final class Amaterasu2dLayout {
  static const double scale = TsumaMapData.spatialScale;

  static const double originX = -86 * scale;
  static const double originZ = 128 * scale;
  static const double fx = 0.8210783;
  static const double fz = 0.5708156;
  static const double rx = 0.5708156;
  static const double rz = -0.8210783;
  static const double yawForward = 0.963356;

  static const double level0Y = 0;
  static const double level2Y = 9.2;

  // Outer perimeter walls (W1..W4) in base 1.0x units and live 1.35x meters
  static const double w1BaseR = -52;
  static const double w2LBaseF = -43;
  static const double w2RBaseF = -43;
  static const double w3BaseR = 63.5;
  static const double w4BaseF = 33.5;

  static const double w1R = w1BaseR * scale;
  static const double w2LF = w2LBaseF * scale;
  static const double w2RF = w2RBaseF * scale;
  static const double w3R = w3BaseR * scale;
  static const double w4F = w4BaseF * scale;

  // Elevated Inner Structure P1
  static const double p1BaseFMin = -23.5;
  static const double p1BaseFMax = 24.5;
  static const double p1BaseRMin = -21;
  static const double p1BaseRMax = 23.5;

  static const double p1FMin = p1BaseFMin * scale;
  static const double p1FMax = p1BaseFMax * scale;
  static const double p1RMin = p1BaseRMin * scale;
  static const double p1RMax = p1BaseRMax * scale;

  // Grand Ceremonial Staircase S1
  static const double giantStairBaseStartF = -40.5;
  static const double giantStairBaseEndF = -23.5;
  static const double giantStairStartF = giantStairBaseStartF * scale;
  static const double giantStairEndF = giantStairBaseEndF * scale;
  static const double giantStairTreadWidth = 8.0 * scale;
  static const double giantStairCurbWidth = 0.85 * scale;

  // Compact SE Staircases S2 and S3
  static const double s2BaseF = -15;
  static const double s2TreadWidth = 3.2 * scale;
  static const double s2RTop = 23.5 * scale;
  static const double s2RFoot = 31.0 * scale;

  static const double s3BaseF = 13.5;
  static const double s3TreadWidth = 3.6 * scale;
  static const double s3RTop = 23.5 * scale;
  static const double s3RFoot = 31.2 * scale;

  static const List<double> toriiGateF = [
    -64.0 * scale,
    -57.5 * scale,
    -51.0 * scale,
    -42.5 * scale,
    -36.5 * scale,
    -31.5 * scale,
    -26.5 * scale,
  ];

  static ({double x, double z}) frToXZ(double f, double r) =>
      (x: originX + f * fx + r * rx, z: originZ + f * fz + r * rz);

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

  static double giantStairSurfaceY(double f) {
    if (f <= giantStairStartF) return level0Y;
    if (f >= giantStairEndF) return level2Y;
    final t = (f - giantStairStartF) / (giantStairEndF - giantStairStartF);
    return level0Y + (level2Y - level0Y) * t;
  }

  static bool isInsideAmaterasuCompound(double x, double z) {
    final bfr = xzToBaseFR(x, z);
    return bfr.f >= -70 && bfr.f <= 78 && bfr.r >= -66 && bfr.r <= 94;
  }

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

  static double applyTwoLevelHillTerrain(double x, double z, double baseLandY) {
    final bfr = xzToBaseFR(x, z);
    final bf = bfr.f;
    final br = bfr.r;
    if (bf < -84.0 || bf > 110.0 || br < -82.0 || br > 98.0) {
      return baseLandY;
    }

    var y = baseLandY;
    final sdFlatCompound = _sdBox(bf, br, -70, 42, -58, 70);
    if (sdFlatCompound < 10.0) {
      final w0 = _quintic(((10.0 - sdFlatCompound) / 10.0).clamp(0.0, 1.0));
      final targetL0 =
          level0Y - 0.00003 * (bf * bf + br * br) + 0.00045 * bf - 0.00035 * br;
      y = y + (targetL0 - y) * w0;
    }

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

abstract final class TsumaMapData {
  static const double worldScale = 1.35;
  static const double groundSpread = 1.10;
  static const double spatialScale = worldScale * groundSpread;

  static const double minX = -490 * spatialScale;
  static const double maxX = 490 * spatialScale;
  static const double minZ = -390 * spatialScale;
  static const double maxZ = 430 * spatialScale;
  static const double width = maxX - minX;
  static const double depth = maxZ - minZ;

  static const double mapSpanX = 760 * spatialScale;
  static const double mapSpanZ = 660 * spatialScale;

  static double mapUToX(double u) => (u - 0.50) * mapSpanX;

  static double mapVToZ(double v) => (0.58 - v) * mapSpanZ;

  static double xToMapU(double x) => x / mapSpanX + 0.50;

  static double zToMapV(double z) => 0.58 - z / mapSpanZ;

  static const List<(double, double, double)> riverWestUV = [
    (0.322, 0.218, 0.9), // NW/Central mountain gorge waterfall headwater
    (0.316, 0.252, 1.9),
    (0.306, 0.284, 3.1),
    (0.295, 0.312, 4.4),
    (0.285, 0.335, 5.6), // Mountain cascade behind Magistrate/Temple
    (0.245, 0.354, 6.8), // North wall of Magistrate's Estate
    (0.195, 0.368, 7.2),
    (0.150, 0.386, 7.5),
    (0.118, 0.418, 7.8), // Top of NW rapids
    (0.114, 0.456, 8.2), // Swirling rapids west of Magistrate's Estate
    (0.128, 0.496, 8.0),
    (0.136, 0.536, 8.0),
    (0.138, 0.570, 8.0), // Gate of Tsuma bridge (~16 m wide)
    (0.135, 0.612, 8.0),
    (0.123, 0.656, 8.0), // West bow
    (0.124, 0.692, 8.0),
    (0.142, 0.725, 8.2), // Upper twin bridge
    (0.168, 0.752, 8.2), // Lower twin bridge
    (0.200, 0.777, 8.0),
    (0.236, 0.793, 7.6), // North of SW granite crag
    (0.270, 0.798, 7.8), // Jason's 8 m skiff reference reach (~16 m wide)
    (0.296, 0.796, 9.2), // Enters harbor confluence
  ];

  static const List<(double, double, double)> shrineMoatUV = [
    (0.586, 0.282, 0.8), // Mid-East mountain saddle spring headwater
    (0.598, 0.328, 1.8),
    (0.612, 0.378, 3.0),
    (0.620, 0.422, 4.5),
    (0.626, 0.464, 6.2), // East tip of Shrine to the Fortunes horseshoe moat
    (0.630, 0.478, 7.6),
    (0.610, 0.489, 8.2), // South rim of Shrine moat
    (0.576, 0.492, 8.2),
    (0.544, 0.489, 8.0),
    (0.526, 0.481, 7.5), // West rim smoothly joining Central Canal
  ];

  static const List<(double, double, double)> riverCentralCanalUV = [
    (0.528, 0.484, 7.2), // Exits SW corner of Shrine moat
    (0.519, 0.506, 7.6), // Lower moat bridge
    (0.511, 0.534, 7.8), // Bend 1: gentle east bow north of covered bridge
    (0.496, 0.558, 7.8),
    (0.466, 0.578, 7.6), // Covered bridge east of Laughing Carp
    (0.442, 0.602, 7.4),
    (0.422, 0.628, 7.6), // Bend 2: gentle east bow under Laughing Carp
    (0.405, 0.654, 7.6),
    (0.386, 0.678, 7.8), // Arched bridge
    (0.362, 0.706, 8.2), // Bows gently SE alongside Merchant House quay
    (0.342, 0.736, 8.2), // Bridge at Little Khanbulak east edge
    (0.320, 0.768, 8.5), // West of North Corner Pagoda
    (0.300, 0.794, 9.6), // Opens into Central Harbor
  ];

  static const List<(double, double, double)> riverEastUV = [
    (0.706, 0.258, 0.9), // Eastern mountain saddle waterfall headwater
    (0.718, 0.296, 1.9),
    (0.730, 0.334, 3.2),
    (0.738, 0.370, 4.6),
    (0.742, 0.402, 6.2), // Mountain gorge behind Gate of Horizons
    (0.722, 0.432, 7.6),
    (0.704, 0.465, 9.4), // Gate of Horizons bridge
    (0.686, 0.498, 10.4),
    (0.676, 0.535, 11.0), // West of NE Docks
    (0.678, 0.578, 10.2), // Gate of Duels bridge
    (0.679, 0.625, 9.8), // Curves east of Gate of Duels west courtyard
    (0.666, 0.665, 10.6), // Tall covered arch bridge
    (0.640, 0.696, 12.0), // Upper East Inner Harbor Basin
    (0.608, 0.715, 11.4),
    (0.592, 0.726, 9.6), // Mid arched stone bridge pinch
    (0.568, 0.746, 13.6), // Middle East Inner Harbor Basin
    (0.538, 0.768, 14.2), // ~28–30 m wide inner wharf basin
    (0.504, 0.792, 13.4),
    (0.476, 0.816, 11.2), // Covered Waterwheel Bridge choke (~22 m)
  ];

  static const List<(double, double)> harborBasinPolyUV = [
    (0.268, 0.791),
    (0.284, 0.787),
    (0.298, 0.776),
    (0.312, 0.758),
    (0.320, 0.768),
    (0.315, 0.787), // Base of Little Khanbulak corner 3-story pagoda
    (0.328, 0.795),
    (0.348, 0.799), // Waterfront shops quay
    (0.365, 0.805),
    (0.378, 0.813), // Waterfront Torii dock
    (0.396, 0.825), // Sailboat landing beach
    (0.415, 0.831),
    (0.438, 0.826), // East dogleg pier shore
    (0.458, 0.814),
    (0.467, 0.804), // Waterwheel Bridge north abutment
    (0.492, 0.822), // Smooth join into East Inner Basin south bank
    (0.476, 0.844), // Waterwheel Bridge south abutment
    (0.460, 0.861),
    (0.438, 0.876),
    (0.416, 0.886), // South Dockland wooden pier shore
    (0.388, 0.892),
    (0.358, 0.896), // South Willow-Lined Dockland shore
    (0.334, 0.908),
    (0.312, 0.924),
    (0.288, 0.946), // East bank of Lower Tangu River throat
    (0.312, 1.068), // Seamless join into continuous Tangu River
    (0.205, 1.068),
    (0.224, 0.954), // West bank of Lower Tangu River throat
    (0.204, 0.912),
    (0.216, 0.890),
    (0.238, 0.872),
    // Wrap cleanly around Pagoda Peninsula south quay -> east tip -> north quay
    (0.254, 0.868),
    (0.284, 0.866), // Pagoda Peninsula south T-pier base
    (0.314, 0.860),
    (0.340, 0.852),
    (0.358, 0.844),
    (0.368, 0.834), // Eastern watchtower point
    (0.362, 0.825), // NE shoulder
    (0.344, 0.822), // North shore by hexagonal pavilion
    (0.320, 0.821), // North quay
    (0.296, 0.815), // Front of 3-story harbor pagoda
    (0.276, 0.808), // South bank of West River
    (0.264, 0.806),
  ];

  static const List<(double, double, double, double, double, double)>
  mountainSpiresUV = [
    // NW pale snowy mountain slope & crag ridge
    (0.242, 0.235, 92, 82, 66, 1.30),
    (0.190, 0.260, 62, 58, 46, 1.25),
    (0.278, 0.245, 84, 56, 50, 1.45),
    // Towering Central Triple Spires behind Temple to Amaterasu
    (0.360, 0.198, 122, 66, 54, 1.65),
    (0.418, 0.145, 154, 70, 62, 1.80), // Tallest grand spire on the map
    (0.466, 0.195, 114, 52, 48, 1.75),
    // Mid-East sheer vertical crags behind Shrine to the Fortunes
    (0.510, 0.215, 106, 48, 44, 1.90),
    (0.556, 0.258, 92, 44, 40, 1.90),
    (0.610, 0.278, 86, 44, 40, 1.85),
    (0.635, 0.345, 58, 36, 36, 1.70),
    // Far-East karst spires behind Gate of Horizons & NE Docks
    (0.785, 0.366, 72, 38, 32, 1.85),
    (0.822, 0.384, 58, 34, 30, 1.80),
    (0.880, 0.418, 52, 40, 36, 1.75),
    (0.925, 0.425, 44, 40, 36, 1.70),
    // Framing canyon headwall spires behind Shrine Spring & East Gorge streams
    (0.585, 0.258, 76, 40, 36, 1.85),
    (0.688, 0.250, 74, 42, 36, 1.85),
    (0.742, 0.276, 68, 40, 34, 1.80),
    // Soft rolling outer alpine skyline framing far NW, North, and NE horizon
    (0.060, 0.200, 54, 140, 86, 1.05),
    (0.280, 0.050, 108, 145, 86, 1.15),
    (0.520, 0.055, 98, 145, 86, 1.15),
    (0.740, 0.180, 62, 150, 86, 1.10),
    (0.950, 0.240, 54, 145, 86, 1.05),
  ];

  static const List<(double, double, double, double, double)> plateausUV = [
    (0.185, 0.415, 5.2, 54, 36), // Town Magistrate's Estate terrace
    (0.290, 0.495, 3.6, 46, 30), // Kakita Estate bench
    (0.442, 0.500, 5.4, 28, 24), // Central 3-tier Pagoda knoll
    (0.578, 0.432, 10.8, 32, 26), // Shrine to the Fortunes rocky knoll
    (0.812, 0.625, 3.4, 88, 58), // Kakita Dueling Academy raised terrace
  ];

  static const List<(double, double, double, double)> heroCragsUV = [
    (0.205, 0.830, 22.0, 0.4), // Iconic SW dark crag (`ms_03_sw_river_crag`)
    (0.214, 0.838, 14.0, 2.2),
    (0.558, 0.412, 18.0, 1.1), // Shrine to the Fortunes NW rocky knoll
    (0.614, 0.420, 14.5, 2.7), // Shrine to the Fortunes NE rocky knoll
    (0.754, 0.418, 22.0, 0.8), // Gate of Horizons gorge wall
    (0.688, 0.408, 23.0, 2.1),
    (0.752, 0.775, 18.0, 1.5), // SE dark rocky outcrop below Academy
    (0.950, 0.580, 18.5, 0.6), // Lone eastern standing boulder
    (0.298, 0.324, 21.0, 2.9), // NW waterfall gorge rock
    (0.665, 0.855, 16.5, 1.3), // South-east dockland granite rock
  ];

  static const List<(double, double, int, double)> pineGrovesUV = [
    (0.165, 0.345, 14, 30.0), // NW snowy foothills behind Magistrate's Estate
    (0.245, 0.315, 13, 30.0),
    (0.315, 0.310, 12, 28.0), // Pine shoulder west of Amaterasu
    (0.385, 0.285, 12, 32.0), // Northern pine belt behind Amaterasu
    (0.455, 0.355, 14, 30.0), // Upper Temple to Amaterasu pine shoulders
    (0.495, 0.355, 13, 28.0), // Pine shoulder east of Amaterasu
    (0.568, 0.420, 14, 26.0), // Shrine to the Fortunes pine crown
    (0.670, 0.385, 11, 28.0), // Foothills between Shrine & Gate of Horizons
    (0.765, 0.485, 15, 30.0), // NE Docks mountain skirt
    (0.865, 0.495, 14, 32.0), // Far-east karst foothills
    (0.075, 0.420, 12, 34.0), // Far-west mountain fringe
    (0.088, 0.565, 13, 28.0), // West approach woodland outside Gate of Tsuma
    (0.085, 0.720, 11, 32.0), // SW outer headland pine grove
    (0.168, 0.835, 13, 28.0), // SW reeds & crag grove (`ms_03`)
    (0.615, 0.895, 16, 36.0), // South-east pine flats
    (0.745, 0.855, 14, 42.0), // South-east woodland beyond harbor
    (0.865, 0.845, 13, 44.0), // Far-SE woodland skirt
  ];

  static const List<(double, double, double)> curatedGardenPinesUV = [
    (0.556, 0.436, 11.4), // Shrine Island pines
    (0.596, 0.434, 11.0),
    (0.608, 0.464, 10.4),
    (0.576, 0.422, 11.8),
    (0.168, 0.422, 10.5), // Magistrate SW enclosed garden pine
    (0.278, 0.494, 10.6), // Kakita Estate garden pine
    (0.918, 0.602, 10.8), // Academy east courtyard framing pines
    (0.916, 0.638, 10.2),
  ];

  static const List<(double, double, double)> peninsulaPinesUV = [
    (0.324, 0.831, 11.4),
    (0.346, 0.840, 10.8),
    (0.236, 0.854, 12.2),
  ];

  static const List<(double, double, int, double)> blossomGrovesUV = [
    (0.095, 0.455, 10, 22.0), // NW rapids red-blossom bank (`ms_02`)
    (0.568, 0.506, 7, 18.0), // Shrine moat south rim pink-blossom cluster
    (0.865, 0.745, 18, 42.0), // Iconic SE cherry grove below Academy
    (0.790, 0.755, 9, 28.0), // Secondary SE cherry cluster
    (0.448, 0.502, 5, 18.0), // Central pagoda garden blossoms
    (0.108, 0.625, 6, 22.0), // West approach south of Gate of Tsuma
  ];

  static const List<(double, double, double)> curatedBlossomsUV = [
    (0.856, 0.642, 9.6), // Academy Zen Garden perimeter cherry blossoms
    (0.898, 0.646, 9.8),
    (0.898, 0.680, 9.4),
    (0.856, 0.682, 9.5),
    (0.188, 0.402, 9.4), // Magistrate court accent blossom
    (0.314, 0.514, 9.4), // Kakita court accent blossom
    (0.586, 0.464, 9.2), // Shrine hilltop blossom
  ];

  static const List<(double, double)> willowSpotsUV = [
    (0.338, 0.916), // South Willow-Lined Dockland (`ms_01`!)
    (0.352, 0.908),
    (0.365, 0.902),
    (0.376, 0.912),
    (0.388, 0.928),
    (0.412, 0.916),
    (0.424, 0.904),
    (0.436, 0.898),
    (0.578, 0.706), // East Inner Basin north bank (`ms_07`!)
    (0.612, 0.680),
    (0.628, 0.676),
    (0.654, 0.658),
    (0.146, 0.592), // West River south of Gate of Tsuma bridge
    (0.148, 0.668),
    (0.130, 0.520), // West River north of Gate of Tsuma
    (0.455, 0.580), // Central Stream banks
    (0.388, 0.648),
    (0.362, 0.690), // Central Canal west bank
    (0.525, 0.788), // East Inner Harbor south willow
    (0.695, 0.520), // East Gorge bank
  ];

  static const List<(double, double)> reedsSpotsUV = [
    // West River outer bends & SW crag shore
    (0.104, 0.435),
    (0.102, 0.478),
    (0.114, 0.645),
    (0.118, 0.695),
    (0.182, 0.795),
    (0.218, 0.814),
    // Pagoda Peninsula & South Harbor shore
    (0.275, 0.876),
    (0.305, 0.872),
    (0.342, 0.914),
    (0.376, 0.918),
    (0.402, 0.908),
    // NE marsh (`0.76..0.84, 0.49..0.54`)
    (0.768, 0.502),
    (0.795, 0.514),
    (0.818, 0.506),
    (0.836, 0.528),
    (0.778, 0.532),
    // SE dockland shore & East Inner Harbor bank
    (0.592, 0.696),
    (0.554, 0.728),
    (0.642, 0.720),
    (0.662, 0.752),
    (0.684, 0.784),
    (0.708, 0.768),
  ];

  static const List<Tsuma2dRoadSpline> roads = [
    (
      id: 'road_west_main',
      pavedStone: true,
      pointsUV: [
        (0.115, 0.578, 3.4),
        (0.172, 0.548, 3.8),
        (0.212, 0.554, 3.2),
        (0.264, 0.567, 3.4),
        (0.300, 0.556, 3.2),
        (0.353, 0.546, 3.6),
        (0.402, 0.556, 3.4),
        (0.461, 0.568, 3.4),
        (0.496, 0.571, 3.4),
        (0.540, 0.574, 3.6),
        (0.585, 0.570, 3.4),
        (0.652, 0.576, 3.6),
        (0.692, 0.580, 3.4),
        (0.722, 0.620, 3.2),
      ],
    ),
    (
      id: 'road_magistrate_approach',
      pavedStone: true,
      pointsUV: [
        (0.172, 0.548, 3.0),
        (0.194, 0.495, 2.8),
        (0.209, 0.452, 3.4),
        (0.242, 0.466, 2.8),
        (0.282, 0.486, 2.8),
        (0.315, 0.445, 3.4),
      ],
    ),
    (
      id: 'road_west_market_south',
      pavedStone: false,
      pointsUV: [
        (0.172, 0.548, 2.8),
        (0.212, 0.626, 2.8),
        (0.258, 0.648, 2.8),
        (0.286, 0.706, 2.8),
        (0.326, 0.726, 3.0),
        (0.356, 0.746, 3.0),
        (0.382, 0.774, 3.0),
        (0.436, 0.785, 3.0),
        (0.464, 0.800, 3.2),
        (0.484, 0.840, 3.2),
        (0.528, 0.878, 3.0),
        (0.598, 0.878, 2.8),
        (0.656, 0.816, 2.8),
      ],
    ),
    (
      id: 'road_twin_bridges_sw',
      pavedStone: false,
      pointsUV: [
        (0.126, 0.736, 2.6),
        (0.158, 0.716, 2.6),
        (0.182, 0.740, 2.6),
        (0.220, 0.742, 2.6),
        (0.266, 0.746, 2.6),
        (0.308, 0.748, 2.6),
      ],
    ),
    (
      id: 'road_central_canal_axis',
      pavedStone: true,
      pointsUV: [
        (0.353, 0.546, 2.8),
        (0.376, 0.618, 2.8),
        (0.384, 0.653, 3.0),
        (0.412, 0.671, 3.0),
        (0.458, 0.668, 3.2),
        (0.495, 0.666, 3.2),
        (0.562, 0.662, 3.6),
        (0.622, 0.646, 3.0),
        (0.645, 0.661, 3.2),
        (0.671, 0.687, 3.2),
        (0.680, 0.768, 3.0),
      ],
    ),
    (
      id: 'road_shrine_horizons',
      pavedStone: true,
      pointsUV: [
        (0.495, 0.515, 2.8),
        (0.512, 0.480, 2.8),
        (0.540, 0.472, 3.0),
        (0.585, 0.462, 3.2),
        (0.642, 0.468, 3.0),
        (0.678, 0.461, 3.2),
        (0.722, 0.468, 3.0),
      ],
    ),
    (
      id: 'road_east_harbor_quay',
      pavedStone: false,
      pointsUV: [
        (0.498, 0.746, 2.8),
        (0.542, 0.720, 2.8),
        (0.582, 0.712, 3.0),
        (0.604, 0.742, 3.0),
        (0.636, 0.774, 3.0),
        (0.668, 0.778, 2.8),
      ],
    ),
    (
      id: 'road_academy_avenue',
      pavedStone: true,
      pointsUV: [
        (0.726, 0.642, 3.2),
        (0.788, 0.644, 3.4),
        (0.848, 0.644, 3.2),
        (0.892, 0.638, 2.8),
      ],
    ),
  ];

  static const List<Tsuma2dPlaza> plazas = [
    (
      id: 'plaza_magistrate_court',
      u: 0.205,
      v: 0.428,
      radiusXMeters: 24.0,
      radiusZMeters: 16.0,
      yawRadians: 0.08,
    ),
    (
      id: 'plaza_kakita_court',
      u: 0.295,
      v: 0.502,
      radiusXMeters: 24.0,
      radiusZMeters: 17.0,
      yawRadians: 0.04,
    ),
    (
      id: 'plaza_amaterasu_terrace',
      u: 0.38684,
      v: 0.38606,
      radiusXMeters: 52.0,
      radiusZMeters: 44.0,
      yawRadians: 0.9634,
    ),
    (
      id: 'plaza_shrine_hilltop',
      u: 0.576,
      v: 0.456,
      radiusXMeters: 20.0,
      radiusZMeters: 15.0,
      yawRadians: 0.0,
    ),
    (
      id: 'plaza_pagoda_peninsula',
      u: 0.312,
      v: 0.844,
      radiusXMeters: 18.0,
      radiusZMeters: 11.0,
      yawRadians: -0.10,
    ),
    (
      id: 'plaza_academy_main_court',
      u: 0.768,
      v: 0.612,
      radiusXMeters: 26.0,
      radiusZMeters: 20.0,
      yawRadians: 0.05,
    ),
    (
      id: 'plaza_academy_south_court',
      u: 0.798,
      v: 0.674,
      radiusXMeters: 24.0,
      radiusZMeters: 15.0,
      yawRadians: 0.05,
    ),
  ];

  static const Set<String> verifiedQuadrants = {
    'q1',
    'q2',
    'q3',
    'q4',
    'q5',
    'q6',
    'q7',
    'q8',
  };

  static const List<Tsuma2dBuilding> buildings = [
    ...q1NwEstatesBuildings,
    ...q2AmaterasuBuildings,
    ...q3WestTownBuildings,
    ...q4NeShrineBuildings,
    ...q5CentralWestBuildings,
    ...q6CentralEastBuildings,
    ...q7EastAcademyBuildings,
    ...q8SouthHarborBuildings,
  ];

  static const List<Tsuma2dSpan> spans = [
    // --- WEST RIVER BRIDGES ---
    (
      id: 'bridge_gate_of_tsuma',
      u0: 0.116,
      v0: 0.576,
      u1: 0.156,
      v1: 0.562,
      widthMeters: 6.2,
      deckY: 2.6,
      covered: false,
      isBridge: true,
      hasWaterwheel: false,
    ),
    (
      id: 'bridge_twin_upper',
      u0: 0.128,
      v0: 0.734,
      u1: 0.158,
      v1: 0.716,
      widthMeters: 5.5,
      deckY: 2.8,
      covered: true,
      isBridge: true,
      hasWaterwheel: false,
    ),
    (
      id: 'bridge_twin_lower',
      u0: 0.154,
      v0: 0.764,
      u1: 0.182,
      v1: 0.740,
      widthMeters: 5.5,
      deckY: 2.8,
      covered: true,
      isBridge: true,
      hasWaterwheel: false,
    ),

    // --- SHRINE MOAT & CENTRAL CANAL BRIDGES ---
    (
      id: 'bridge_shrine_upper',
      u0: 0.512,
      v0: 0.480,
      u1: 0.540,
      v1: 0.472,
      widthMeters: 4.8,
      deckY: 3.1,
      covered: false,
      isBridge: true,
      hasWaterwheel: false,
    ),
    (
      id: 'bridge_shrine_lower',
      u0: 0.504,
      v0: 0.500,
      u1: 0.534,
      v1: 0.510,
      widthMeters: 5.2,
      deckY: 2.8,
      covered: false,
      isBridge: true,
      hasWaterwheel: false,
    ),
    (
      id: 'bridge_central_covered',
      u0: 0.461014,
      v0: 0.567654,
      u1: 0.496101,
      v1: 0.571021,
      widthMeters: 6.2,
      deckY: 3.0,
      covered: true,
      isBridge: true,
      hasWaterwheel: false,
    ),
    (
      id: 'bridge_central_arched',
      u0: 0.384,
      v0: 0.653,
      u1: 0.412,
      v1: 0.671,
      widthMeters: 5.2,
      deckY: 2.8,
      covered: false,
      isBridge: true,
      hasWaterwheel: false,
    ),
    (
      id: 'bridge_little_khanbulak',
      u0: 0.326,
      v0: 0.726,
      u1: 0.356,
      v1: 0.746,
      widthMeters: 5.4,
      deckY: 2.6,
      covered: false,
      isBridge: true,
      hasWaterwheel: false,
    ),

    // --- EAST GORGE & EAST INNER HARBOR BRIDGES ---
    (
      id: 'bridge_gate_of_horizons',
      u0: 0.686,
      v0: 0.458,
      u1: 0.722,
      v1: 0.468,
      widthMeters: 5.8,
      deckY: 3.4,
      covered: false,
      isBridge: true,
      hasWaterwheel: false,
    ),
    (
      id: 'bridge_gate_of_duels',
      u0: 0.658,
      v0: 0.576,
      u1: 0.692,
      v1: 0.580,
      widthMeters: 6.2,
      deckY: 3.1,
      covered: false,
      isBridge: true,
      hasWaterwheel: false,
    ),
    (
      id: 'bridge_east_covered_arch',
      u0: 0.645224,
      v0: 0.660808,
      u1: 0.671076,
      v1: 0.687224,
      widthMeters: 6.4,
      deckY: 3.6,
      covered: true,
      isBridge: true,
      hasWaterwheel: false,
    ),
    (
      id: 'bridge_east_basin_mid',
      u0: 0.582,
      v0: 0.712,
      u1: 0.604,
      v1: 0.742,
      widthMeters: 5.2,
      deckY: 3.0,
      covered: false,
      isBridge: true,
      hasWaterwheel: false,
    ),
    (
      id: 'bridge_waterwheel',
      u0: 0.464,
      v0: 0.800,
      u1: 0.484,
      v1: 0.840,
      widthMeters: 7.2,
      deckY: 3.8,
      covered: true,
      isBridge: true,
      hasWaterwheel: true,
    ),

    // --- WOODEN HARBOR PIERS (3.2 m wide) ---
    (
      id: 'pier_peninsula_stem',
      u0: 0.296,
      v0: 0.862,
      u1: 0.303,
      v1: 0.873,
      widthMeters: 3.2,
      deckY: 0.72,
      covered: false,
      isBridge: false,
      hasWaterwheel: false,
    ),
    (
      id: 'pier_peninsula_crossbar',
      u0: 0.305,
      v0: 0.877,
      u1: 0.336,
      v1: 0.864,
      widthMeters: 3.2,
      deckY: 0.78,
      covered: false,
      isBridge: false,
      hasWaterwheel: false,
    ),
    (
      id: 'pier_north_torii',
      u0: 0.371,
      v0: 0.808,
      u1: 0.386,
      v1: 0.818,
      widthMeters: 3.2,
      deckY: 0.72,
      covered: false,
      isBridge: false,
      hasWaterwheel: false,
    ),
    (
      id: 'pier_east_dogleg_a',
      u0: 0.421,
      v0: 0.831,
      u1: 0.448,
      v1: 0.826,
      widthMeters: 3.2,
      deckY: 0.72,
      covered: false,
      isBridge: false,
      hasWaterwheel: false,
    ),
    (
      id: 'pier_east_dogleg_b',
      u0: 0.423,
      v0: 0.836,
      u1: 0.428,
      v1: 0.849,
      widthMeters: 3.2,
      deckY: 0.78,
      covered: false,
      isBridge: false,
      hasWaterwheel: false,
    ),
    (
      id: 'pier_south_dockland',
      u0: 0.416,
      v0: 0.892,
      u1: 0.408,
      v1: 0.874,
      widthMeters: 3.2,
      deckY: 0.72,
      covered: false,
      isBridge: false,
      hasWaterwheel: false,
    ),
    (
      id: 'pier_east_inner_north',
      u0: 0.514,
      v0: 0.770,
      u1: 0.546,
      v1: 0.760,
      widthMeters: 3.2,
      deckY: 0.72,
      covered: false,
      isBridge: false,
      hasWaterwheel: false,
    ),
    (
      id: 'pier_sw_outer_dock',
      u0: 0.1739,
      v0: 0.7708,
      u1: 0.1849,
      v1: 0.7798,
      widthMeters: 2.8,
      deckY: 0.62,
      covered: false,
      isBridge: false,
      hasWaterwheel: false,
    ),
  ];

  static const List<Tsuma2dGate> gates = [
    // Major Fortified City Gates (1:1 overlay-verified)
    (
      id: 'gate_of_tsuma_portal',
      kind: Tsuma2dGateKind.cityGate,
      u: 0.172,
      v: 0.548,
      widthMeters: 22.0,
      depthMeters: 8.8,
      heightMeters: 7.6,
      yawRadians: 0.86,
    ),
    (
      id: 'gate_west_inner_lane',
      kind: Tsuma2dGateKind.estateGate,
      u: 0.174,
      v: 0.527,
      widthMeters: 5.8,
      depthMeters: 2.6,
      heightMeters: 4.8,
      yawRadians: -0.35,
    ),
    (
      id: 'gate_of_horizons_portal',
      kind: Tsuma2dGateKind.cityGate,
      u: 0.6778,
      v: 0.4609,
      widthMeters: 12.0,
      depthMeters: 5.2,
      heightMeters: 8.2,
      yawRadians: 1.34,
    ),
    (
      id: 'gate_of_duels_portal',
      kind: Tsuma2dGateKind.cityGate,
      u: 0.652,
      v: 0.576,
      widthMeters: 12.0,
      depthMeters: 5.0,
      heightMeters: 8.0,
      yawRadians: 1.50,
    ),

    // Walled Compound & Estate Gates (1:1 overlay-verified)
    (
      id: 'gate_magistrate_main',
      kind: Tsuma2dGateKind.estateGate,
      u: 0.209,
      v: 0.452,
      widthMeters: 16.5,
      depthMeters: 7.6,
      heightMeters: 7.4,
      yawRadians: -0.10,
    ),
    (
      id: 'gate_kakita_se',
      kind: Tsuma2dGateKind.estateGate,
      u: 0.344,
      v: 0.553,
      widthMeters: 13.8,
      depthMeters: 8.4,
      heightMeters: 7.4,
      yawRadians: -0.35,
    ),
    (
      id: 'gate_red_lotus_south',
      kind: Tsuma2dGateKind.estateGate,
      u: 0.264,
      v: 0.567,
      widthMeters: 17.0,
      depthMeters: 6.0,
      heightMeters: 6.2,
      yawRadians: -0.18,
    ),
    (
      id: 'gate_academy_west',
      kind: Tsuma2dGateKind.estateGate,
      u: 0.76222,
      v: 0.62232,
      widthMeters: 8.6,
      depthMeters: 9.4,
      heightMeters: 11.4,
      yawRadians: -0.06,
    ),
    (
      id: 'gate_academy_south',
      kind: Tsuma2dGateKind.estateGate,
      u: 0.83070,
      v: 0.61934,
      widthMeters: 8.6,
      depthMeters: 8.0,
      heightMeters: 10.6,
      yawRadians: -0.06,
    ),
    (
      id: 'gate_se_docks_arch',
      kind: Tsuma2dGateKind.estateGate,
      u: 0.636,
      v: 0.774,
      widthMeters: 8.2,
      depthMeters: 3.8,
      heightMeters: 5.8,
      yawRadians: -0.35,
    ),

    // Sacred Torii Colonnade to Temple to Amaterasu (7 wide-pillar gates:
    // T1–T4 on flat Ground Level L0, T5–T7 ascending Staircase S1)
    (
      id: 'torii_amaterasu_1',
      kind: Tsuma2dGateKind.torii,
      u: 0.31770,
      v: 0.44141,
      widthMeters: 18.5,
      depthMeters: 3.35,
      heightMeters: 17.05,
      yawRadians: 0.9634,
    ),
    (
      id: 'torii_amaterasu_2',
      kind: Tsuma2dGateKind.torii,
      u: 0.32472,
      v: 0.43579,
      widthMeters: 18.5,
      depthMeters: 3.35,
      heightMeters: 17.05,
      yawRadians: 0.9634,
    ),
    (
      id: 'torii_amaterasu_3',
      kind: Tsuma2dGateKind.torii,
      u: 0.33174,
      v: 0.43017,
      widthMeters: 18.5,
      depthMeters: 3.35,
      heightMeters: 17.05,
      yawRadians: 0.9634,
    ),
    (
      id: 'torii_amaterasu_4',
      kind: Tsuma2dGateKind.torii,
      u: 0.34093,
      v: 0.42282,
      widthMeters: 18.5,
      depthMeters: 3.35,
      heightMeters: 17.05,
      yawRadians: 0.9634,
    ),
    (
      id: 'torii_amaterasu_5',
      kind: Tsuma2dGateKind.torii,
      u: 0.34741,
      v: 0.41763,
      widthMeters: 18.5,
      depthMeters: 3.35,
      heightMeters: 17.05,
      yawRadians: 0.9634,
    ),
    (
      id: 'torii_amaterasu_6',
      kind: Tsuma2dGateKind.torii,
      u: 0.35281,
      v: 0.41330,
      widthMeters: 18.5,
      depthMeters: 3.35,
      heightMeters: 17.05,
      yawRadians: 0.9634,
    ),
    (
      id: 'torii_amaterasu_7',
      kind: Tsuma2dGateKind.torii,
      u: 0.35821,
      v: 0.40898,
      widthMeters: 18.5,
      depthMeters: 3.35,
      heightMeters: 17.05,
      yawRadians: 0.9634,
    ),
    (
      id: 'torii_amaterasu_east',
      kind: Tsuma2dGateKind.torii,
      u: 0.43682,
      v: 0.36266,
      widthMeters: 9.45,
      depthMeters: 1.89,
      heightMeters: 8.10,
      yawRadians: 0.9634,
    ),
    // Shrine to the Fortunes Bridge Torii
    (
      id: 'torii_shrine_fortunes',
      kind: Tsuma2dGateKind.torii,
      u: 0.544,
      v: 0.468,
      widthMeters: 5.8,
      depthMeters: 1.3,
      heightMeters: 5.6,
      yawRadians: 1.32,
    ),
    // North Harbor Waterfront Torii (`grid_05`)
    (
      id: 'torii_north_harbor',
      kind: Tsuma2dGateKind.torii,
      u: 0.3737,
      v: 0.8050,
      widthMeters: 5.8,
      depthMeters: 1.2,
      heightMeters: 5.2,
      yawRadians: 0.394,
    ),
  ];

  static const List<Tsuma2dWallRun> walls = [
    // Town Magistrate's Estate West Garden Wall (zoom_magistrate_kakita)
    (
      id: 'wall_magistrate_west_garden',
      heightMeters: 3.2,
      thicknessMeters: 1.1,
      isStoneSeawall: false,
      pointsUV: [
        (0.168, 0.459),
        (0.138, 0.464),
        (0.133, 0.422),
        (0.154, 0.409),
      ],
    ),
    // Kakita Estate North & East Garden Wall (breaks cleanly at SE Gate)
    (
      id: 'wall_kakita_north_wall',
      heightMeters: 3.0,
      thicknessMeters: 1.0,
      isStoneSeawall: false,
      pointsUV: [(0.266, 0.484), (0.282, 0.482)],
    ),
    (
      id: 'wall_kakita_east_wall',
      heightMeters: 3.0,
      thicknessMeters: 1.0,
      isStoneSeawall: false,
      pointsUV: [(0.321, 0.476), (0.333, 0.478)],
    ),

    // Kakita Dueling Academy Perimeter & South Terrace Wall (`grid_06`,
    // `grid_07`)
    (
      id: 'wall_academy_west_south',
      heightMeters: 3.5,
      thicknessMeters: 1.2,
      isStoneSeawall: false,
      pointsUV: [
        (0.715899, 0.649856),
        (0.711899, 0.679856),
        (0.733899, 0.722856),
        (0.931899, 0.711856),
        (0.933899, 0.619856),
      ],
    ),
    (
      id: 'wall_academy_north_east',
      heightMeters: 3.5,
      thicknessMeters: 1.2,
      isStoneSeawall: false,
      pointsUV: [
        (0.738, 0.553),
        (0.864, 0.535),
        (0.928, 0.546),
        (0.930, 0.598),
      ],
    ),

    // Waterfront Stone Quay Retaining Walls (Harbor & East Inner Basin)
    (
      id: 'seawall_pagoda_peninsula',
      heightMeters: 0.96,
      thicknessMeters: 1.1,
      isStoneSeawall: true,
      pointsUV: [
        (0.246, 0.866),
        (0.292, 0.864),
        (0.334, 0.856),
        (0.352, 0.848),
      ],
    ),
    (
      id: 'seawall_north_harbor_quay',
      heightMeters: 0.96,
      thicknessMeters: 1.1,
      isStoneSeawall: true,
      pointsUV: [
        (0.332, 0.796),
        (0.366, 0.804),
        (0.412, 0.826),
        (0.448, 0.820),
      ],
    ),
    (
      id: 'seawall_east_inner_wharf',
      heightMeters: 0.96,
      thicknessMeters: 1.1,
      isStoneSeawall: true,
      pointsUV: [(0.506, 0.768), (0.548, 0.744), (0.578, 0.718)],
    ),
  ];

  static const List<Tsuma2dBoat> boats = [
    (
      id: 'boat_west_river_skiff',
      u: 0.276,
      v: 0.798,
      lengthMeters: 8.0,
      beamMeters: 2.0,
      yawRadians: 0.08,
      hasCabin: false,
      sailHeightMeters: 3.8,
    ),
    (
      id: 'boat_peninsula_south_skiff',
      u: 0.312,
      v: 0.868,
      lengthMeters: 10.5,
      beamMeters: 2.6,
      yawRadians: -0.18,
      hasCabin: false,
      sailHeightMeters: 6.2,
    ),
    (
      id: 'boat_central_merchant_sail',
      u: 0.402,
      v: 0.842,
      lengthMeters: 13.5,
      beamMeters: 3.4,
      yawRadians: 0.24,
      hasCabin: false,
      sailHeightMeters: 10.5,
    ),
    (
      id: 'boat_south_covered_barge',
      u: 0.356,
      v: 0.880,
      lengthMeters: 26.0,
      beamMeters: 5.0,
      yawRadians: -0.20,
      hasCabin: true,
      sailHeightMeters: 0.0,
    ),
    (
      id: 'boat_east_pier_skiff',
      u: 0.448,
      v: 0.834,
      lengthMeters: 7.0,
      beamMeters: 1.9,
      yawRadians: -0.35,
      hasCabin: false,
      sailHeightMeters: 2.8,
    ),
    (
      id: 'boat_sw_estuary_sail',
      u: 0.262,
      v: 0.912,
      lengthMeters: 16.0,
      beamMeters: 3.8,
      yawRadians: -0.15,
      hasCabin: false,
      sailHeightMeters: 11.2,
    ),
    (
      id: 'boat_east_inner_basin',
      u: 0.545,
      v: 0.768,
      lengthMeters: 11.0,
      beamMeters: 2.8,
      yawRadians: -0.52,
      hasCabin: false,
      sailHeightMeters: 7.5,
    ),
  ];

  static const List<Tsuma2dDistrictLabel> districtLabels = [
    (text: "TOWN MAGISTRATE'S ESTATE", u: 0.212, v: 0.376, isWater: false),
    (text: 'TEMPLE TO AMATERASU', u: 0.395, v: 0.448, isWater: false),
    (text: 'SHRINE TO THE FORTUNES', u: 0.588, v: 0.495, isWater: false),
    (text: 'GATE OF HORIZONS', u: 0.704, v: 0.422, isWater: false),
    (text: 'GATE OF TSUMA', u: 0.135, v: 0.592, isWater: false),
    (text: 'KAKITA ESTATE', u: 0.295, v: 0.472, isWater: false),
    (text: 'THE HOUSE OF THE RED LOTUS', u: 0.258, v: 0.580, isWater: false),
    (text: 'MANEKI NEKO BREWERY', u: 0.285, v: 0.658, isWater: false),
    (text: 'HOUSE OF THE LAUGHING CARP', u: 0.402, v: 0.648, isWater: false),
    (text: 'POISONED WATER SAKE HOUSE', u: 0.548, v: 0.656, isWater: false),
    (
      text: 'THE MERCHANT HOUSE OF THE EXOTIC',
      u: 0.436,
      v: 0.728,
      isWater: false,
    ),
    (text: 'LITTLE KHANBULAK', u: 0.312, v: 0.752, isWater: false),
    (text: 'GATE OF DUELS', u: 0.678, v: 0.625, isWater: false),
    (text: 'THE KAKITA DUELING ACADEMY', u: 0.818, v: 0.672, isWater: false),
    (text: 'DOCKS AND WAREHOUSES', u: 0.515, v: 0.905, isWater: false),
    (text: 'Tangu River', u: 0.365, v: 0.865, isWater: true),
    (text: 'West River', u: 0.125, v: 0.665, isWater: true),
    (text: 'Central Canal', u: 0.445, v: 0.618, isWater: true),
    (text: 'River Docks', u: 0.562, v: 0.748, isWater: true),
  ];

  static final List<(double, double, double)> _riverWest = [
    for (final p in riverWestUV)
      (mapUToX(p.$1), p.$3 * worldScale, mapVToZ(p.$2)),
  ];
  static final List<(double, double, double)> _shrineMoat = [
    for (final p in shrineMoatUV)
      (mapUToX(p.$1), p.$3 * worldScale, mapVToZ(p.$2)),
  ];
  static final List<(double, double, double)> _riverCentral = [
    for (final p in riverCentralCanalUV)
      (mapUToX(p.$1), p.$3 * worldScale, mapVToZ(p.$2)),
  ];
  static final List<(double, double, double)> _riverEast = [
    for (final p in riverEastUV)
      (mapUToX(p.$1), p.$3 * worldScale, mapVToZ(p.$2)),
  ];
  static final List<(double, double)> _harborPoly = [
    for (final p in harborBasinPolyUV) (mapUToX(p.$1), mapVToZ(p.$2)),
  ];

  static final List<(double, double, double, double, double, double)>
  _worldMountainSpires = [
    for (final s in mountainSpiresUV)
      (
        mapUToX(s.$1),
        mapVToZ(s.$2),
        s.$3 * spatialScale,
        s.$4 * spatialScale,
        s.$5 * spatialScale,
        s.$6,
      ),
  ];

  static List<(double, double, double, double, double, double)>
  get worldMountainSpires => _worldMountainSpires;

  static final List<(double, double, double, double, double)> _worldPlateaus = [
    for (final p in plateausUV)
      (
        mapUToX(p.$1),
        mapVToZ(p.$2),
        p.$3,
        p.$4 * spatialScale,
        p.$5 * spatialScale,
      ),
  ];

  static final List<
    ({double cx, double cz, double hw, double hd, double c, double s})
  >
  _worldBuildings = [
    for (final b in buildings) ..._decomposeBuildingClearance(b),
  ];

  static List<
    ({double cx, double cz, double hw, double hd, double c, double s})
  >
  _decomposeBuildingClearance(Tsuma2dBuilding b) {
    if (b.kind == Tsuma2dBuildingKind.skybridge) {
      return const [];
    }
    final pad = b.kind == Tsuma2dBuildingKind.pond ? 1.5 : 1.8;
    final cx = mapUToX(b.u);
    final cz = mapVToZ(b.v);
    final hw = b.widthMeters * 0.5;
    final hd = b.depthMeters * 0.5;
    final c = math.cos(b.yawRadians);
    final s = math.sin(b.yawRadians);

    ({double cx, double cz, double hw, double hd, double c, double s}) box(
      double lx,
      double lz,
      double subHw,
      double subHd,
    ) => (
      cx: cx + lx * c + lz * s,
      cz: cz - lx * s + lz * c,
      hw: subHw + pad,
      hd: subHd + pad,
      c: c,
      s: s,
    );

    switch (b.effectiveShape) {
      case Tsuma2dBuildingShape.rect:
      case Tsuma2dBuildingShape.circular:
        return [box(0, 0, hw, hd)];

      case Tsuma2dBuildingShape.lShape:
        final tA = b.wingThicknessA.clamp(
          2.5,
          math.max(2.5, b.depthMeters - 1.2),
        );
        final tB = b.wingThicknessB.clamp(
          2.5,
          math.max(2.5, b.widthMeters - 1.2),
        );
        final remH = b.depthMeters - tA;
        final flipX =
            (b.orientation == Tsuma2dOrientation.ne ||
                b.orientation == Tsuma2dOrientation.se ||
                b.orientation == Tsuma2dOrientation.east)
            ? -1.0
            : 1.0;
        final flipZ =
            (b.orientation == Tsuma2dOrientation.se ||
                b.orientation == Tsuma2dOrientation.sw ||
                b.orientation == Tsuma2dOrientation.south)
            ? -1.0
            : 1.0;
        return [
          box(0, (hd - tA * 0.5) * flipZ, hw, tA * 0.5),
          box(
            (-hw + tB * 0.5) * flipX,
            (-hd + remH * 0.5) * flipZ,
            tB * 0.5,
            remH * 0.5,
          ),
        ];

      case Tsuma2dBuildingShape.uShape:
        final open = b.orientation;
        if (open == Tsuma2dOrientation.east ||
            open == Tsuma2dOrientation.west) {
          final tA = b.wingThicknessA.clamp(
            2.5,
            math.max(2.5, b.widthMeters - 1.2),
          );
          final tB = b.wingThicknessB.clamp(
            2.5,
            math.max(2.5, b.depthMeters * 0.44),
          );
          final armLen = b.widthMeters - tA;
          final flipX = open == Tsuma2dOrientation.west ? 1.0 : -1.0;
          return [
            box((hw - tA * 0.5) * flipX, 0, tA * 0.5, hd),
            box(
              (-hw + armLen * 0.5) * flipX,
              hd - tB * 0.5,
              armLen * 0.5,
              tB * 0.5,
            ),
            box(
              (-hw + armLen * 0.5) * flipX,
              -hd + tB * 0.5,
              armLen * 0.5,
              tB * 0.5,
            ),
          ];
        }
        final tA = b.wingThicknessA.clamp(
          2.5,
          math.max(2.5, b.depthMeters - 1.2),
        );
        final tB = b.wingThicknessB.clamp(
          2.5,
          math.max(2.5, b.widthMeters * 0.44),
        );
        final armLen = b.depthMeters - tA;
        final flipZ = open == Tsuma2dOrientation.north ? -1.0 : 1.0;
        return [
          box(0, (hd - tA * 0.5) * flipZ, hw, tA * 0.5),
          box(
            -hw + tB * 0.5,
            (-hd + armLen * 0.5) * flipZ,
            tB * 0.5,
            armLen * 0.5,
          ),
          box(
            hw - tB * 0.5,
            (-hd + armLen * 0.5) * flipZ,
            tB * 0.5,
            armLen * 0.5,
          ),
        ];

      case Tsuma2dBuildingShape.tShape:
        final stem = b.orientation;
        if (stem == Tsuma2dOrientation.east ||
            stem == Tsuma2dOrientation.west) {
          final tA = b.wingThicknessA.clamp(
            2.5,
            math.max(2.5, b.widthMeters - 1.2),
          );
          final tB = b.wingThicknessB.clamp(
            2.5,
            math.max(2.5, b.depthMeters - 1.2),
          );
          final maxOff = math.max<double>(0, hd - tB * 0.5 - 0.5);
          final sz = b.stemOffset.clamp(-maxOff, maxOff);
          final stemLen = b.widthMeters - tA;
          final flipX = stem == Tsuma2dOrientation.west ? -1.0 : 1.0;
          return [
            box((-hw + tA * 0.5) * flipX, 0, tA * 0.5, hd),
            box((hw - stemLen * 0.5) * flipX, sz, stemLen * 0.5, tB * 0.5),
          ];
        }
        final tA = b.wingThicknessA.clamp(
          2.5,
          math.max(2.5, b.depthMeters - 1.2),
        );
        final tB = b.wingThicknessB.clamp(
          2.5,
          math.max(2.5, b.widthMeters - 1.2),
        );
        final maxOff = math.max<double>(0, hw - tB * 0.5 - 0.5);
        final sx = b.stemOffset.clamp(-maxOff, maxOff);
        final stemLen = b.depthMeters - tA;
        final flipZ = stem == Tsuma2dOrientation.north ? -1.0 : 1.0;
        return [
          box(0, (hd - tA * 0.5) * flipZ, hw, tA * 0.5),
          box(sx, (-hd + stemLen * 0.5) * flipZ, tB * 0.5, stemLen * 0.5),
        ];

      case Tsuma2dBuildingShape.courtyard:
        final tA = b.wingThicknessA.clamp(
          2.5,
          math.max(2.5, b.depthMeters * 0.42),
        );
        final tB = b.wingThicknessB.clamp(
          2.5,
          math.max(2.5, b.widthMeters * 0.42),
        );
        final innerH = math.max(0.5, b.depthMeters - 2 * tA);
        final out =
            <
              ({double cx, double cz, double hw, double hd, double c, double s})
            >[];
        void addH(double lzCenter, bool hasGap) {
          if (!hasGap || b.gateGapMeters <= 0.5) {
            out.add(box(0, lzCenter, hw, tA * 0.5));
            return;
          }
          final gap = b.gateGapMeters.clamp(
            1.0,
            math.max(1.0, b.widthMeters - 4),
          );
          final wingW = (b.widthMeters - gap) * 0.5;
          if (wingW > 0.4) {
            out
              ..add(box(-hw + wingW * 0.5, lzCenter, wingW * 0.5, tA * 0.5))
              ..add(box(hw - wingW * 0.5, lzCenter, wingW * 0.5, tA * 0.5));
          }
        }
        void addV(double lxCenter, bool hasGap) {
          if (!hasGap || b.gateGapMeters <= 0.5) {
            out.add(box(lxCenter, 0, tB * 0.5, innerH * 0.5));
            return;
          }
          final gap = b.gateGapMeters.clamp(1.0, math.max(1.0, innerH - 1.0));
          final wingH = (innerH - gap) * 0.5;
          if (wingH > 0.4) {
            out
              ..add(
                box(
                  lxCenter,
                  innerH * 0.5 - wingH * 0.5,
                  tB * 0.5,
                  wingH * 0.5,
                ),
              )
              ..add(
                box(
                  lxCenter,
                  -innerH * 0.5 + wingH * 0.5,
                  tB * 0.5,
                  wingH * 0.5,
                ),
              );
          }
        }
        addH(hd - tA * 0.5, b.gateSide == Tsuma2dOrientation.north);
        addH(-hd + tA * 0.5, b.gateSide == Tsuma2dOrientation.south);
        addV(-hw + tB * 0.5, b.gateSide == Tsuma2dOrientation.west);
        addV(hw - tB * 0.5, b.gateSide == Tsuma2dOrientation.east);
        return out;
    }
  }

  static final List<
    ({double cx, double cz, double rx, double rz, double c, double s})
  >
  _worldPlazas = [
    for (final p in plazas)
      (
        cx: mapUToX(p.u),
        cz: mapVToZ(p.v),
        rx: p.radiusXMeters * spatialScale,
        rz: p.radiusZMeters * spatialScale,
        c: math.cos(p.yawRadians),
        s: math.sin(p.yawRadians),
      ),
  ];

  static final List<(bool, List<(double, double, double)>)> _worldRoads = [
    for (final r in roads)
      (
        r.pavedStone,
        [
          for (final p in r.pointsUV)
            (mapUToX(p.$1), p.$3 * spatialScale, mapVToZ(p.$2)),
        ],
      ),
  ];

  static final List<
    ({double x0, double z0, double x1, double z1, double clearW})
  >
  _worldSpans = [
    for (final sp in spans)
      () {
        final ax = mapUToX(sp.u0);
        final az = mapVToZ(sp.v0);
        final bx = mapUToX(sp.u1);
        final bz = mapVToZ(sp.v1);
        final dx = bx - ax;
        final dz = bz - az;
        final len = math.sqrt(dx * dx + dz * dz);
        final ex = len > 1e-4 ? (dx / len) * 3.2 : 0.0;
        final ez = len > 1e-4 ? (dz / len) * 3.2 : 0.0;
        return (
          x0: ax - ex,
          z0: az - ez,
          x1: bx + ex,
          z1: bz + ez,
          clearW: sp.widthMeters * 0.5 + 3.8,
        );
      }(),
  ];

  static final List<({double halfClearance, List<(double, double)> pts})>
  _worldWalls = [
    for (final w in walls)
      (
        halfClearance:
            (w.id == 'wall_academy_west_south' ||
                w.id == 'wall_academy_north_east')
            ? 2.4
            : 1.3,
        pts: [for (final p in w.pointsUV) (mapUToX(p.$1), mapVToZ(p.$2))],
      ),
  ];

  static double _quintic(double t) {
    final c = t < 0 ? 0.0 : (t > 1 ? 1.0 : t);
    return c * c * c * (c * (c * 6 - 15) + 10);
  }

  static double _smoothstep(double e0, double e1, double x) {
    final t = ((x - e0) / (e1 - e0)).clamp(0.0, 1.0);
    return t * t * (3.0 - 2.0 * t);
  }

  static double _hash2(double x, double z) {
    final s = math.sin(x * 127.1 + z * 311.7) * 43758.5453123;
    return s - s.floorToDouble();
  }

  static double _valueNoise(double x, double z) {
    final ix = x.floorToDouble();
    final iz = z.floorToDouble();
    final fx = x - ix;
    final fz = z - iz;
    final ux = fx * fx * (3.0 - 2.0 * fx);
    final uz = fz * fz * (3.0 - 2.0 * fz);
    final a = _hash2(ix, iz);
    final b = _hash2(ix + 1, iz);
    final c = _hash2(ix, iz + 1);
    final d = _hash2(ix + 1, iz + 1);
    return (a + (b - a) * ux) + ((c + (d - c) * ux) - (a + (b - a) * ux)) * uz;
  }

  static double _fbm(double x, double z) {
    var acc = 0.0;
    var amp = 0.55;
    var freq = 1.0;
    for (var i = 0; i < 4; i++) {
      acc += (_valueNoise(x * freq, z * freq) * 2.0 - 1.0) * amp;
      freq *= 2.04;
      amp *= 0.48;
    }
    return acc;
  }

  static double _ridgedNoise(double x, double z) {
    var acc = 0.0;
    var amp = 0.58;
    var freq = 1.0;
    for (var i = 0; i < 4; i++) {
      final n = 1.0 - (_valueNoise(x * freq, z * freq) * 2.0 - 1.0).abs();
      acc += n * n * amp;
      freq *= 2.12;
      amp *= 0.50;
    }
    return acc;
  }

  static double _signedDistPolygon(
    double x,
    double z,
    List<(double, double)> poly,
  ) {
    var inside = false;
    var minDistSq = double.infinity;
    final n = poly.length;
    for (var i = 0, j = n - 1; i < n; j = i++) {
      final a = poly[j];
      final b = poly[i];
      if (((a.$2 > z) != (b.$2 > z)) &&
          (x < (b.$1 - a.$1) * (z - a.$2) / (b.$2 - a.$2 + 1e-12) + a.$1)) {
        inside = !inside;
      }
      final abx = b.$1 - a.$1;
      final abz = b.$2 - a.$2;
      final lenSq = abx * abx + abz * abz;
      final t = lenSq > 1e-6
          ? (((x - a.$1) * abx + (z - a.$2) * abz) / lenSq).clamp(0.0, 1.0)
          : 0.0;
      final dx = x - (a.$1 + abx * t);
      final dz = z - (a.$2 + abz * t);
      final dSq = dx * dx + dz * dz;
      if (dSq < minDistSq) {
        minDistSq = dSq;
      }
    }
    final dist = math.sqrt(minDistSq);
    return inside ? -dist : dist;
  }

  static double _signedDistChannel(
    double x,
    double z,
    List<(double, double, double)> pts,
  ) {
    var bestSigned = double.infinity;
    for (var i = 0; i < pts.length - 1; i++) {
      final a = pts[i];
      final b = pts[i + 1];
      final abx = b.$1 - a.$1;
      final abz = b.$3 - a.$3;
      final lenSq = abx * abx + abz * abz;
      final t = lenSq > 1e-6
          ? (((x - a.$1) * abx + (z - a.$3) * abz) / lenSq).clamp(0.0, 1.0)
          : 0.0;
      final dx = x - (a.$1 + abx * t);
      final dz = z - (a.$3 + abz * t);
      final dist = math.sqrt(dx * dx + dz * dz);
      final hw = a.$2 + (b.$2 - a.$2) * t;
      final signed = dist - hw;
      if (signed < bestSigned) {
        bestSigned = signed;
      }
    }
    return bestSigned;
  }

  static ({double signedDist, double bedDepth}) sampleWaterField(
    double x,
    double z,
  ) {
    final microWobble =
        0.24 * math.sin(x * 0.048 + z * 0.038) +
        0.14 * math.cos(z * 0.075 - x * 0.055);

    final dw = _signedDistChannel(x, z, _riverWest) + microWobble;
    final dm = _signedDistChannel(x, z, _shrineMoat) + microWobble;
    final dc = _signedDistChannel(x, z, _riverCentral) + microWobble;
    final de = _signedDistChannel(x, z, _riverEast) + microWobble;
    final db = _signedDistPolygon(x, z, _harborPoly) + microWobble;

    var dWater = dw;
    var depth = 2.60;
    if (dm < dWater) {
      dWater = dm;
      depth = 2.35;
    }
    if (dc < dWater) {
      dWater = dc;
      depth = 2.40;
    }
    if (de < dWater) {
      dWater = de;
      depth = 3.00;
    }
    if (db < dWater) {
      dWater = db;
      depth = 3.85;
    }

    final u = xToMapU(x);
    final v = zToMapV(z);
    if (u >= 0.09 && u <= 0.95 && v >= 0.22 && v <= 0.945) {
      return (signedDist: dWater, bedDepth: depth);
    }

    final regionalDist = CourtsOfStoneData.sampleRegionalWaterInTsumaLocal(
      x,
      z,
    );
    if (regionalDist < dWater) {
      return (
        signedDist: regionalDist,
        bedDepth: regionalDist < -60.0 ? 5.2 : 3.6,
      );
    }
    return (signedDist: dWater, bedDepth: depth);
  }

  static ({double roadFactor, double stoneFactor}) sampleRoadAndPlazaMask(
    double x,
    double z,
  ) {
    var road = 0.0;
    var stone = 0.0;

    for (final r in _worldRoads) {
      final pts = r.$2;
      for (var i = 0; i < pts.length - 1; i++) {
        final a = pts[i];
        final b = pts[i + 1];
        final abx = b.$1 - a.$1;
        final abz = b.$3 - a.$3;
        final lenSq = abx * abx + abz * abz;
        final t = lenSq > 1e-6
            ? (((x - a.$1) * abx + (z - a.$3) * abz) / lenSq).clamp(0.0, 1.0)
            : 0.0;
        final dx = x - (a.$1 + abx * t);
        final dz = z - (a.$3 + abz * t);
        final dist = math.sqrt(dx * dx + dz * dz);
        final hw = a.$2 + (b.$2 - a.$2) * t;
        if (dist < hw + 2.8) {
          final w = 1.0 - _smoothstep(hw - 0.8, hw + 2.6, dist);
          if (w > road) road = w;
          if (r.$1 && w > stone) stone = w;
        }
      }
    }

    for (final p in _worldPlazas) {
      final dx = x - p.cx;
      final dz = z - p.cz;
      final lx = dx * p.c - dz * p.s;
      final lz = dx * p.s + dz * p.c;
      final norm = math.sqrt(
        (lx * lx) / (p.rx * p.rx) + (lz * lz) / (p.rz * p.rz),
      );
      if (norm < 1.25) {
        final w = 1.0 - _smoothstep(0.78, 1.22, norm);
        if (w > road) road = w;
        if (w > stone) stone = w;
      }
    }

    final u = xToMapU(x);
    final v = zToMapV(z);
    final warpU = _fbm(x * 0.011 + 4.3, z * 0.011 - 2.1) * 0.015;
    final warpV = _fbm(x * 0.011 - 6.7, z * 0.011 + 5.4) * 0.015;
    final wu = u + warpU;
    final wv = v + warpV;
    final inWestTown =
        _smoothstep(0.132, 0.160, wu) *
        (1.0 - _smoothstep(0.336, 0.364, wu)) *
        _smoothstep(0.452, 0.478, wv) *
        (1.0 - _smoothstep(0.730, 0.768, wv));
    final inMagistrateCourt =
        _smoothstep(0.162, 0.186, wu) *
        (1.0 - _smoothstep(0.292, 0.316, wu)) *
        _smoothstep(0.378, 0.402, wv) *
        (1.0 - _smoothstep(0.460, 0.484, wv));
    final inCentralTown =
        _smoothstep(0.336, 0.368, wu) *
        (1.0 - _smoothstep(0.648, 0.676, wu)) *
        _smoothstep(0.494, 0.524, wv) *
        (1.0 - _smoothstep(0.800, 0.834, wv));
    final inSeDocksTown =
        _smoothstep(0.480, 0.512, wu) *
        (1.0 - _smoothstep(0.696, 0.728, wu)) *
        _smoothstep(0.732, 0.764, wv) *
        (1.0 - _smoothstep(0.870, 0.908, wv));
    final townFloor = math.max(
      math.max(inWestTown, inMagistrateCourt),
      math.max(inCentralTown * 0.90, inSeDocksTown * 0.86),
    );
    if (townFloor * 0.88 > road) {
      road = townFloor * 0.88;
    }

    if (Amaterasu2dLayout.isInsideAmaterasuCourtyard(x, z)) {
      road = 1.0;
      stone = 1.0;
    }

    return (roadFactor: road, stoneFactor: stone);
  }

  static double sampleElevation(double x, double z) {
    final northSlopeT = _quintic(
      ((z + 180.0 * worldScale) / (420.0 * worldScale)).clamp(0.0, 1.0),
    );
    final microRoll = _fbm(x * 0.012 + 3.1, z * 0.012 - 1.7) * 0.46;
    var landY = 1.45 + northSlopeT * 2.25 + microRoll;

    for (final p in _worldPlateaus) {
      final dx = (x - p.$1) / p.$4;
      final dz = (z - p.$2) / p.$5;
      final r = math.sqrt(dx * dx + dz * dz);
      if (r < 1.85) {
        final w = 1.0 - _quintic(((r - 0.62) / 1.18).clamp(0.0, 1.0));
        final target = p.$3 + microRoll * 0.22;
        if (target > landY) {
          landY = landY + (target - landY) * w;
        }
      }
    }

    final ridgeStrata = _ridgedNoise(x * 0.015 + 1.4, z * 0.015 + 2.7);
    final fineCrag = _ridgedNoise(x * 0.046 - 4.2, z * 0.046 + 0.9);
    var mountainH = 0.0;
    for (final sp in _worldMountainSpires) {
      final dx = (x - sp.$1) / sp.$4;
      final dz = (z - sp.$2) / sp.$5;
      final r2 = dx * dx + dz * dz;
      if (r2 < 4.4) {
        final falloff = math.exp(-r2 * sp.$6);
        final cragFactor = 0.70 + 0.44 * ridgeStrata + 0.16 * fineCrag;
        final peakY = sp.$3 * falloff * cragFactor;
        if (peakY > mountainH) {
          mountainH = peakY;
        }
      }
    }

    final farNorthT = _quintic(
      ((z - 250.0 * worldScale) / (160.0 * worldScale)).clamp(0.0, 1.0),
    );
    if (farNorthT > 0) {
      final backCurtain =
          farNorthT *
          (30.0 + 26.0 * ridgeStrata + 9.0 * math.sin(x * 0.012)) *
          worldScale;
      if (backCurtain > mountainH) {
        mountainH = backCurtain;
      }
    }
    final farSideT = _quintic(
      ((x.abs() - 340.0 * worldScale) / (160.0 * worldScale)).clamp(0.0, 1.0),
    );
    if (farSideT > 0 && z > -140.0 * worldScale) {
      final sideMask = _quintic(
        ((z + 140.0 * worldScale) / (210.0 * worldScale)).clamp(0.0, 1.0),
      );
      final sideHill =
          farSideT * sideMask * (16.0 + 14.0 * ridgeStrata) * worldScale;
      if (sideHill > mountainH) {
        mountainH = sideHill;
      }
    }
    landY += mountainH;

    landY = Amaterasu2dLayout.applyTwoLevelHillTerrain(x, z, landY);

    final cragDx = (x - mapUToX(0.205)) / (16.0 * worldScale);
    final cragDz = (z - mapVToZ(0.830)) / (12.0 * worldScale);
    final cragR2 = cragDx * cragDx + cragDz * cragDz;
    if (cragR2 < 2.2) {
      landY += 7.5 * math.exp(-cragR2 * 1.6) * (0.75 + 0.45 * fineCrag);
    }

    final marshDx = (x - mapUToX(0.795)) / (66.0 * worldScale);
    final marshDz = (z - mapVToZ(0.515)) / (34.0 * worldScale);
    final marshR2 = marshDx * marshDx + marshDz * marshDz;
    if (marshR2 < 1.8) {
      final marshW = 1.0 - _quintic((marshR2 / 1.8).clamp(0.0, 1.0));
      final marshY = 0.95 + 0.18 * _fbm(x * 0.032, z * 0.032);
      landY = landY + (marshY - landY) * (marshW * 0.72);
    }

    final southMarshV = zToMapV(z);
    if (southMarshV > 0.728 && x > mapUToX(0.705) && x < mapUToX(0.960)) {
      final sDx = (x - mapUToX(0.835)) / (78.0 * worldScale);
      final sDz = (z - mapVToZ(0.758)) / (24.0 * worldScale);
      final sR2 = sDx * sDx + sDz * sDz;
      if (sR2 < 1.8) {
        final vMask = _quintic(((southMarshV - 0.728) / 0.025).clamp(0.0, 1.0));
        final sW = (1.0 - _quintic((sR2 / 1.8).clamp(0.0, 1.0))) * vMask;
        final sTarget = math.max(
          1.35,
          1.65 + 0.15 * _fbm(x * 0.032, z * 0.032),
        );
        landY = landY + (sTarget - landY) * (sW * 0.68);
      }
    }

    final wf = sampleWaterField(x, z);
    final d = wf.signedDist;
    final bedNoise = 0.22 * _fbm(x * 0.048, z * 0.048);
    const bankSlopeWidth = 3.6 * worldScale;
    const shoalWidth = 3.8 * worldScale;

    if (d <= -shoalWidth) {
      final headwaterLift = (z > 130.0 * worldScale && x < -80.0 * worldScale)
          ? _quintic(
                  ((z - 130.0 * worldScale) / (90.0 * worldScale)).clamp(
                    0.0,
                    1.0,
                  ),
                ) *
                1.8
          : 0.0;
      return -wf.bedDepth + bedNoise + headwaterLift;
    }
    if (d < 0.0) {
      final t = _quintic((d + shoalWidth) / shoalWidth);
      final deepY = -wf.bedDepth + bedNoise;
      return deepY + (0.0 - deepY) * t;
    }
    if (d < bankSlopeWidth) {
      final t = _quintic(d / bankSlopeWidth);
      final bankCrown = math.min(landY, 1.30 + t * (landY - 1.30));
      return bankCrown * t;
    }

    return landY;
  }

  static bool isBlockedForFlora(double x, double z) {
    final bfr = Amaterasu2dLayout.xzToBaseFR(x, z);
    if ((bfr.f >= -45 && bfr.f <= 36 && bfr.r >= -54 && bfr.r <= 66) ||
        Amaterasu2dLayout.isInsideAmaterasuCourtyard(x, z)) {
      return true;
    }

    // Academy East Reflecting Pool & Zen Garden interior sand
    final cPool = math.cos(-0.06);
    final sPool = math.sin(-0.06);
    final pdx = x - mapUToX(0.890);
    final pdz = z - mapVToZ(0.594);
    if ((pdx * cPool - pdz * sPool).abs() <= 17.5 &&
        (pdx * sPool + pdz * cPool).abs() <= 15.5) {
      return true;
    }
    final zdx = x - mapUToX(0.876);
    final zdz = z - mapVToZ(0.664);
    if ((zdx * cPool - zdz * sPool).abs() <= 21.0 &&
        (zdx * sPool + zdz * cPool).abs() <= 16.0) {
      return true;
    }

    for (final b in _worldBuildings) {
      final dx = x - b.cx;
      final dz = z - b.cz;
      // Rotate into building frame matching 3D _addOrientedBox
      final lx = (dx * b.c - dz * b.s).abs();
      final lz = (dx * b.s + dz * b.c).abs();
      if (lx <= b.hw && lz <= b.hd) {
        return true;
      }
    }
    for (final r in _worldRoads) {
      final pts = r.$2;
      for (var i = 0; i < pts.length - 1; i++) {
        final a = pts[i];
        final b = pts[i + 1];
        final abx = b.$1 - a.$1;
        final abz = b.$3 - a.$3;
        final lenSq = abx * abx + abz * abz;
        final t = lenSq > 1e-6
            ? (((x - a.$1) * abx + (z - a.$3) * abz) / lenSq).clamp(0.0, 1.0)
            : 0.0;
        final dx = x - (a.$1 + abx * t);
        final dz = z - (a.$3 + abz * t);
        final hw = a.$2 + (b.$2 - a.$2) * t;
        if (dx * dx + dz * dz < (hw + 1.2) * (hw + 1.2)) {
          return true;
        }
      }
    }
    final rwPos = CourtsOfStoneData.tsumaLocalToWorld(x, z);
    for (final cr in CourtsOfStoneData.worldCosRoads) {
      if (rwPos.x < cr.minX ||
          rwPos.x > cr.maxX ||
          rwPos.z < cr.minZ ||
          rwPos.z > cr.maxZ) {
        continue;
      }
      final pts = cr.pts;
      for (var i = 0; i < pts.length - 1; i++) {
        final a = pts[i];
        final b = pts[i + 1];
        final abx = b.$1 - a.$1;
        final abz = b.$3 - a.$3;
        final lenSq = abx * abx + abz * abz;
        final t = lenSq > 1e-6
            ? (((rwPos.x - a.$1) * abx + (rwPos.z - a.$3) * abz) / lenSq).clamp(
                0.0,
                1.0,
              )
            : 0.0;
        final dx = rwPos.x - (a.$1 + abx * t);
        final dz = rwPos.z - (a.$3 + abz * t);
        if (dx * dx + dz * dz < 144.0) {
          return true;
        }
      }
    }
    for (final sp in _worldSpans) {
      final abx = sp.x1 - sp.x0;
      final abz = sp.z1 - sp.z0;
      final lenSq = abx * abx + abz * abz;
      final t = lenSq > 1e-6
          ? (((x - sp.x0) * abx + (z - sp.z0) * abz) / lenSq).clamp(0.0, 1.0)
          : 0.0;
      final dx = x - (sp.x0 + abx * t);
      final dz = z - (sp.z0 + abz * t);
      if (dx * dx + dz * dz < sp.clearW * sp.clearW) {
        return true;
      }
    }
    for (final w in _worldWalls) {
      final pts = w.pts;
      final clearSq = w.halfClearance * w.halfClearance;
      for (var i = 0; i < pts.length - 1; i++) {
        final a = pts[i];
        final b = pts[i + 1];
        final abx = b.$1 - a.$1;
        final abz = b.$2 - a.$2;
        final lenSq = abx * abx + abz * abz;
        final t = lenSq > 1e-6
            ? (((x - a.$1) * abx + (z - a.$2) * abz) / lenSq).clamp(0.0, 1.0)
            : 0.0;
        final dx = x - (a.$1 + abx * t);
        final dz = z - (a.$2 + abz * t);
        if (dx * dx + dz * dz < clearSq) {
          return true;
        }
      }
    }
    return false;
  }

  static List<Tsuma2dFlora> generateFloraPlacements() {
    final placements = <Tsuma2dFlora>[];
    final rng = math.Random(16030709);

    void addIfValid({
      required Tsuma2dFloraKind kind,
      required double x,
      required double z,
      required double minY,
      required double maxY,
      required double scale,
      double maxSlope = 0.55,
      double minWaterDist = 3.2,
    }) {
      if (x.abs() > mapSpanX * 0.78 || z.abs() > mapSpanZ * 0.78) {
        return;
      }
      final wf = sampleWaterField(x, z);
      if (wf.signedDist < minWaterDist) return;
      if (isBlockedForFlora(x, z)) return;
      final minSpacing = kind == Tsuma2dFloraKind.reeds ? 2.6 : 4.2;
      final minSpacingSq = minSpacing * minSpacing;
      for (final existing in placements) {
        if (existing.kind == Tsuma2dFloraKind.crag) continue;
        final dx = existing.x - x;
        final dz = existing.z - z;
        if (dx * dx + dz * dz < minSpacingSq) return;
      }
      final y = sampleElevation(x, z);
      if (y < minY || y > maxY) return;
      final gx = sampleElevation(x + 1.5, z) - y;
      final gz = sampleElevation(x, z + 1.5) - y;
      final slope = math.sqrt(gx * gx + gz * gz) / 1.5;
      if (slope > maxSlope) return;
      placements.add((
        id: '${kind.name}_${placements.length}',
        kind: kind,
        x: x,
        y: 0,
        z: z,
        yaw: rng.nextDouble() * math.pi * 2,
        scale: scale,
      ));
    }

    for (final c in heroCragsUV) {
      final cx = mapUToX(c.$1);
      final cz = mapVToZ(c.$2);
      placements.add((
        id: 'crag_${placements.length}',
        kind: Tsuma2dFloraKind.crag,
        x: cx,
        y: 0,
        z: cz,
        yaw: c.$4,
        scale: c.$3 * spatialScale,
      ));
    }

    for (final p in curatedGardenPinesUV) {
      addIfValid(
        kind: Tsuma2dFloraKind.pine,
        x: mapUToX(p.$1),
        z: mapVToZ(p.$2),
        minY: 0.5,
        maxY: 28,
        scale: p.$3,
        maxSlope: 0.65,
        minWaterDist: 2.6,
      );
    }

    for (final g in pineGrovesUV) {
      final gx = mapUToX(g.$1);
      final gz = mapVToZ(g.$2);
      for (var i = 0; i < g.$3; i++) {
        final ang = rng.nextDouble() * math.pi * 2;
        final rad = math.sqrt(rng.nextDouble()) * g.$4 * spatialScale;
        addIfValid(
          kind: Tsuma2dFloraKind.pine,
          x: gx + math.cos(ang) * rad,
          z: gz + math.sin(ang) * rad,
          minY: 1,
          maxY: 56 * spatialScale,
          scale: 10.0 + rng.nextDouble() * 5.6,
          maxSlope: 0.68,
        );
      }
    }

    for (final p in peninsulaPinesUV) {
      addIfValid(
        kind: Tsuma2dFloraKind.pine,
        x: mapUToX(p.$1),
        z: mapVToZ(p.$2),
        minY: 0.6,
        maxY: 10,
        scale: p.$3,
        minWaterDist: 2.6,
      );
    }

    for (final b in curatedBlossomsUV) {
      addIfValid(
        kind: Tsuma2dFloraKind.blossom,
        x: mapUToX(b.$1),
        z: mapVToZ(b.$2),
        minY: 0.5,
        maxY: 24,
        scale: b.$3,
        maxSlope: 0.52,
        minWaterDist: 2.6,
      );
    }

    for (final b in blossomGrovesUV) {
      final bx = mapUToX(b.$1);
      final bz = mapVToZ(b.$2);
      for (var i = 0; i < b.$3; i++) {
        final ang = rng.nextDouble() * math.pi * 2;
        final rad = math.sqrt(rng.nextDouble()) * b.$4 * spatialScale;
        addIfValid(
          kind: Tsuma2dFloraKind.blossom,
          x: bx + math.cos(ang) * rad,
          z: bz + math.sin(ang) * rad,
          minY: 0.8,
          maxY: 24,
          scale: 8.8 + rng.nextDouble() * 3.8,
          maxSlope: 0.52,
        );
      }
    }

    for (final w in willowSpotsUV) {
      addIfValid(
        kind: Tsuma2dFloraKind.willow,
        x: mapUToX(w.$1),
        z: mapVToZ(w.$2),
        minY: 0.5,
        maxY: 6.5,
        scale: 9.2 + rng.nextDouble() * 3.4,
        maxSlope: 0.52,
        minWaterDist: 2.6,
      );
    }

    for (final r in reedsSpotsUV) {
      addIfValid(
        kind: Tsuma2dFloraKind.reeds,
        x: mapUToX(r.$1),
        z: mapVToZ(r.$2),
        minY: 0.2,
        maxY: 12,
        scale: 3.6 + rng.nextDouble() * 1.8,
        maxSlope: 0.70,
        minWaterDist: 2,
      );
    }

    return placements;
  }
}
