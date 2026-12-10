import 'package:kage_no_machi/tsuma_2d/data/tsuma_building_spec.dart';

enum TsumaCardinalFace { southFront, northRear, westLeft, eastRight }

enum TsumaAxis { x, z }

enum TsumaPlinthKind {
  none,
  flatAshlarCurb,
  coursedIshigaki,
  dressedAshlarKidan,
  timberDeck,
}

enum TsumaWallKind {
  timberPlaster,
  fortifiedDozo,
  batteredNurigomeBastion,
  openColonnade,
}

enum TsumaWainscotKind { none, verticalPlank, cofferedDado }

enum TsumaBayKind {
  solidPlaster,
  koshiWindow,
  continuousRenjiRibbon,
  shojiScreen,
  amadoShutter,
  mushaMadoVent,
  samaLoophole,
  portalIronStrapped,
  portalCraneCoffered,
  portalFortressStudded,
  portalPlainTimber,
  openColonnade,
}

enum TsumaRoofKind {
  mokoshiSkirt,
  hisashiPent,
  irimoya,
  yosemune,
  hogyoOctagonal,
  rooflessOpen,
}

enum TsumaGableCraft { none, kingPostGegyo, ornateKaerumata }

enum TsumaFinialKind { none, onigawara, shachihoko, bronzeHouju }

enum TsumaFloorMaterial {
  tatami,
  polishedCedar,
  dressedFlagstone,
  domaEarth,
  stairVoid,
}

enum TsumaPartitionKind {
  solidPlaster,
  fusumaSliding,
  shojiSliding,
  koshiGrille,
  openKamachiStep,
}

enum TsumaStairCheekStyle { none, slopedStoneCheek, steppedStoneCheek }

enum TsumaYardGroundKind {
  rakedGravel,
  whiteShirakawaGravel,
  packedEarth,
  mossTurf,
}

class TsumaPlinthSpec {
  const new({
    required this.kind,
    required this.heightMeters,
    this.batterMeters = 0.12,
    this.courses = 3,
    this.copingOverhangMeters = 0.10,
    this.stoneColor = 0xFFA9A08C,
    this.isIrregularRubble = false,
    this.hasBalustrade = false,
  });

  final TsumaPlinthKind kind;
  final double heightMeters;
  final double batterMeters;
  final int courses;
  final double copingOverhangMeters;
  final int stoneColor;
  final bool isIrregularRubble;
  final bool hasBalustrade;
}

class TsumaExteriorStairSpec {
  const new({
    required this.face,
    required this.widthMeters,
    required this.runDepthMeters,
    required this.riseMeters,
    required this.treadCount,
    required this.cheekStyle,
    this.centerOffsetMeters = 0.0,
    this.recessedIntoPlinth = false,
  });

  final TsumaCardinalFace face;
  final double centerOffsetMeters;
  final double widthMeters;
  final double runDepthMeters;
  final double riseMeters;
  final int treadCount;
  final TsumaStairCheekStyle cheekStyle;
  final bool recessedIntoPlinth;
}

class TsumaBaySpec {
  const new({
    required this.kind,
    this.widthFraction = 1.0,
    this.sillFrac = 0.34,
    this.headFrac = 0.80,
    this.barCount = 6,
    this.hasCarvedHeader = false,
  });

  final TsumaBayKind kind;
  final double widthFraction;
  final double sillFrac;
  final double headFrac;
  final int barCount;
  final bool hasCarvedHeader;
}

class TsumaEngawaSpec {
  const new({
    required this.face,
    required this.depthMeters,
    this.hasBalustrade = false,
  });

  final TsumaCardinalFace face;
  final double depthMeters;
  final bool hasBalustrade;
}

class TsumaRoofSpec {
  const new({
    required this.kind,
    required this.riseMeters,
    required this.eaveOverhangX,
    required this.eaveOverhangZ,
    this.soriLiftMeters = 0.34,
    this.ridgeAxis = TsumaAxis.x,
    this.ridgeFrac = 0.68,
    this.gableCraft = TsumaGableCraft.kingPostGegyo,
    this.finial = TsumaFinialKind.onigawara,
    this.hasPlasterBoxRidge = false,
    this.sides = 8,
    this.litColor = 0xFF4F6978,
    this.shadeColor = 0xFF344854,
  });

  final TsumaRoofKind kind;
  final double riseMeters;
  final double eaveOverhangX;
  final double eaveOverhangZ;
  final double soriLiftMeters;
  final TsumaAxis ridgeAxis;
  final double ridgeFrac;
  final TsumaGableCraft gableCraft;
  final TsumaFinialKind finial;
  final bool hasPlasterBoxRidge;
  final int sides;
  final int litColor;
  final int shadeColor;
}

class TsumaFloorZone {
  const new({
    required this.label,
    required this.uMin,
    required this.vMin,
    required this.uMax,
    required this.vMax,
    required this.material,
    this.elevationOffsetMeters = 0.0,
    this.grainAxis = TsumaAxis.x,
  });

  final String label;
  final double uMin;
  final double vMin;
  final double uMax;
  final double vMax;
  final TsumaFloorMaterial material;
  final double elevationOffsetMeters;
  final TsumaAxis grainAxis;
}

class TsumaRaisedPlatform {
  const new({
    required this.label,
    required this.uMin,
    required this.vMin,
    required this.uMax,
    required this.vMax,
    required this.riseMeters,
    required this.material,
    this.isAlcove = false,
  });

  final String label;
  final double uMin;
  final double vMin;
  final double uMax;
  final double vMax;
  final double riseMeters;
  final TsumaFloorMaterial material;
  final bool isAlcove;
}

class TsumaInteriorPartition {
  const new({
    required this.u0,
    required this.v0,
    required this.u1,
    required this.v1,
    required this.kind,
    this.thicknessMeters = 0.22,
    this.doorCenterFrac = 0.5,
    this.doorWidthMeters = 1.6,
  });

  final double u0;
  final double v0;
  final double u1;
  final double v1;
  final TsumaPartitionKind kind;
  final double thicknessMeters;
  final double? doorCenterFrac;
  final double doorWidthMeters;
}

class TsumaInteriorColumn {
  const new({required this.u, required this.v, this.sizeMeters = 0.30});

  final double u;
  final double v;
  final double sizeMeters;
}

class TsumaInteriorStair {
  const new({
    required this.uMin,
    required this.vMin,
    required this.uMax,
    required this.vMax,
    required this.ascentAxis,
    this.treadCount = 12,
    this.hasCurbRail = true,
  });

  final double uMin;
  final double vMin;
  final double uMax;
  final double vMax;
  final TsumaAxis ascentAxis;
  final int treadCount;
  final bool hasCurbRail;
}

/// Pure architectural cutaway spaces (strictly zero furniture or loose props).
class TsumaInteriorCutaway {
  const new({
    required this.floorZones,
    this.raisedPlatforms = const [],
    this.partitions = const [],
    this.columns = const [],
    this.stairs = const [],
    this.nearCutHeightMeters = 0.40,
    this.farCutHeightMeters = 1.48,
  });

  final List<TsumaFloorZone> floorZones;
  final List<TsumaRaisedPlatform> raisedPlatforms;
  final List<TsumaInteriorPartition> partitions;
  final List<TsumaInteriorColumn> columns;
  final List<TsumaInteriorStair> stairs;
  final double nearCutHeightMeters;
  final double farCutHeightMeters;
}

class TsumaStoryTier {
  const new({
    required this.tierIndex,
    required this.widthMeters,
    required this.depthMeters,
    required this.wallHeightMeters,
    required this.wallThicknessMeters,
    required this.wallKind,
    required this.wainscotKind,
    required this.facades,
    required this.roof,
    this.wainscotFrac = 0.30,
    this.wallBatterMeters = 0.0,
    this.hasIntermediatePosts = true,
    this.timberColor = 0xFF42352A,
    this.plasterColor = 0xFFEAE2CE,
    this.engawas = const [],
    this.interior,
  });

