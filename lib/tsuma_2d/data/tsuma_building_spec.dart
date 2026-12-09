enum Tsuma2dBuildingKind {
  house,
  landmark,
  sacred,
  monument,
  wallConnector,
  skybridge,
  pond,
}

enum Tsuma2dBuildingShape { rect, circular, lShape, uShape, tShape, courtyard }

enum Tsuma2dOrientation { nw, ne, se, sw, north, south, east, west }

class Tsuma2dBuilding {
  const new({
    required this.id,
    required this.district,
    required this.kind,
    required this.u,
    required this.v,
    required this.widthMeters,
    required this.depthMeters,
    required this.yawRadians,
    required this.wallHeightMeters,
    required this.roofHeightMeters,
    this.tiers = 1,
    this.circular = false,
    this.shape = Tsuma2dBuildingShape.rect,
    this.orientation = Tsuma2dOrientation.nw,
    this.wingThicknessA = 7.5,
    this.wingThicknessB = 7.5,
    this.stemOffset = 0,
    this.gateSide,
    this.gateGapMeters = 0,
    this.quadrant = '',
    this.allowWaterOverhang = false,
    this.roofLitColor,
    this.roofShadeColor,
    this.wallColor,
  });

  final String id;
  final String district;
  final Tsuma2dBuildingKind kind;
  final double u;
  final double v;

  /// Full width along local X in true 1:1 world meters.
  final double widthMeters;

  /// Full depth along local Z in true 1:1 world meters.
  final double depthMeters;
  final double yawRadians;
  final double wallHeightMeters;
  final double roofHeightMeters;
  final int tiers;
  final bool circular;
  final Tsuma2dBuildingShape shape;
  final Tsuma2dOrientation orientation;

  /// Depth of primary / horizontal bar in world meters (for composite shapes).
  final double wingThicknessA;

  /// Width of secondary / vertical bar in world meters (for composite shapes).
  final double wingThicknessB;

  /// Shift of T-shape projecting stem along crossbar in world meters.
  final double stemOffset;

  /// Optional entrance gap side on hollow courtyard buildings.
  final Tsuma2dOrientation? gateSide;

  /// Width of entrance gap on [gateSide] in world meters.
  final double gateGapMeters;

  /// Quadrant id (`q1`..`q8`) owning this building.
  final String quadrant;
  final bool allowWaterOverhang;
  final int? roofLitColor;
  final int? roofShadeColor;
  final int? wallColor;

  Tsuma2dBuildingShape get effectiveShape =>
      circular ? Tsuma2dBuildingShape.circular : shape;
}