  final int tierIndex;
  final double widthMeters;
  final double depthMeters;
  final double wallHeightMeters;
  final double wallThicknessMeters;
  final TsumaWallKind wallKind;
  final TsumaWainscotKind wainscotKind;
  final double wainscotFrac;
  final double wallBatterMeters;
  final bool hasIntermediatePosts;
  final int timberColor;
  final int plasterColor;
  final List<TsumaEngawaSpec> engawas;
  final Map<TsumaCardinalFace, List<TsumaBaySpec>> facades;
  final TsumaRoofSpec roof;
  final TsumaInteriorCutaway? interior;
}

class TsumaBuildingArchitecture {
  const new({
    required this.buildingId,
    required this.plinth,
    required this.tiers,
    this.exteriorStairs = const [],
    this.isWingArchetype = false,
  });

  final String buildingId;
  final TsumaPlinthSpec plinth;
  final List<TsumaStoryTier> tiers;
  final List<TsumaExteriorStairSpec> exteriorStairs;
  final bool isWingArchetype;
}

class TsumaYardWalkway {
  const new({
    required this.id,
    required this.widthMeters,
    required this.pointsUV,
    this.isSteppingStones = false,
  });

  final String id;
  final double widthMeters;
  final List<(double, double)> pointsUV;
  final bool isSteppingStones;
}

class TsumaCompoundYard {
  const new({
    required this.id,
    required this.groundKind,
    required this.boundaryUV,
    this.walkways = const [],
    this.hasStoneCurb = true,
  });

  final String id;
  final TsumaYardGroundKind groundKind;
  final List<(double, double)> boundaryUV;
  final List<TsumaYardWalkway> walkways;
  final bool hasStoneCurb;
}

abstract final class TsumaArchitectureRegistry {
  static const int _slateLit = 0xFF4F6978;
  static const int _slateShade = 0xFF344854;
  static const int _keepSlateLit = 0xFF415B72;
  static const int _keepSlateShade = 0xFF2B3E50;
  static const int _cedarLit = 0xFF8C6E52;
  static const int _cedarShade = 0xFF644D39;

  static const TsumaBaySpec _koshi = TsumaBaySpec(
    kind: TsumaBayKind.koshiWindow,
  );
  static const TsumaBaySpec _solid = TsumaBaySpec(
    kind: TsumaBayKind.solidPlaster,
  );
  static const TsumaBaySpec _shoji = TsumaBaySpec(
    kind: TsumaBayKind.shojiScreen,
  );
  static const TsumaBaySpec _amado = TsumaBaySpec(
    kind: TsumaBayKind.amadoShutter,
  );
  static const TsumaBaySpec _renji = TsumaBaySpec(
    kind: TsumaBayKind.continuousRenjiRibbon,
    sillFrac: 0.28,
    headFrac: 0.74,
    barCount: 8,
  );
  static const TsumaBaySpec _musha = TsumaBaySpec(
    kind: TsumaBayKind.mushaMadoVent,
    sillFrac: 0.56,
    barCount: 5,
  );
  static const TsumaBaySpec _sama = TsumaBaySpec(
    kind: TsumaBayKind.samaLoophole,
    headFrac: 0.52,
    widthFraction: 0.42,
  );

  static final Map<String, TsumaBuildingArchitecture> _heroes = {
    // 1. Town Magistrate Hall of Judgment: 1+5+1 X-setback, flush 2-bay sides,
    // coffered dado, sloped front stair + stepped rear stair, shirasu + dais.
    'magistrate_main_hall': const TsumaBuildingArchitecture(
      buildingId: 'magistrate_main_hall',
      plinth: TsumaPlinthSpec(
        kind: TsumaPlinthKind.coursedIshigaki,
        heightMeters: 1.05,
        batterMeters: 0.18,
      ),
      exteriorStairs: [
        TsumaExteriorStairSpec(
          face: TsumaCardinalFace.southFront,
          widthMeters: 5.2,
          runDepthMeters: 1.5,
          riseMeters: 1.05,
          treadCount: 5,
          cheekStyle: TsumaStairCheekStyle.slopedStoneCheek,
        ),
        TsumaExteriorStairSpec(
          face: TsumaCardinalFace.northRear,
          widthMeters: 3.4,
          runDepthMeters: 0.95,
          riseMeters: 1.05,
          treadCount: 4,
          cheekStyle: TsumaStairCheekStyle.steppedStoneCheek,
        ),
      ],
      tiers: [
        TsumaStoryTier(
          tierIndex: 0,
          widthMeters: 29,
          depthMeters: 10.8,
          wallHeightMeters: 3.85,
          wallThicknessMeters: 0.38,
          wallKind: TsumaWallKind.timberPlaster,
          wainscotKind: TsumaWainscotKind.cofferedDado,
          facades: {
            TsumaCardinalFace.southFront: [
              TsumaBaySpec(
                kind: TsumaBayKind.solidPlaster,
                widthFraction: 0.52,
              ),
              _koshi,
              _koshi,
              TsumaBaySpec(
                kind: TsumaBayKind.portalIronStrapped,
                widthFraction: 1.18,
                headFrac: 0.72,
                hasCarvedHeader: true,
              ),
              _koshi,
              _koshi,
              TsumaBaySpec(
                kind: TsumaBayKind.solidPlaster,
                widthFraction: 0.52,
              ),
            ],
            TsumaCardinalFace.northRear: [
              TsumaBaySpec(
                kind: TsumaBayKind.solidPlaster,
                widthFraction: 0.52,
              ),
              _koshi,
              _koshi,
              TsumaBaySpec(
                kind: TsumaBayKind.portalPlainTimber,
                widthFraction: 1.18,
                headFrac: 0.68,
              ),
              _koshi,
              _koshi,
              TsumaBaySpec(
                kind: TsumaBayKind.solidPlaster,
                widthFraction: 0.52,
              ),
            ],
            TsumaCardinalFace.westLeft: [_koshi, _koshi],
            TsumaCardinalFace.eastRight: [_koshi, _koshi],
          },
          roof: TsumaRoofSpec(
            kind: TsumaRoofKind.mokoshiSkirt,
            riseMeters: 1.30,
            eaveOverhangX: 1.65,
            eaveOverhangZ: 1.35,
          ),
          interior: TsumaInteriorCutaway(
            floorZones: [
              TsumaFloorZone(
                label: 'West Clerks Tatami',
                uMin: 0.08,
                vMin: 0.02,
                uMax: 0.40,
                vMax: 0.98,
                material: TsumaFloorMaterial.tatami,
              ),
              TsumaFloorZone(
                label: 'West Hisashi Cedar',
                uMin: 0.02,
                vMin: 0.02,
                uMax: 0.08,
                vMax: 0.98,
                material: TsumaFloorMaterial.polishedCedar,
                grainAxis: TsumaAxis.z,
              ),
              TsumaFloorZone(
                label: 'Shirasu Petition Dock',
                uMin: 0.40,
                vMin: 0.02,
                uMax: 0.60,
                vMax: 0.46,
                material: TsumaFloorMaterial.dressedFlagstone,
                elevationOffsetMeters: -0.22,
              ),
              TsumaFloorZone(
                label: 'Central Court',
                uMin: 0.40,
                vMin: 0.46,
                uMax: 0.60,
                vMax: 0.98,
                material: TsumaFloorMaterial.tatami,
              ),
              TsumaFloorZone(
                label: 'East Bailiff Cedar',
                uMin: 0.60,
                vMin: 0.02,
                uMax: 0.92,
                vMax: 0.98,
                material: TsumaFloorMaterial.polishedCedar,
              ),
              TsumaFloorZone(
                label: 'East Hisashi Gallery',
                uMin: 0.92,
                vMin: 0.02,
                uMax: 0.98,
                vMax: 0.98,
                material: TsumaFloorMaterial.polishedCedar,
                grainAxis: TsumaAxis.z,
              ),
            ],
            raisedPlatforms: [
              TsumaRaisedPlatform(
                label: 'Judicial Jodan Dais',
                uMin: 0.40,
                vMin: 0.58,
                uMax: 0.60,
                vMax: 0.96,
                riseMeters: 0.28,
                material: TsumaFloorMaterial.tatami,
              ),
              TsumaRaisedPlatform(
                label: 'North Tokonoma Niche',
                uMin: 0.24,
                vMin: 0.86,
                uMax: 0.34,
                vMax: 0.98,
                riseMeters: 0.20,
                material: TsumaFloorMaterial.polishedCedar,
                isAlcove: true,
              ),
            ],
            partitions: [
              TsumaInteriorPartition(
                u0: 0.08,
                v0: 0.02,
                u1: 0.08,
                v1: 0.98,
                kind: TsumaPartitionKind.fusumaSliding,
                thicknessMeters: 0.14,
              ),
              TsumaInteriorPartition(
                u0: 0.40,
                v0: 0.02,
                u1: 0.40,
                v1: 0.98,
                kind: TsumaPartitionKind.koshiGrille,
                thicknessMeters: 0.18,
                doorCenterFrac: 0.72,
              ),
              TsumaInteriorPartition(
                u0: 0.60,
                v0: 0.02,
                u1: 0.60,
                v1: 0.98,
                kind: TsumaPartitionKind.koshiGrille,
                thicknessMeters: 0.18,
                doorCenterFrac: 0.72,
              ),
              TsumaInteriorPartition(
                u0: 0.92,
                v0: 0.02,
                u1: 0.92,
                v1: 0.98,
                kind: TsumaPartitionKind.fusumaSliding,
                thicknessMeters: 0.14,
              ),
              TsumaInteriorPartition(
                u0: 0.40,
                v0: 0.58,
                u1: 0.60,
                v1: 0.58,
                kind: TsumaPartitionKind.openKamachiStep,
                thicknessMeters: 0.24,
                doorCenterFrac: null,
              ),
            ],
            columns: [
              TsumaInteriorColumn(u: 0.24, v: 0.50),
              TsumaInteriorColumn(u: 0.40, v: 0.50),
              TsumaInteriorColumn(u: 0.60, v: 0.50),
              TsumaInteriorColumn(u: 0.76, v: 0.50),
            ],
            stairs: [
              TsumaInteriorStair(
                uMin: 0.80,
                vMin: 0.62,
                uMax: 0.90,
                vMax: 0.94,
                ascentAxis: TsumaAxis.z,
                treadCount: 14,
              ),
            ],
          ),
        ),
        TsumaStoryTier(
          tierIndex: 1,
          widthMeters: 24.4,
          depthMeters: 10.8,
          wallHeightMeters: 2.75,
          wallThicknessMeters: 0.34,
          wallKind: TsumaWallKind.timberPlaster,
          wainscotKind: TsumaWainscotKind.none,
          facades: {
            TsumaCardinalFace.southFront: [
              _koshi,
              _koshi,
              _koshi,
              _koshi,
              _koshi,
            ],
            TsumaCardinalFace.northRear: [
              _koshi,
              _koshi,
              _koshi,
              _koshi,
              _koshi,
            ],
            TsumaCardinalFace.westLeft: [_koshi, _koshi],
            TsumaCardinalFace.eastRight: [_koshi, _koshi],
          },
          roof: TsumaRoofSpec(
            kind: TsumaRoofKind.irimoya,
            riseMeters: 4.10,
            eaveOverhangX: 1.55,
            eaveOverhangZ: 1.35,
            ridgeFrac: 0.72,
          ),
        ),
      ],
    ),

    // 2. Magistrate Citadel Watchtower: square 9.5m footprint with battered
    // rubble plinth, front-only recessed stair, blind dozo ground, north hatch,
    // and directional irimoya roof with twin shachihoko finials.
    'magistrate_watchtower': const TsumaBuildingArchitecture(
      buildingId: 'magistrate_watchtower',
      plinth: TsumaPlinthSpec(
        kind: TsumaPlinthKind.coursedIshigaki,
        heightMeters: 1.45,
        batterMeters: 0.28,
        courses: 4,
        copingOverhangMeters: 0.08,
        isIrregularRubble: true,
      ),
      exteriorStairs: [
        TsumaExteriorStairSpec(
          face: TsumaCardinalFace.southFront,
          widthMeters: 3.2,
          runDepthMeters: 1.1,
          riseMeters: 1.45,
          treadCount: 4,
          cheekStyle: TsumaStairCheekStyle.slopedStoneCheek,
          recessedIntoPlinth: true,
        ),
      ],
      tiers: [
        TsumaStoryTier(
          tierIndex: 0,
          widthMeters: 9,
          depthMeters: 9,
          wallHeightMeters: 4.55,
          wallThicknessMeters: 0.48,
          wallKind: TsumaWallKind.fortifiedDozo,
          wainscotKind: TsumaWainscotKind.verticalPlank,
          wainscotFrac: 0.25,
          hasIntermediatePosts: false,
          facades: {
            TsumaCardinalFace.southFront: [
              TsumaBaySpec(
                kind: TsumaBayKind.koshiWindow,
                sillFrac: 0.62,
                headFrac: 0.86,
              ),
              TsumaBaySpec(
                kind: TsumaBayKind.portalIronStrapped,
                widthFraction: 1.15,
                headFrac: 0.58,
              ),
              TsumaBaySpec(
                kind: TsumaBayKind.koshiWindow,
                sillFrac: 0.62,
                headFrac: 0.86,
              ),
            ],
            TsumaCardinalFace.northRear: [
              TsumaBaySpec(
                kind: TsumaBayKind.koshiWindow,
                sillFrac: 0.62,
                headFrac: 0.86,
              ),
              TsumaBaySpec(
                kind: TsumaBayKind.amadoShutter,
                sillFrac: 0.60,
                headFrac: 0.86,
              ),
              TsumaBaySpec(
                kind: TsumaBayKind.koshiWindow,
                sillFrac: 0.62,
                headFrac: 0.86,
              ),
            ],
            TsumaCardinalFace.westLeft: [
              TsumaBaySpec(
                kind: TsumaBayKind.koshiWindow,
                sillFrac: 0.62,
                headFrac: 0.86,
              ),
              _solid,
              TsumaBaySpec(
                kind: TsumaBayKind.koshiWindow,
                sillFrac: 0.62,
                headFrac: 0.86,
              ),
            ],
            TsumaCardinalFace.eastRight: [
              TsumaBaySpec(
                kind: TsumaBayKind.koshiWindow,
                sillFrac: 0.62,
                headFrac: 0.86,
              ),
              _solid,
              TsumaBaySpec(
                kind: TsumaBayKind.koshiWindow,
                sillFrac: 0.62,
                headFrac: 0.86,
              ),
            ],
          },
          roof: TsumaRoofSpec(
            kind: TsumaRoofKind.mokoshiSkirt,
            riseMeters: 1.55,
            eaveOverhangX: 1.35,
            eaveOverhangZ: 1.35,
          ),
          interior: TsumaInteriorCutaway(
            floorZones: [
              TsumaFloorZone(
                label: 'Garrison Flagstone Vault',
                uMin: 0.05,
                vMin: 0.05,
                uMax: 0.95,
                vMax: 0.68,
                material: TsumaFloorMaterial.dressedFlagstone,
              ),
              TsumaFloorZone(
                label: 'North Armory Strongroom',
                uMin: 0.05,
                vMin: 0.68,
                uMax: 0.62,
                vMax: 0.95,
                material: TsumaFloorMaterial.dressedFlagstone,
              ),
              TsumaFloorZone(
                label: 'East Ascent Bay',
                uMin: 0.62,
                vMin: 0.68,
                uMax: 0.95,
                vMax: 0.95,
                material: TsumaFloorMaterial.polishedCedar,
              ),
            ],
            partitions: [
              TsumaInteriorPartition(
                u0: 0.05,
                v0: 0.68,
                u1: 0.28,
                v1: 0.68,
                kind: TsumaPartitionKind.koshiGrille,
                thicknessMeters: 0.18,
                doorCenterFrac: null,
              ),
              TsumaInteriorPartition(
                u0: 0.62,
                v0: 0.68,
                u1: 0.62,
                v1: 0.95,
                kind: TsumaPartitionKind.koshiGrille,
                thicknessMeters: 0.18,
                doorCenterFrac: null,
              ),
            ],
            columns: [
              TsumaInteriorColumn(u: 0.28, v: 0.28, sizeMeters: 0.34),
              TsumaInteriorColumn(u: 0.62, v: 0.28, sizeMeters: 0.34),
              TsumaInteriorColumn(u: 0.28, v: 0.68, sizeMeters: 0.34),
              TsumaInteriorColumn(u: 0.62, v: 0.68, sizeMeters: 0.34),
            ],
            stairs: [
              TsumaInteriorStair(
                uMin: 0.70,
                vMin: 0.22,
                uMax: 0.90,
                vMax: 0.76,
                ascentAxis: TsumaAxis.z,
                treadCount: 15,
              ),
            ],
          ),
        ),
        TsumaStoryTier(
          tierIndex: 1,
          widthMeters: 6.4,
          depthMeters: 6.4,
          wallHeightMeters: 3.1,
          wallThicknessMeters: 0.32,
          wallKind: TsumaWallKind.timberPlaster,
          wainscotKind: TsumaWainscotKind.none,
          facades: {
            TsumaCardinalFace.southFront: [_koshi, _koshi],
            TsumaCardinalFace.northRear: [_koshi, _koshi],
            TsumaCardinalFace.westLeft: [_koshi, _koshi],
            TsumaCardinalFace.eastRight: [_koshi, _koshi],
          },
          roof: TsumaRoofSpec(
            kind: TsumaRoofKind.irimoya,
            riseMeters: 3.9,
            eaveOverhangX: 1.35,
            eaveOverhangZ: 1.35,
            ridgeFrac: 0.56,
            finial: TsumaFinialKind.shachihoko,
          ),
        ),
      ],
    ),

    // 3. Kakita Main Hall: zero-setback flush 7x3 so-nikai Crane palace,
    // south A-B-A-C-A-B-A shoji screens & north amado storm shutters, plus
    // sunlit hiro-en koi gallery and noble jodan-no-ma tatami salon.
    'kakita_main_hall': TsumaBuildingArchitecture(
      buildingId: 'kakita_main_hall',
      plinth: const TsumaPlinthSpec(
        kind: TsumaPlinthKind.dressedAshlarKidan,
        heightMeters: 0.95,
        batterMeters: 0.10,
      ),
      exteriorStairs: [
        const TsumaExteriorStairSpec(
          face: TsumaCardinalFace.southFront,
          widthMeters: 5,
          runDepthMeters: 1.35,
          riseMeters: 0.95,
          treadCount: 5,
          cheekStyle: TsumaStairCheekStyle.slopedStoneCheek,
        ),
        const TsumaExteriorStairSpec(
          face: TsumaCardinalFace.northRear,
          widthMeters: 3.4,
          runDepthMeters: 0.95,
          riseMeters: 0.95,
          treadCount: 4,
          cheekStyle: TsumaStairCheekStyle.steppedStoneCheek,
        ),
      ],
      tiers: [
        TsumaStoryTier(
          tierIndex: 0,
          widthMeters: 33,
          depthMeters: 11,
          wallHeightMeters: 3.80,
          wallThicknessMeters: 0.36,
          wallKind: TsumaWallKind.timberPlaster,
          wainscotKind: TsumaWainscotKind.verticalPlank,
          wainscotFrac: 0.28,
          facades: {
            TsumaCardinalFace.southFront: [
              _koshi,
              _shoji,
              _koshi,
              const TsumaBaySpec(
                kind: TsumaBayKind.portalCraneCoffered,
                widthFraction: 1.15,
                headFrac: 0.74,
                hasCarvedHeader: true,
              ),
              _koshi,
              _shoji,
              _koshi,
            ],
            TsumaCardinalFace.northRear: [
              _koshi,
              _amado,
              _koshi,
              const TsumaBaySpec(
                kind: TsumaBayKind.portalCraneCoffered,
                widthFraction: 1.15,
                headFrac: 0.68,
              ),
              _koshi,
              _amado,
              _koshi,
            ],
            TsumaCardinalFace.westLeft: [_koshi, _koshi, _koshi],
            TsumaCardinalFace.eastRight: [_koshi, _koshi, _koshi],
          },
          roof: const TsumaRoofSpec(
            kind: TsumaRoofKind.hisashiPent,
            riseMeters: 0.95,
            eaveOverhangX: 1.55,
            eaveOverhangZ: 1.35,
          ),
          interior: TsumaInteriorCutaway(
            floorZones: [
              const TsumaFloorZone(
                label: 'Sunlit Koi-Court Hiro-en',
                uMin: 0.02,
                vMin: 0.02,
                uMax: 0.98,
                vMax: 0.30,
                material: TsumaFloorMaterial.polishedCedar,
              ),
              const TsumaFloorZone(
                label: 'Sunken Shikidai Genkan',
                uMin: 0.43,
                vMin: 0.02,
                uMax: 0.57,
                vMax: 0.30,
                material: TsumaFloorMaterial.dressedFlagstone,
                elevationOffsetMeters: -0.20,
              ),
              const TsumaFloorZone(
                label: 'West Audience Hall',
                uMin: 0.14,
                vMin: 0.30,
                uMax: 0.57,
                vMax: 0.98,
                material: TsumaFloorMaterial.tatami,
              ),
              const TsumaFloorZone(
                label: 'East Envoy Salon',
                uMin: 0.57,
                vMin: 0.30,
                uMax: 0.86,
                vMax: 0.98,
                material: TsumaFloorMaterial.tatami,
              ),
              const TsumaFloorZone(
                label: 'West Stair Service',
                uMin: 0.02,
                vMin: 0.30,
                uMax: 0.14,
                vMax: 0.98,
                material: TsumaFloorMaterial.polishedCedar,
                grainAxis: TsumaAxis.z,
              ),
              const TsumaFloorZone(
                label: 'East Stair Service',
                uMin: 0.86,
                vMin: 0.30,
                uMax: 0.98,
                vMax: 0.98,
                material: TsumaFloorMaterial.polishedCedar,
                grainAxis: TsumaAxis.z,
              ),
            ],
            raisedPlatforms: [
              const TsumaRaisedPlatform(
                label: 'Crane Lord Jodan-no-ma',
                uMin: 0.16,
                vMin: 0.58,
                uMax: 0.42,
                vMax: 0.96,
                riseMeters: 0.24,
                material: TsumaFloorMaterial.tatami,
              ),
              const TsumaRaisedPlatform(
                label: 'Tokonoma & Chigaidana',
                uMin: 0.16,
                vMin: 0.86,
                uMax: 0.30,
                vMax: 0.98,
                riseMeters: 0.18,
                material: TsumaFloorMaterial.polishedCedar,
                isAlcove: true,
              ),
            ],
            partitions: [
              const TsumaInteriorPartition(
                u0: 0.14,
                v0: 0.30,
                u1: 0.86,
                v1: 0.30,
                kind: TsumaPartitionKind.shojiSliding,
                thicknessMeters: 0.12,
                doorWidthMeters: 2.8,
              ),
              const TsumaInteriorPartition(
                u0: 0.14,
                v0: 0.30,
                u1: 0.14,
                v1: 0.98,
                kind: TsumaPartitionKind.fusumaSliding,
                thicknessMeters: 0.14,
              ),
              const TsumaInteriorPartition(
                u0: 0.57,
                v0: 0.30,
                u1: 0.57,
                v1: 0.98,
                kind: TsumaPartitionKind.fusumaSliding,
                thicknessMeters: 0.14,
              ),
              const TsumaInteriorPartition(
                u0: 0.86,
                v0: 0.30,
                u1: 0.86,
                v1: 0.98,
                kind: TsumaPartitionKind.solidPlaster,
                thicknessMeters: 0.24,
              ),
              const TsumaInteriorPartition(
                u0: 0.16,
                v0: 0.58,
                u1: 0.42,
                v1: 0.58,
                kind: TsumaPartitionKind.openKamachiStep,
                doorCenterFrac: null,
              ),
            ],
            columns: [
              for (final u in [0.14, 0.28, 0.43, 0.57, 0.72, 0.86])
                TsumaInteriorColumn(u: u, v: 0.30, sizeMeters: 0.28),
              const TsumaInteriorColumn(u: 0.14, v: 0.58, sizeMeters: 0.28),
              const TsumaInteriorColumn(u: 0.42, v: 0.58, sizeMeters: 0.28),
              const TsumaInteriorColumn(u: 0.57, v: 0.65, sizeMeters: 0.28),
              const TsumaInteriorColumn(u: 0.72, v: 0.65, sizeMeters: 0.28),
              const TsumaInteriorColumn(u: 0.86, v: 0.65, sizeMeters: 0.28),
            ],
            stairs: [
              const TsumaInteriorStair(
                uMin: 0.04,
                vMin: 0.56,
                uMax: 0.11,
                vMax: 0.88,
                ascentAxis: TsumaAxis.z,
                treadCount: 14,
              ),
              const TsumaInteriorStair(
                uMin: 0.89,
                vMin: 0.56,
                uMax: 0.96,
                vMax: 0.88,
                ascentAxis: TsumaAxis.z,
                treadCount: 14,
              ),
            ],
          ),
        ),
        const TsumaStoryTier(
          tierIndex: 1,
          widthMeters: 33,
          depthMeters: 11,
          wallHeightMeters: 2.95,
          wallThicknessMeters: 0.34,
          wallKind: TsumaWallKind.timberPlaster,
          wainscotKind: TsumaWainscotKind.none,
          facades: {
            TsumaCardinalFace.southFront: [
              _koshi,
              _koshi,
              _koshi,
              _koshi,
              _koshi,
              _koshi,
              _koshi,
            ],
            TsumaCardinalFace.northRear: [
              _koshi,
              _koshi,
              _koshi,
              _koshi,
              _koshi,
              _koshi,
              _koshi,
            ],
            TsumaCardinalFace.westLeft: [_koshi, _koshi, _koshi],
            TsumaCardinalFace.eastRight: [_koshi, _koshi, _koshi],
          },
          roof: TsumaRoofSpec(
            kind: TsumaRoofKind.irimoya,
            riseMeters: 4.25,
            eaveOverhangX: 1.95,
            eaveOverhangZ: 1.45,
            ridgeFrac: 0.76,
            gableCraft: TsumaGableCraft.ornateKaerumata,
          ),
        ),
      ],
    ),

    // 4. Kakita SE Keep (w1_09_se_keep sanju-yagura): 3 roofed tiers, sloped
    // white battered nurigome bastion + sama loopholes, continuous renji-mado
    // ribbons, white plaster box ridge, twin shachihoko finials.
    'kakita_se_keep': const TsumaBuildingArchitecture(
      buildingId: 'kakita_se_keep',
      plinth: TsumaPlinthSpec(
        kind: TsumaPlinthKind.flatAshlarCurb,
        heightMeters: 0.35,
        batterMeters: 0,
        courses: 1,
        copingOverhangMeters: 0,
      ),
      tiers: [
        TsumaStoryTier(
          tierIndex: 0,
          widthMeters: 13,
          depthMeters: 11.5,
          wallHeightMeters: 4.10,
          wallThicknessMeters: 1.10,
          wallBatterMeters: 1.10,
          wallKind: TsumaWallKind.batteredNurigomeBastion,
          wainscotKind: TsumaWainscotKind.none,
          hasIntermediatePosts: false,
          timberColor: 0xFF34302C,
          facades: {
            TsumaCardinalFace.southFront: [
              _sama,
              TsumaBaySpec(
                kind: TsumaBayKind.portalFortressStudded,
                headFrac: 0.62,
              ),
              _sama,
            ],
            TsumaCardinalFace.northRear: [_sama, _sama, _sama],
            TsumaCardinalFace.westLeft: [_sama, _solid, _sama],
            TsumaCardinalFace.eastRight: [_sama, _solid, _sama],
          },
          roof: TsumaRoofSpec(
            kind: TsumaRoofKind.mokoshiSkirt,
            riseMeters: 1.40,
            eaveOverhangX: 1.35,
            eaveOverhangZ: 1.30,
            litColor: _keepSlateLit,
            shadeColor: _keepSlateShade,
          ),
          interior: TsumaInteriorCutaway(
            floorZones: [
              TsumaFloorZone(
                label: 'Bastion Flagstone Vault',
                uMin: 0.08,
                vMin: 0.08,
                uMax: 0.92,
                vMax: 0.92,
                material: TsumaFloorMaterial.dressedFlagstone,
              ),
              TsumaFloorZone(
                label: 'Inner Core Tatami',
                uMin: 0.32,
                vMin: 0.32,
                uMax: 0.66,
                vMax: 0.66,
                material: TsumaFloorMaterial.tatami,
                elevationOffsetMeters: 0.14,
              ),
            ],
            partitions: [
              TsumaInteriorPartition(
                u0: 0.66,
                v0: 0.32,
                u1: 0.66,
                v1: 0.88,
                kind: TsumaPartitionKind.solidPlaster,
                thicknessMeters: 0.24,
                doorCenterFrac: null,
              ),
            ],
            columns: [
              TsumaInteriorColumn(u: 0.32, v: 0.32, sizeMeters: 0.40),
              TsumaInteriorColumn(u: 0.66, v: 0.32, sizeMeters: 0.40),
              TsumaInteriorColumn(u: 0.32, v: 0.66, sizeMeters: 0.40),
              TsumaInteriorColumn(u: 0.66, v: 0.66, sizeMeters: 0.40),
            ],
            stairs: [
              TsumaInteriorStair(
                uMin: 0.70,
                vMin: 0.30,
                uMax: 0.88,
                vMax: 0.80,
                ascentAxis: TsumaAxis.z,
                treadCount: 16,
              ),
            ],
          ),
        ),
        TsumaStoryTier(
          tierIndex: 1,
          widthMeters: 9,
          depthMeters: 7.8,
          wallHeightMeters: 2.55,
          wallThicknessMeters: 0.42,
          wallKind: TsumaWallKind.timberPlaster,
          wainscotKind: TsumaWainscotKind.none,
          timberColor: 0xFF34302C,
          facades: {
            TsumaCardinalFace.southFront: [
              _solid,
              _renji,
              _renji,
              _renji,
              _solid,
            ],
            TsumaCardinalFace.northRear: [
              _solid,
              _renji,
              _renji,
              _renji,
              _solid,
            ],
            TsumaCardinalFace.westLeft: [
              _solid,
              _renji,
              _renji,
              _renji,
              _solid,
            ],
            TsumaCardinalFace.eastRight: [
              _solid,
              _renji,
              _renji,
              _renji,
              _solid,
            ],
          },
          roof: TsumaRoofSpec(
            kind: TsumaRoofKind.mokoshiSkirt,
            riseMeters: 1.25,
            eaveOverhangX: 1.25,
            eaveOverhangZ: 1.20,
            litColor: _keepSlateLit,
            shadeColor: _keepSlateShade,
          ),
        ),
        TsumaStoryTier(
          tierIndex: 2,
          widthMeters: 6.4,
          depthMeters: 5.4,
          wallHeightMeters: 1.85,
          wallThicknessMeters: 0.34,
          wallKind: TsumaWallKind.timberPlaster,
          wainscotKind: TsumaWainscotKind.none,
          timberColor: 0xFF34302C,
          facades: {
            TsumaCardinalFace.southFront: [
              TsumaBaySpec(
                kind: TsumaBayKind.solidPlaster,
                widthFraction: 0.45,
              ),
              TsumaBaySpec(
                kind: TsumaBayKind.continuousRenjiRibbon,
                widthFraction: 1.9,
                sillFrac: 0.22,
                headFrac: 0.78,
                barCount: 14,
              ),
              TsumaBaySpec(
                kind: TsumaBayKind.solidPlaster,
                widthFraction: 0.45,
              ),
            ],
            TsumaCardinalFace.northRear: [
              TsumaBaySpec(
                kind: TsumaBayKind.solidPlaster,
                widthFraction: 0.45,
              ),
              TsumaBaySpec(
                kind: TsumaBayKind.continuousRenjiRibbon,
                widthFraction: 1.9,
                sillFrac: 0.22,
                headFrac: 0.78,
                barCount: 14,
              ),
              TsumaBaySpec(
                kind: TsumaBayKind.solidPlaster,
                widthFraction: 0.45,
              ),
            ],
            TsumaCardinalFace.westLeft: [
              TsumaBaySpec(
                kind: TsumaBayKind.solidPlaster,
                widthFraction: 0.45,
              ),
              TsumaBaySpec(
                kind: TsumaBayKind.continuousRenjiRibbon,
                widthFraction: 1.9,
                sillFrac: 0.22,
                headFrac: 0.78,
                barCount: 12,
              ),
              TsumaBaySpec(
                kind: TsumaBayKind.solidPlaster,
                widthFraction: 0.45,
              ),
            ],
            TsumaCardinalFace.eastRight: [
              TsumaBaySpec(
                kind: TsumaBayKind.solidPlaster,
                widthFraction: 0.45,
              ),
              TsumaBaySpec(
                kind: TsumaBayKind.continuousRenjiRibbon,
                widthFraction: 1.9,
                sillFrac: 0.22,
                headFrac: 0.78,
                barCount: 12,
              ),
              TsumaBaySpec(
                kind: TsumaBayKind.solidPlaster,
                widthFraction: 0.45,
              ),
            ],
          },
          roof: TsumaRoofSpec(
            kind: TsumaRoofKind.irimoya,
            riseMeters: 2.55,
            eaveOverhangX: 1.15,
            eaveOverhangZ: 1.10,
            finial: TsumaFinialKind.shachihoko,
            hasPlasterBoxRidge: true,
            litColor: _keepSlateLit,
            shadeColor: _keepSlateShade,
          ),
        ),
      ],
    ),
  };

  static const Map<String, TsumaBuildingArchitecture> _gardenStructures = {
    'kakita_inner_pavilion': TsumaBuildingArchitecture(
      buildingId: 'kakita_inner_pavilion',
      plinth: TsumaPlinthSpec(
        kind: TsumaPlinthKind.dressedAshlarKidan,
        heightMeters: 0.75,
        courses: 2,
      ),
      tiers: [
        TsumaStoryTier(
          tierIndex: 0,
          widthMeters: 13,
          depthMeters: 8.8,
          wallHeightMeters: 5.45,
          wallThicknessMeters: 0.30,
          wallKind: TsumaWallKind.timberPlaster,
          wainscotKind: TsumaWainscotKind.verticalPlank,
          engawas: [
            TsumaEngawaSpec(
              face: TsumaCardinalFace.eastRight,
              depthMeters: 1.35,
              hasBalustrade: true,
            ),
          ],
          facades: {
            TsumaCardinalFace.southFront: [_koshi, _shoji, _koshi],
            TsumaCardinalFace.northRear: [_koshi, _amado, _koshi],
            TsumaCardinalFace.westLeft: [_koshi, _koshi],
            TsumaCardinalFace.eastRight: [_shoji, _shoji],
          },
          roof: TsumaRoofSpec(
            kind: TsumaRoofKind.irimoya,
            riseMeters: 2.8,
            eaveOverhangX: 1.15,
            eaveOverhangZ: 1.10,
          ),
          interior: TsumaInteriorCutaway(
            floorZones: [
              TsumaFloorZone(
                label: 'East Pond Gallery',
                uMin: 0.76,
                vMin: 0.04,
                uMax: 0.96,
                vMax: 0.96,
                material: TsumaFloorMaterial.polishedCedar,
                grainAxis: TsumaAxis.z,
              ),
              TsumaFloorZone(
                label: 'Poetry & Dueling Salon',
                uMin: 0.04,
                vMin: 0.04,
                uMax: 0.76,
                vMax: 0.96,
                material: TsumaFloorMaterial.tatami,
              ),
            ],
            raisedPlatforms: [
              TsumaRaisedPlatform(
                label: 'North Tokonoma Alcove',
                uMin: 0.14,
                vMin: 0.78,
                uMax: 0.58,
                vMax: 0.96,
                riseMeters: 0.18,
                material: TsumaFloorMaterial.polishedCedar,
                isAlcove: true,
              ),
            ],
            partitions: [
              TsumaInteriorPartition(
                u0: 0.76,
                v0: 0.04,
                u1: 0.76,
                v1: 0.96,
                kind: TsumaPartitionKind.shojiSliding,
                thicknessMeters: 0.12,
              ),
            ],
          ),
        ),
      ],
    ),
    'kakita_pond_pavilion': TsumaBuildingArchitecture(
      buildingId: 'kakita_pond_pavilion',
      plinth: TsumaPlinthSpec(
        kind: TsumaPlinthKind.dressedAshlarKidan,
        heightMeters: 0.55,
        courses: 2,
      ),
      tiers: [
        TsumaStoryTier(
          tierIndex: 0,
          widthMeters: 12,
          depthMeters: 7,
          wallHeightMeters: 4.65,
          wallThicknessMeters: 0.28,
          wallKind: TsumaWallKind.timberPlaster,
          wainscotKind: TsumaWainscotKind.verticalPlank,
          engawas: [
            TsumaEngawaSpec(face: TsumaCardinalFace.southFront, depthMeters: 1),
          ],
          facades: {
            TsumaCardinalFace.southFront: [_koshi, _shoji, _koshi],
            TsumaCardinalFace.northRear: [_koshi, _amado, _koshi],
            TsumaCardinalFace.westLeft: [_koshi, _solid],
            TsumaCardinalFace.eastRight: [_shoji, _koshi],
          },
          roof: TsumaRoofSpec(
            kind: TsumaRoofKind.yosemune,
            riseMeters: 2.4,
            eaveOverhangX: 1,
            eaveOverhangZ: 0.95,
          ),
          interior: TsumaInteriorCutaway(
            floorZones: [
              TsumaFloorZone(
                label: 'Mizuya Prep Cedar',
                uMin: 0.04,
                vMin: 0.04,
                uMax: 0.34,
                vMax: 0.96,
                material: TsumaFloorMaterial.polishedCedar,
              ),
              TsumaFloorZone(
                label: 'Chashitsu Tearoom',
                uMin: 0.34,
                vMin: 0.04,
                uMax: 0.96,
                vMax: 0.96,
                material: TsumaFloorMaterial.tatami,
              ),
            ],
            partitions: [
              TsumaInteriorPartition(
                u0: 0.34,
                v0: 0.04,
                u1: 0.34,
                v1: 0.96,
                kind: TsumaPartitionKind.fusumaSliding,
                thicknessMeters: 0.14,
              ),
            ],
          ),
        ),
      ],
    ),
    'magistrate_garden_pav': TsumaBuildingArchitecture(
      buildingId: 'magistrate_garden_pav',
      plinth: TsumaPlinthSpec(
        kind: TsumaPlinthKind.timberDeck,
        heightMeters: 0.55,
        courses: 1,
        hasBalustrade: true,
      ),
      tiers: [
        TsumaStoryTier(
          tierIndex: 0,
          widthMeters: 6.5,
          depthMeters: 6.5,
          wallHeightMeters: 3.95,
          wallThicknessMeters: 0.24,
          wallKind: TsumaWallKind.openColonnade,
          wainscotKind: TsumaWainscotKind.none,
          facades: {
            TsumaCardinalFace.southFront: [
              TsumaBaySpec(kind: TsumaBayKind.openColonnade),
            ],
          },
          roof: TsumaRoofSpec(
            kind: TsumaRoofKind.hogyoOctagonal,
            riseMeters: 2.2,
            eaveOverhangX: 0.95,
            eaveOverhangZ: 0.95,
            finial: TsumaFinialKind.bronzeHouju,
            litColor: _cedarLit,
            shadeColor: _cedarShade,
          ),
          interior: TsumaInteriorCutaway(
            floorZones: [
              TsumaFloorZone(
                label: 'Azumaya Octagonal Cedar Deck',
                uMin: 0.08,
                vMin: 0.08,
                uMax: 0.92,
                vMax: 0.92,
                material: TsumaFloorMaterial.polishedCedar,
              ),
            ],
          ),
        ),
      ],
    ),
    'magistrate_garden_fountain': TsumaBuildingArchitecture(
      buildingId: 'magistrate_garden_fountain',
      plinth: TsumaPlinthSpec(
        kind: TsumaPlinthKind.coursedIshigaki,
        heightMeters: 0.85,
        courses: 2,
      ),
      tiers: [
        TsumaStoryTier(
          tierIndex: 0,
          widthMeters: 4.8,
          depthMeters: 4.8,
          wallHeightMeters: 0.85,
          wallThicknessMeters: 0.55,
          wallKind: TsumaWallKind.openColonnade,
          wainscotKind: TsumaWainscotKind.none,
          facades: {},
          roof: TsumaRoofSpec(
            kind: TsumaRoofKind.rooflessOpen,
            riseMeters: 0,
            eaveOverhangX: 0,
            eaveOverhangZ: 0,
          ),
        ),
      ],
    ),
    'kakita_koi_pond': TsumaBuildingArchitecture(
      buildingId: 'kakita_koi_pond',
      plinth: TsumaPlinthSpec(
        kind: TsumaPlinthKind.dressedAshlarKidan,
        heightMeters: 0.42,
        courses: 1,
      ),
      tiers: [
        TsumaStoryTier(
          tierIndex: 0,
          widthMeters: 14,
          depthMeters: 9,
          wallHeightMeters: 0.35,
          wallThicknessMeters: 0.65,
          wallKind: TsumaWallKind.openColonnade,
          wainscotKind: TsumaWainscotKind.none,
          facades: {},
          roof: TsumaRoofSpec(
            kind: TsumaRoofKind.rooflessOpen,
            riseMeters: 0,
            eaveOverhangX: 0,
            eaveOverhangZ: 0,
          ),
        ),
      ],
    ),
  };

  static TsumaBuildingArchitecture _fortifiedBarrackWing(Tsuma2dBuilding b) {
    final baysX = (b.widthMeters / 4.2).round().clamp(2, 8);
    final baysZ = (b.depthMeters / 4.0).round().clamp(1, 3);
    return TsumaBuildingArchitecture(
      buildingId: b.id,
      isWingArchetype: true,
      plinth: const TsumaPlinthSpec(
        kind: TsumaPlinthKind.coursedIshigaki,
        heightMeters: 0.50,
        courses: 2,
      ),
      tiers: [
        TsumaStoryTier(
          tierIndex: 0,
          widthMeters: b.widthMeters,
          depthMeters: b.depthMeters,
          wallHeightMeters: b.wallHeightMeters - 0.50,
          wallThicknessMeters: 0.32,
          wallKind: TsumaWallKind.fortifiedDozo,
          wainscotKind: TsumaWainscotKind.verticalPlank,
          wainscotFrac: 0.28,
          facades: {
            TsumaCardinalFace.southFront: [
              for (var i = 0; i < baysX; i++)
                if (i.isEven) _solid else _musha,
            ],
            TsumaCardinalFace.northRear: [
              for (var i = 0; i < baysX; i++)
                if (i == baysX ~/ 2)
                  const TsumaBaySpec(
                    kind: TsumaBayKind.portalPlainTimber,
                    headFrac: 0.72,
                  )
                else
                  _koshi,
            ],
            TsumaCardinalFace.westLeft: [
              for (var i = 0; i < baysZ; i++) _koshi,
            ],
            TsumaCardinalFace.eastRight: [
              for (var i = 0; i < baysZ; i++) _koshi,
            ],
          },
          roof: TsumaRoofSpec(
            kind: TsumaRoofKind.yosemune,
            riseMeters: b.roofHeightMeters,
            eaveOverhangX: 0.85,
            eaveOverhangZ: 0.85,
            soriLiftMeters: 0.20,
            litColor: b.roofLitColor ?? _slateLit,
            shadeColor: b.roofShadeColor ?? _slateShade,
          ),
          interior: const TsumaInteriorCutaway(
            floorZones: [
              TsumaFloorZone(
                label: 'Guard Doma Strip',
                uMin: 0.04,
                vMin: 0.04,
                uMax: 0.28,
                vMax: 0.96,
                material: TsumaFloorMaterial.dressedFlagstone,
              ),
              TsumaFloorZone(
                label: 'Garrison Barracks',
                uMin: 0.28,
                vMin: 0.04,
                uMax: 0.96,
                vMax: 0.72,
                material: TsumaFloorMaterial.tatami,
              ),
              TsumaFloorZone(
                label: 'Inner Guard Walk',
                uMin: 0.28,
                vMin: 0.72,
                uMax: 0.96,
                vMax: 0.96,
                material: TsumaFloorMaterial.polishedCedar,
              ),
            ],
            partitions: [
              TsumaInteriorPartition(
                u0: 0.28,
                v0: 0.04,
                u1: 0.28,
                v1: 0.96,
                kind: TsumaPartitionKind.solidPlaster,
              ),
              TsumaInteriorPartition(
                u0: 0.62,
                v0: 0.04,
                u1: 0.62,
                v1: 0.72,
                kind: TsumaPartitionKind.fusumaSliding,
                thicknessMeters: 0.14,
              ),
              TsumaInteriorPartition(
                u0: 0.28,
                v0: 0.72,
                u1: 0.96,
                v1: 0.72,
                kind: TsumaPartitionKind.koshiGrille,
                thicknessMeters: 0.16,
              ),
            ],
          ),
        ),
      ],
    );
  }

  static TsumaBuildingArchitecture _retainerResidenceWing(Tsuma2dBuilding b) {
    final baysX = (b.widthMeters / 3.8).round().clamp(2, 8);
    final baysZ = (b.depthMeters / 3.8).round().clamp(1, 3);
    return TsumaBuildingArchitecture(
      buildingId: b.id,
      isWingArchetype: true,
      plinth: const TsumaPlinthSpec(
        kind: TsumaPlinthKind.dressedAshlarKidan,
        heightMeters: 0.55,
        courses: 2,
      ),
      tiers: [
        TsumaStoryTier(
          tierIndex: 0,
          widthMeters: b.widthMeters,
          depthMeters: b.depthMeters,
          wallHeightMeters: b.wallHeightMeters - 0.55,
          wallThicknessMeters: 0.28,
          wallKind: TsumaWallKind.timberPlaster,
          wainscotKind: TsumaWainscotKind.verticalPlank,
          facades: {
            TsumaCardinalFace.southFront: [
              for (var i = 0; i < baysX; i++)
                if (i == baysX ~/ 2)
                  const TsumaBaySpec(
                    kind: TsumaBayKind.portalPlainTimber,
                    headFrac: 0.72,
                  )
                else if (i.isOdd)
                  _shoji
                else
                  _koshi,
            ],
            TsumaCardinalFace.northRear: [
              for (var i = 0; i < baysX; i++) _koshi,
            ],
            TsumaCardinalFace.westLeft: [
              for (var i = 0; i < baysZ; i++) _koshi,
            ],
            TsumaCardinalFace.eastRight: [
              for (var i = 0; i < baysZ; i++) _koshi,
            ],
          },
          roof: TsumaRoofSpec(
            kind: TsumaRoofKind.yosemune,
            riseMeters: b.roofHeightMeters,
            eaveOverhangX: 0.85,
            eaveOverhangZ: 0.85,
            soriLiftMeters: 0.22,
            litColor: b.roofLitColor ?? _slateLit,
            shadeColor: b.roofShadeColor ?? _slateShade,
          ),
          interior: const TsumaInteriorCutaway(
            floorZones: [
              TsumaFloorZone(
                label: 'Irikawa Cedar Gallery',
                uMin: 0.04,
                vMin: 0.04,
                uMax: 0.96,
                vMax: 0.28,
                material: TsumaFloorMaterial.polishedCedar,
              ),
              TsumaFloorZone(
                label: 'Retainer Tatami Suites',
                uMin: 0.04,
                vMin: 0.28,
                uMax: 0.96,
                vMax: 0.96,
                material: TsumaFloorMaterial.tatami,
              ),
            ],
            partitions: [
              TsumaInteriorPartition(
                u0: 0.04,
                v0: 0.28,
                u1: 0.96,
                v1: 0.28,
                kind: TsumaPartitionKind.shojiSliding,
                thicknessMeters: 0.12,
              ),
              TsumaInteriorPartition(
                u0: 0.50,
                v0: 0.28,
                u1: 0.50,
                v1: 0.96,
                kind: TsumaPartitionKind.fusumaSliding,
                thicknessMeters: 0.14,
              ),
            ],
          ),
        ),
      ],
    );
  }

  static TsumaBuildingArchitecture _cedarArchiveHall(Tsuma2dBuilding b) {
    return TsumaBuildingArchitecture(
      buildingId: b.id,
      isWingArchetype: true,
      plinth: const TsumaPlinthSpec(
        kind: TsumaPlinthKind.coursedIshigaki,
        heightMeters: 0.60,
        courses: 2,
      ),
      tiers: [
        TsumaStoryTier(
          tierIndex: 0,
          widthMeters: b.widthMeters,
          depthMeters: b.depthMeters,
          wallHeightMeters: b.wallHeightMeters - 0.60,
          wallThicknessMeters: 0.34,
          wallKind: TsumaWallKind.fortifiedDozo,
          wainscotKind: TsumaWainscotKind.verticalPlank,
          wainscotFrac: 0.34,
          facades: const {
            TsumaCardinalFace.southFront: [
              _koshi,
              TsumaBaySpec(
                kind: TsumaBayKind.portalPlainTimber,
                headFrac: 0.74,
              ),
              _koshi,
            ],
            TsumaCardinalFace.northRear: [_koshi, _solid, _koshi],
            TsumaCardinalFace.westLeft: [_koshi, _koshi],
            TsumaCardinalFace.eastRight: [_koshi, _koshi],
          },
          roof: TsumaRoofSpec(
            kind: TsumaRoofKind.irimoya,
            riseMeters: b.roofHeightMeters,
            eaveOverhangX: 0.95,
            eaveOverhangZ: 0.95,
            soriLiftMeters: 0.24,
            litColor: b.roofLitColor ?? _cedarLit,
            shadeColor: b.roofShadeColor ?? _cedarShade,
          ),
          interior: const TsumaInteriorCutaway(
            floorZones: [
              TsumaFloorZone(
                label: 'West Raised Scroll Vault',
                uMin: 0.04,
                vMin: 0.04,
                uMax: 0.36,
                vMax: 0.96,
                material: TsumaFloorMaterial.polishedCedar,
                elevationOffsetMeters: 0.30,
              ),
              TsumaFloorZone(
                label: 'Central Loading Doma',
                uMin: 0.36,
                vMin: 0.04,
                uMax: 0.64,
                vMax: 0.96,
                material: TsumaFloorMaterial.domaEarth,
              ),
              TsumaFloorZone(
                label: 'East Raised Record Vault',
                uMin: 0.64,
                vMin: 0.04,
                uMax: 0.96,
                vMax: 0.96,
                material: TsumaFloorMaterial.polishedCedar,
                elevationOffsetMeters: 0.30,
              ),
            ],
            partitions: [
              TsumaInteriorPartition(
                u0: 0.36,
                v0: 0.04,
                u1: 0.36,
                v1: 0.96,
                kind: TsumaPartitionKind.solidPlaster,
                thicknessMeters: 0.24,
              ),
              TsumaInteriorPartition(
                u0: 0.64,
                v0: 0.04,
                u1: 0.64,
                v1: 0.96,
                kind: TsumaPartitionKind.solidPlaster,
                thicknessMeters: 0.24,
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Resolves the architectural specification for any supported building.
  static TsumaBuildingArchitecture? forBuilding(Tsuma2dBuilding b) {
    final hero = _heroes[b.id];
    if (hero != null) return hero;
    final garden = _gardenStructures[b.id];
    if (garden != null) return garden;
    if (b.quadrant != 'q1') return null;

    switch (b.id) {
      case 'magistrate_sw_front_wing':
      case 'magistrate_se_front_wing':
      case 'magistrate_west_outer':
      case 'kakita_sw_l_wing':
        return _fortifiedBarrackWing(b);
      case 'mag_annex_north_hall':
        return _cedarArchiveHall(b);
      default:
        return _retainerResidenceWing(b);
    }
  }

  static const List<TsumaCompoundYard> compoundYards = [
    TsumaCompoundYard(
      id: 'yard_magistrate_judiciary_forecourt',
      groundKind: TsumaYardGroundKind.rakedGravel,
      boundaryUV: [
        (0.172, 0.422),
        (0.242, 0.414),
        (0.246, 0.448),
        (0.174, 0.454),
      ],
      walkways: [
        TsumaYardWalkway(
          id: 'walk_mag_axis',
          widthMeters: 4.2,
          pointsUV: [(0.208, 0.453), (0.205, 0.421)],
        ),
      ],
    ),
    TsumaCompoundYard(
      id: 'yard_magistrate_north_citadel',
      groundKind: TsumaYardGroundKind.packedEarth,
      boundaryUV: [
        (0.178, 0.386),
        (0.228, 0.385),
        (0.232, 0.415),
        (0.178, 0.417),
      ],
      walkways: [
        TsumaYardWalkway(
          id: 'walk_mag_watchtower',
          widthMeters: 2.2,
          pointsUV: [(0.205, 0.413), (0.200, 0.408), (0.193, 0.402)],
        ),
      ],
    ),
    TsumaCompoundYard(
      id: 'yard_magistrate_west_roji_garden',
      groundKind: TsumaYardGroundKind.mossTurf,
      boundaryUV: [
        (0.163, 0.456),
        (0.140, 0.461),
        (0.136, 0.424),
        (0.154, 0.413),
      ],
      walkways: [
        TsumaYardWalkway(
          id: 'walk_mag_west_roji',
          widthMeters: 1.5,
          isSteppingStones: true,
          pointsUV: [
            (0.145, 0.431),
            (0.146, 0.440),
            (0.149, 0.447),
            (0.155, 0.450),
            (0.161, 0.451),
          ],
        ),
      ],
    ),
    TsumaCompoundYard(
      id: 'yard_magistrate_east_annex_court',
      groundKind: TsumaYardGroundKind.packedEarth,
      boundaryUV: [
        (0.252, 0.392),
        (0.285, 0.390),
        (0.284, 0.428),
        (0.254, 0.430),
      ],
      walkways: [
        TsumaYardWalkway(
          id: 'walk_mag_annex_cart',
          widthMeters: 2.4,
          pointsUV: [(0.268, 0.424), (0.270, 0.394)],
        ),
      ],
    ),
    TsumaCompoundYard(
      id: 'yard_kakita_koi_reflecting_court',
      groundKind: TsumaYardGroundKind.whiteShirakawaGravel,
      boundaryUV: [
        (0.286, 0.483),
        (0.330, 0.481),
        (0.333, 0.520),
        (0.288, 0.522),
      ],
      walkways: [
        TsumaYardWalkway(
          id: 'walk_kakita_koi_axis',
          widthMeters: 2.2,
          pointsUV: [
            (0.304, 0.483),
            (0.303, 0.491),
            (0.301, 0.501),
            (0.304, 0.511),
            (0.310, 0.518),
            (0.317, 0.521),
          ],
        ),
      ],
    ),
    TsumaCompoundYard(
      id: 'yard_kakita_west_garden',
      groundKind: TsumaYardGroundKind.mossTurf,
      boundaryUV: [
        (0.258, 0.489),
        (0.286, 0.486),
        (0.288, 0.519),
        (0.261, 0.521),
      ],
      walkways: [
        TsumaYardWalkway(
          id: 'walk_kakita_stroll',
          widthMeters: 1.4,
          isSteppingStones: true,
          pointsUV: [
            (0.264, 0.514),
            (0.270, 0.507),
            (0.277, 0.503),
            (0.285, 0.504),
          ],
        ),
      ],
    ),
    TsumaCompoundYard(
      id: 'yard_kakita_se_keep_plaza',
      groundKind: TsumaYardGroundKind.packedEarth,
      boundaryUV: [
        (0.346, 0.521),
        (0.367, 0.520),
        (0.368, 0.542),
        (0.347, 0.543),
      ],
      walkways: [
        TsumaYardWalkway(
          id: 'walk_kakita_se_keep',
          widthMeters: 3,
          pointsUV: [(0.355, 0.537), (0.349, 0.547)],
        ),
      ],
    ),
  ];
}
