import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show kIsWeb, listEquals, visibleForTesting;
import 'package:flutter_scene/kit.dart' show Steering;
import 'package:flutter_scene/scene.dart'
    show
        Animation,
        AnimationClip,
        GaussianSplats,
        GeometryBuilder,
        Material,
        Mesh,
        Node,
        PhysicallyBasedMaterial,
        Scene,
        ShadowCastingMode,
        SplatComponent,
        loadScene,
        releaseScene;
import 'package:kage_no_machi/shukuba/model/shukuba_types.dart'
    show
        AmbientLoopKind,
        BootStageId,
        BuildPreview,
        CourtyardWall,
        EntityId,
        LanternSpan,
        NoBuildPreview,
        PlacedStructure,
        RoadSpline,
        ShowcaseRealm,
        ShukubaGraph,
        ShukubaMaterialResolver,
        ShukubaSurfaceRole,
        ShukubaWorldDriver,
        StreetAgentRole,
        StreetAgentSnapshot,
        StructureKind,
        TerraceCourse,
        TimeOfDayRig,
        Vec3,
        WatchSightcone,
        defaultShukubaMaterial;
import 'package:kage_no_machi/shukuba/world/agent_navigation.dart';
import 'package:kage_no_machi/shukuba/world/atmosphere_builder.dart';
import 'package:kage_no_machi/shukuba/world/edo_kit_builder.dart';
import 'package:kage_no_machi/shukuba/world/flora_scatter_builder.dart';
import 'package:kage_no_machi/shukuba/world/minato_jo_ward.dart';
import 'package:kage_no_machi/shukuba/world/scene_shadow_helper.dart';
import 'package:kage_no_machi/shukuba/world/starter_ward.dart';
import 'package:kage_no_machi/shukuba/world/terrain_builder.dart';
import 'package:kage_no_machi/shukuba/world/tsuma_city_plan.dart';
import 'package:kage_no_machi/shukuba/world/tsuma_terrain.dart';
import 'package:kage_no_machi/shukuba/world/tsuma_wall_chain.dart'
    show buildMiteredWallsNode;
import 'package:vector_math/vector_math.dart'
    show Aabb2, Quaternion, Vector2, Vector3;

const bool kShukubaAmaterasuSplat = bool.fromEnvironment(
  'SHUKUBA_AMATERASU_SPLAT',
);
const String _kAmaterasuRotundaSplatAssetPath =
    'assets/splats/tsuma_069_amaterasu_splat.ply';

class _AgentRig {
  new({
    required this.legL,
    required this.legR,
    required this.upper,
    this.walkClip,
    this.idleClip,
  }) : baseLegLRot = legL?.rotation.clone() ?? Quaternion.identity(),
       baseLegRRot = legR?.rotation.clone() ?? Quaternion.identity(),
       baseUpperRot = upper?.rotation.clone() ?? Quaternion.identity();

  final Node? legL;
  final Node? legR;
  final Node? upper;
  final AnimationClip? walkClip;
  final AnimationClip? idleClip;
  final Quaternion baseLegLRot;
  final Quaternion baseLegRRot;
  final Quaternion baseUpperRot;

  bool get hasSkeletalClips => walkClip != null || idleClip != null;
}

class _BuildingPeekRig {
  const new({required this.roofNodes, required this.interiorNodes});

  final List<Node> roofNodes;
  final List<Node> interiorNodes;

  bool get isPeekable => roofNodes.isNotEmpty || interiorNodes.isNotEmpty;
}

class _TreeWindRig {
  new({
    required this.primaryPivot,
    required this.worldX,
    required this.worldZ,
    required this.localWindX,
    required this.localWindZ,
    required this.primaryAmp,
    required this.phaseSeed,
    this.secondaryPivot,
    this.secondaryAmp = 0,
    this.scalePivot,
  }) : basePrimaryRot = primaryPivot.rotation.clone(),
       baseSecondaryRot = secondaryPivot?.rotation.clone(),
       baseScale = scalePivot?.scale.clone();

  final Node primaryPivot;
  final Quaternion basePrimaryRot;
  final Node? secondaryPivot;
  final Quaternion? baseSecondaryRot;
  final Node? scalePivot;
  final Vector3? baseScale;
  final double worldX;
  final double worldZ;
  final double localWindX;
  final double localWindZ;
  final double primaryAmp;
  final double secondaryAmp;
  final double phaseSeed;
}

class _HarborVesselRig {
  new({
    required this.node,
    required this.baseX,
    required this.baseY,
    required this.baseZ,
    required this.baseYaw,
    required this.isLargeShip,
  });

  final Node node;
  final double baseX;
  final double baseY;
  final double baseZ;
  final double baseYaw;
  final bool isLargeShip;
}

class _SimAgent {
  new({
    required this.id,
    required this.role,
    required this.position,
    required this.waypoints,
    this.carriesLantern = false,
    this.speed = 1.7,
    this.bobPhase = 0,
  }) : currentWaypointIndex = 0,
       yawRadians = 0,
       dwellSeconds = 0,
       stuckSeconds = 0,
       directionSign = 1,
       velocity = Vector3.zero() {
    for (var i = 0; i < waypoints.length; i++) {
      if (waypoints[i].horizontalDistanceTo(position) <= 0.65) {
        currentWaypointIndex = (i + 1) % waypoints.length;
        break;
      }
    }
    if (waypoints.isNotEmpty) {
      var target = waypoints[currentWaypointIndex];
      if (target.horizontalDistanceTo(position) <= 0.65) {
        for (var i = 0; i < waypoints.length; i++) {
          if (waypoints[i].horizontalDistanceTo(position) > 0.65) {
            currentWaypointIndex = i;
            target = waypoints[i];
            break;
          }
        }
      }
      final dx = target.x - position.x;
      final dz = target.z - position.z;
      if (dx * dx + dz * dz > 1e-6) {
        yawRadians = math.atan2(dx, dz);
      }
    }
  }

  final EntityId id;
  final StreetAgentRole role;
  Vec3 position;
  final List<Vec3> waypoints;
  final bool carriesLantern;
  final double speed;
  final double bobPhase;
  int currentWaypointIndex;
  double yawRadians;
  double dwellSeconds;
  double stuckSeconds;
  int directionSign;
  Vector3 velocity;

  StreetAgentSnapshot toSnapshot() => StreetAgentSnapshot(
    id: id,
    role: role,
    position: position,
    yawRadians: yawRadians,
    carriesLantern: carriesLantern,
  );
}

class EdoWorldDriver implements ShukubaWorldDriver {
  new({ShowcaseRealm initialRealm = ShowcaseRealm.shukubaValley})
    : _realm = initialRealm;

  ShowcaseRealm _realm;

  ShowcaseRealm get realm => _realm;

  Scene? _scene;
  ShukubaMaterialResolver _resolveMaterial = defaultShukubaMaterial;
  late final TerrainBuilder _terrainBuilder = TerrainBuilder(realm: _realm);
  late final EdoKitBuilder _kitBuilder = const EdoKitBuilder();

  TerrainBuilder get terrainBuilder => _terrainBuilder;
  late final FloraScatterBuilder _floraBuilder = const FloraScatterBuilder();
  late final AtmosphereBuilder _atmosphereBuilder = const AtmosphereBuilder();

  late ShukubaGraph _graph = ShukubaGraph.empty;
  BuildPreview _activePreview = const NoBuildPreview();

  Node? _worldRoot;
  late final Node _terrainContainerNode = Node(name: 'terrain_tiled_root');
  late Node _horizonRidgesNode;
  late Node _waterNode;
  late final Node _gorgeDressingNode = Node(name: 'gorge_dressing_container');
  late Node _bridgeNode;
  late final Node _floraNode = Node(name: 'flora_scatter_root');
  late final Node _roadsNode = Node(name: 'roads_root');
  late final Node _terracesNode = Node(name: 'terraces_root');
  late final Node _wallsNode = Node(name: 'walls_root');
  late final Node _structuresNode = Node(name: 'structures_root');
  late final Node _lanternSpansNode = Node(name: 'lantern_spans_root');
  late final Node _agentsNode = Node(name: 'agents_root');
  late final Node _atmosphereNode = Node(name: 'atmosphere_root');
  late final Node _atmosphereMistNode = Node(name: 'atmosphere_mist_ribbons');
  late final Node _previewNode = Node(name: 'preview_root');
  late final Node _heroPropsNode = Node(name: 'hero_glb_props');
  Node? _vistaMountainsNode;
  Node? _skyCloudDomeNode;
  Node? _minatoSeawallNode;
  Node? _outerApronNode;
  bool _heroBridgeAttached = false;
  int _attachEpoch = 0;

  bool _isStaleAttach(int epoch, ShowcaseRealm realm, Scene? scene) =>
      _scene == null ||
      _worldRoot == null ||
      _attachEpoch != epoch ||
      _realm != realm ||
      !identical(_scene, scene);
  final Map<String, Node> _heroStructurePrototypes = <String, Node>{};
  final List<String> _loadedScenePaths = <String>[];
  final Set<PhysicallyBasedMaterial> _seenEmissives =
      Set<PhysicallyBasedMaterial>.identity();
  final List<PhysicallyBasedMaterial> _cachedShojiEmissives =
      <PhysicallyBasedMaterial>[];
  final List<PhysicallyBasedMaterial> _cachedLanternEmissives =
      <PhysicallyBasedMaterial>[];
  TimeOfDayRig _lastEmissiveRig = TimeOfDayRig.goldenDusk;
  double _lastSyncedEmissiveNightFactor = double.nan;

  final Set<int> _dirtyFloraChunkIndices = <int>{
    for (var i = 0; i < TerrainConfig.chunkCount; i++) i,
  };
  final Map<int, Node> _floraChunkNodes = <int, Node>{};
  final Map<int, Node> _terrainChunkNodes = <int, Node>{};
  Node? _tanadaNode;
  Node? _mitsukeNode;
  final Map<EntityId, ({PlacedStructure data, Node node})> _structureNodes = {};
  final Map<EntityId, _BuildingPeekRig> _buildingPeekRigs = {};
  final List<_BuildingPeekRig> _tsumaPeekRigs = [];
  final Set<EntityId> _peekedStructureIds = {};
  bool _peekAllHouses = false;
  List<RoadSpline>? _builtRoads;
  List<TerraceCourse>? _builtTerraces;
  List<CourtyardWall>? _builtWalls;
  List<LanternSpan>? _builtLanternSpans;
  List<Node> _riverMistNodes = const [];
  List<Node> _wardSteamNodes = const [];
  Node? _lanternHalosNode;
  Node? _airborneMotesNode;
  ShukubaGraph? _lastAtmosphereGraph;

  Set<int> get dirtyFloraChunkIndices =>
      Set<int>.unmodifiable(_dirtyFloraChunkIndices);

  void clearDirtyFlora() => _dirtyFloraChunkIndices.clear();

  final List<_SimAgent> _simAgents = [];
  final Map<EntityId, Node> _agentNodes = {};
  final Map<EntityId, _AgentRig> _agentRigs = {};
  final Map<EntityId, _TreeWindRig> _structureTreeRigs = {};
  final List<_TreeWindRig> _propTreeRigs = [];
  final List<_HarborVesselRig> _vesselRigs = [];
  AgentObstacleMap? _agentObstacles;
  double _walkTime = 0;

  @visibleForTesting
  AgentObstacleMap get agentObstacles =>
      _agentObstacles ??= AgentObstacleMap.build(
        graph: _graph,
        realm: _realm,
        sampleGroundHeight: sampleGroundHeight,
      );

  void _rebuildAgentObstacles() {
    _agentObstacles = AgentObstacleMap.build(
      graph: _graph,
      realm: _realm,
      sampleGroundHeight: sampleGroundHeight,
    );
  }

  @override
  ShukubaGraph get graph => _graph;

  @override
  List<WatchSightcone> get activeSightcones => _graph.structuralSightcones;

  @override
  List<Vec3> get activeLanternOrigins {
    final origins = <Vec3>[];
    for (final agent in _simAgents) {
      if (agent.carriesLantern) {
        final heldOffset = EdoKitBuilder.heldLanternLocalOffset.rotateY(
          agent.yawRadians,
        );
        origins.add(agent.position + heldOffset);
      }
    }

    for (final span in _graph.lanternSpans) {
      origins.add(span.midpoint);
    }

    for (final structure in _graph.structures.values) {
      for (final local in EdoKitBuilder.structureLanternLocalOffsets(
        structure,
      )) {
        origins.add(structure.position + local.rotateY(structure.yawRadians));
      }
      if (isStructurePeeked(structure.id) &&
          isPeekableStructureKind(structure.kind)) {
        origins.add(structure.position + const Vec3(0, 1.05, 0));
      }
    }
    if (_realm == ShowcaseRealm.minatoJo) {
      origins.addAll(buildMinatoExtraLanternOrigins());
    }
    return origins;
  }

  static bool isPeekableStructureKind(StructureKind kind) => switch (kind) {
    StructureKind.machiya ||
    StructureKind.minka ||
    StructureKind.chaya ||
    StructureKind.kura => true,
    _ => false,
  };

  @visibleForTesting
  static bool isPeekRoofNodeName(String name) {
    final lower = name.toLowerCase();
    return lower.startsWith('peek_roof') || lower.startsWith('peek_upper');
  }

  @visibleForTesting
  static bool isInteriorNodeName(String name) =>
      name.toLowerCase().startsWith('interior_');

  static void _setSubtreeVisible(Node root, bool visible) {
    root.visible = visible;
    for (final child in root.children) {
      _setSubtreeVisible(child, visible);
    }
  }

  static _BuildingPeekRig _collectPeekRig(Node root) {
    final roofs = <Node>[];
    final interiors = <Node>[];
    void walk(Node node) {
      if (isPeekRoofNodeName(node.name)) {
        roofs.add(node);
        return;
      }
      if (isInteriorNodeName(node.name)) {
        interiors.add(node);
        return;
      }
      node.children.forEach(walk);
    }

    walk(root);
    return _BuildingPeekRig(roofNodes: roofs, interiorNodes: interiors);
  }

  static void _applyPeekStateToRig(_BuildingPeekRig rig, bool peeked) {
    for (final roof in rig.roofNodes) {
      _setSubtreeVisible(roof, !peeked);
    }
    for (final interior in rig.interiorNodes) {
      _setSubtreeVisible(interior, peeked);
    }
  }

  @visibleForTesting
  static bool applyPeekStateToSubtree(Node root, {required bool peeked}) {
    final rig = _collectPeekRig(root);
    if (!rig.isPeekable) {
      return false;
    }
    for (final roof in rig.roofNodes) {
      markSubtreeShadowStatic(roof, shadowStatic: false);
    }
    for (final interior in rig.interiorNodes) {
      markSubtreeShadowStatic(interior, shadowStatic: false);
    }
    _applyPeekStateToRig(rig, peeked);
    return true;
  }

  bool get peekAllHouses => _peekAllHouses;

  Set<EntityId> get peekedStructureIds =>
      Set<EntityId>.unmodifiable(_peekedStructureIds);

  bool get hasOpenInterior => _peekAllHouses || _peekedStructureIds.isNotEmpty;

  bool isStructurePeeked(EntityId id) =>
      _peekAllHouses || _peekedStructureIds.contains(id);

  bool isStructurePeekable(EntityId id) {
    if (_buildingPeekRigs.containsKey(id)) {
      return true;
    }
    final structure = _graph.structures[id];
    return structure != null && isPeekableStructureKind(structure.kind);
  }

  void _refreshAllPeekRigs() {
    for (final entry in _buildingPeekRigs.entries) {
      _applyPeekStateToRig(entry.value, isStructurePeeked(entry.key));
    }
    for (final rig in _tsumaPeekRigs) {
      _applyPeekStateToRig(rig, _peekAllHouses);
    }
  }

  bool togglePeekStructure(EntityId id) {
    if (!isStructurePeekable(id)) {
      return false;
    }
    if (_peekAllHouses) {
      _peekAllHouses = false;
      _peekedStructureIds
        ..clear()
        ..addAll(
          _graph.structures.values
              .where((s) => isPeekableStructureKind(s.kind) && s.id != id)
              .map((s) => s.id),
        );
      _refreshAllPeekRigs();
      return false;
    }
    final nowPeeked = !_peekedStructureIds.contains(id);
    if (nowPeeked) {
      _peekedStructureIds.add(id);
    } else {
      _peekedStructureIds.remove(id);
    }
    final rig = _buildingPeekRigs[id];
    if (rig != null) {
      _applyPeekStateToRig(rig, nowPeeked);
    }
    return nowPeeked;
  }

  void setPeekAllHouses(bool enabled) {
    if (_peekAllHouses == enabled &&
        (!enabled || _peekedStructureIds.isEmpty)) {
      return;
    }
    _peekAllHouses = enabled;
    if (!enabled) {
      _peekedStructureIds.clear();
    }
    _refreshAllPeekRigs();
  }

  void clearPeekedStructures() {
    if (!_peekAllHouses && _peekedStructureIds.isEmpty) {
      return;
    }
    _peekAllHouses = false;
    _peekedStructureIds.clear();
    _refreshAllPeekRigs();
  }

  EntityId? findPeekableStructureAt(Vec3 worldPoint) {
    EntityId? bestId;
    var bestDistSq = double.infinity;
    const hitMargin = 0.45;
    for (final structure in _graph.structures.values) {
      if (!isPeekableStructureKind(structure.kind)) {
        continue;
      }
      final dx = worldPoint.x - structure.position.x;
      final dz = worldPoint.z - structure.position.z;
      final cosY = math.cos(-structure.yawRadians);
      final sinY = math.sin(-structure.yawRadians);
      final localX = dx * cosY + dz * sinY;
      final localZ = -dx * sinY + dz * cosY;
      final halfW = structure.spec.footprintWidth * 0.5 + hitMargin;
      final halfD = structure.spec.footprintDepth * 0.5 + hitMargin;
      if (localX.abs() <= halfW && localZ.abs() <= halfD) {
        final distSq = dx * dx + dz * dz;
        if (distSq < bestDistSq) {
          bestDistSq = distSq;
          bestId = structure.id;
        }
      }
    }
    return bestId;
  }

  @override
  Map<AmbientLoopKind, Vec3> get ambientLoopAnchors => {
    AmbientLoopKind.riverMurmur: const Vec3(
      0,
      TerrainConfig.waterSurfaceElevation,
      0,
    ),
    AmbientLoopKind.bambooWind: Vec3(
      -12.6,
      sampleGroundHeight(-12.6, 11.8),
      11.8,
    ),
    AmbientLoopKind.nightCrickets: Vec3(
      14.5,
      sampleGroundHeight(14.5, -5.5),
      -5.5,
    ),
  };

  @override
  List<StreetAgentSnapshot> get agents => [
    for (final agent in _simAgents) agent.toSnapshot(),
  ];

  @override
  double sampleGroundHeight(double x, double z) => _terrainBuilder
      .sampleGroundHeight(x, z, terraces: _graph.terraces, roads: _graph.roads);

  Node _buildWaterForRealm() => switch (_realm) {
    ShowcaseRealm.minatoJo => _terrainBuilder.buildMinatoHarborWaterNode(
      _resolveMaterial,
    ),
    ShowcaseRealm.tsuma => _terrainBuilder.buildTsumaWaterNode(
      _resolveMaterial,
    ),
    ShowcaseRealm.shukubaValley => markSubtreeShadowStatic(
      _terrainBuilder.buildWaterNode(_resolveMaterial),
    ),
  };

  void _mountInitialWorldRoot() {
    _terrainBuilder.realm = _realm;
    _worldRoot = Node();
    _horizonRidgesNode = _terrainBuilder.buildHorizonMountainRidgesNode(
      _resolveMaterial,
    )..visible = _realm != ShowcaseRealm.tsuma;
    _waterNode = _buildWaterForRealm();
    _bridgeNode = markSubtreeShadowStatic(
      _terrainBuilder.buildBridgeNode(_resolveMaterial),
    )..visible = _realm == ShowcaseRealm.shukubaValley;
    _heroBridgeAttached = false;

    _worldRoot!
      ..add(_terrainContainerNode)
      ..add(_horizonRidgesNode)
      ..add(_waterNode)
      ..add(_gorgeDressingNode)
      ..add(_bridgeNode)
      ..add(_floraNode)
      ..add(_roadsNode)
      ..add(_terracesNode)
      ..add(_wallsNode)
      ..add(_structuresNode)
      ..add(_heroPropsNode)
      ..add(_lanternSpansNode)
      ..add(_agentsNode)
      ..add(_atmosphereNode)
      ..add(_previewNode);

    _scene!.add(_worldRoot!);
  }

  /// Detaches the world root and all persistent container nodes from any active
  /// [Scene] so this driver can cleanly re-attach to a new [Scene] later.
  void detach() {
    _attachEpoch++;
    final oldRoot = _worldRoot;
    final oldScene = _scene;
    if (oldRoot != null) {
      oldRoot.removeAll();
      if (oldScene != null && identical(oldRoot.parent, oldScene.root)) {
        oldScene.remove(oldRoot);
      } else {
        oldRoot.parent?.remove(oldRoot);
      }
    }
    _worldRoot = null;
    _scene = null;
    _heroBridgeAttached = false;
    _peekAllHouses = false;
    _peekedStructureIds.clear();
    _previewNode.removeAll();
    _clearIncrementalCaches();
  }

  @override
  Future<void> attach(
    Scene scene, {
    ShukubaMaterialResolver resolveMaterial = defaultShukubaMaterial,
    ShukubaGraph? initialGraph,
  }) async {
    if (_worldRoot != null || _scene != null) {
      detach();
    }
    final epoch = ++_attachEpoch;
    final capturedRealm = _realm;
    _scene = scene;
    _resolveMaterial = resolveMaterial;

    _mountInitialWorldRoot();

    initSimulation(initialGraph: initialGraph);
    _rebuildGraphNodes();
    _rebuildPreviewNode();
    if (_isStaleAttach(epoch, capturedRealm, scene)) {
      return;
    }
    await _attachHeroGlbModels();
  }

  Future<void> attachStaged(
    Scene scene, {
    ShukubaMaterialResolver resolveMaterial = defaultShukubaMaterial,
    ShukubaGraph? initialGraph,
    Future<void> Function(BootStageId stage, double elapsedMs)? onStage,
  }) async {
    if (_worldRoot != null || _scene != null) {
      detach();
    }
    final epoch = ++_attachEpoch;
    final capturedRealm = _realm;
    _scene = scene;
    _resolveMaterial = resolveMaterial;

    final stopwatch = Stopwatch()..start();

    _mountInitialWorldRoot();

    initSimulation(initialGraph: initialGraph, rebuildAgentNodes: false);
    _rebuildTerrainAndWayNodes();

    if (onStage != null) {
      await onStage(
        BootStageId.valleyTerrain,
        stopwatch.elapsedMicroseconds / 1000.0,
      );
    }
    await Future<void>.delayed(Duration.zero);
    if (_isStaleAttach(epoch, capturedRealm, scene)) {
      return;
    }

    stopwatch.reset();
    _rebuildArchitectureAndAgentNodes();
    if (onStage != null) {
      await onStage(
        BootStageId.townArchitecture,
        stopwatch.elapsedMicroseconds / 1000.0,
      );
    }
    await Future<void>.delayed(Duration.zero);
    if (_isStaleAttach(epoch, capturedRealm, scene)) {
      return;
    }

    stopwatch.reset();
    _rebuildFloraAtmosphereAndPreviewNodes();
    if (_isStaleAttach(epoch, capturedRealm, scene)) {
      return;
    }
    await _attachHeroGlbModels();
    if (_isStaleAttach(epoch, capturedRealm, scene)) {
      return;
    }
    if (onStage != null) {
      await onStage(
        BootStageId.floraAndAir,
        stopwatch.elapsedMicroseconds / 1000.0,
      );
    }
  }

  Future<void> switchRealm(ShowcaseRealm nextRealm) async {
    if (_realm == nextRealm) {
      return;
    }
    _realm = nextRealm;
    _terrainBuilder.realm = nextRealm;
    if (_scene == null || _worldRoot == null) {
      initSimulation(rebuildAgentNodes: false);
      return;
    }

    _attachEpoch++;
    _peekAllHouses = false;
    _peekedStructureIds.clear();
    _worldRoot!.remove(_waterNode);
    _horizonRidgesNode.visible = _realm != ShowcaseRealm.tsuma;
    _waterNode = _buildWaterForRealm();
    _worldRoot!.add(_waterNode);
    _bridgeNode.visible = _realm == ShowcaseRealm.shukubaValley;

    initSimulation();
    _rebuildGraphNodes();
    _rebuildPreviewNode();
    await _attachHeroGlbModels();
  }

  void initSimulation({
    ShukubaGraph? initialGraph,
    bool rebuildAgentNodes = true,
  }) {
    _clearIncrementalCaches();
    _graph =
        initialGraph ??
        switch (_realm) {
          ShowcaseRealm.minatoJo => buildMinatoJoGraph(
            _terrainBuilder.sampleGroundHeight,
          ),
          ShowcaseRealm.tsuma => TsumaTerrain.buildBareLandGraph(),
          ShowcaseRealm.shukubaValley => buildStarterShukubaGraph(
            _terrainBuilder.sampleGroundHeight,
          ),
        };
    _initAgents(rebuildNodes: rebuildAgentNodes);
  }

  void _clearIncrementalCaches() {
    _terrainBuilder.markAllDirty();
    _terrainChunkNodes.clear();
    _tanadaNode = null;
    _mitsukeNode = null;
    _terrainContainerNode.removeAll();
    _gorgeDressingNode.removeAll();
    _roadsNode.removeAll();
    _terracesNode.removeAll();
    _wallsNode.removeAll();
    _structuresNode.removeAll();
    _heroPropsNode.removeAll();
    if (_minatoSeawallNode != null) {
      _worldRoot?.remove(_minatoSeawallNode!);
      _minatoSeawallNode = null;
    }
    if (_outerApronNode != null) {
      _worldRoot?.remove(_outerApronNode!);
      _outerApronNode = null;
    }
    if (_vistaMountainsNode != null) {
      _worldRoot?.remove(_vistaMountainsNode!);
      _vistaMountainsNode = null;
    }
    if (_skyCloudDomeNode != null) {
      _worldRoot?.remove(_skyCloudDomeNode!);
      _skyCloudDomeNode = null;
    }
    _structureNodes.clear();
    _buildingPeekRigs.clear();
    _tsumaPeekRigs.clear();
    _structureTreeRigs.clear();
    _propTreeRigs.clear();
    _vesselRigs.clear();
    _lanternSpansNode.removeAll();
    _builtRoads = null;
    _builtTerraces = null;
    _builtWalls = null;
    _builtLanternSpans = null;
    _dirtyFloraChunkIndices
      ..clear()
      ..addAll(Iterable<int>.generate(TerrainConfig.chunkCount));
    _floraChunkNodes.clear();
    _floraNode.removeAll();
    _atmosphereMistNode.removeAll();
    _atmosphereNode.removeAll();
    _atmosphereMistNode.parent?.remove(_atmosphereMistNode);
    _riverMistNodes = const [];
    _wardSteamNodes = const [];
    _lanternHalosNode = null;
    _airborneMotesNode = null;
    _lastAtmosphereGraph = null;
    _agentNodes.clear();
    _agentRigs.clear();
    _agentObstacles = null;
    _agentsNode.removeAll();
    _seenEmissives.clear();
    _cachedShojiEmissives.clear();
    _cachedLanternEmissives.clear();
    _lastSyncedEmissiveNightFactor = double.nan;
  }

  void _initAgents({bool rebuildNodes = true}) {
    _rebuildAgentObstacles();
    if (_realm == ShowcaseRealm.tsuma) {
      _simAgents.clear();
      if (rebuildNodes) {
        _rebuildAgentNodes();
      }
      return;
    }
    if (_realm == ShowcaseRealm.minatoJo) {
      final minatoAgents = buildMinatoStreetAgents(sampleGroundHeight);
      _simAgents
        ..clear()
        ..addAll([
          for (final a in minatoAgents)
            _SimAgent(
              id: a.id,
              role: a.role,
              position: a.position,
              waypoints: a.waypoints,
              carriesLantern: a.carriesLantern,
              speed: a.speed,
              bobPhase: a.bobPhase,
            ),
        ]);
      if (rebuildNodes) {
        _rebuildAgentNodes();
      }
      return;
    }

    _simAgents
      ..clear()
      ..addAll([
        _SimAgent(
          id: EntityId.validated('townsfolk_kaido_1'),
          role: StreetAgentRole.townsfolk,
          position: Vec3(-16, sampleGroundHeight(-16, 0.08), 0.08),
          waypoints: [
            Vec3(-18, sampleGroundHeight(-18, 0.22), 0.22),
            Vec3(-6, sampleGroundHeight(-6, -0.05), -0.05),
            Vec3(0, sampleGroundHeight(0, 0), 0),
            Vec3(12.6, sampleGroundHeight(12.6, -0.12), -0.12),
            Vec3(15.3, sampleGroundHeight(15.3, -0.15), -0.15),
            Vec3(20.2, sampleGroundHeight(20.2, 0.30), 0.30),
            Vec3(15.3, sampleGroundHeight(15.3, -0.15), -0.15),
            Vec3(12.6, sampleGroundHeight(12.6, -0.12), -0.12),
            Vec3(0, sampleGroundHeight(0, 0), 0),
            Vec3(-6, sampleGroundHeight(-6, -0.05), -0.05),
          ],
          speed: 1.65,
        ),
        _SimAgent(
          id: EntityId.validated('lantern_innkeeper'),
          role: StreetAgentRole.lanternWatchman,
          position: Vec3(-9.5, sampleGroundHeight(-9.5, -0.16), -0.16),
          waypoints: [
            Vec3(-9.5, sampleGroundHeight(-9.5, -0.16), -0.16),
            Vec3(0, sampleGroundHeight(0, 0.15), 0.15),
            Vec3(10.6, sampleGroundHeight(10.6, 0.25), 0.25),
            Vec3(10.6, sampleGroundHeight(10.6, 3.6), 3.6),
            Vec3(9.2, sampleGroundHeight(9.2, 6.2), 6.2),
            Vec3(9.2, sampleGroundHeight(9.2, 8.8), 8.8),
            Vec3(9.2, sampleGroundHeight(9.2, 6.2), 6.2),
            Vec3(10.6, sampleGroundHeight(10.6, 3.6), 3.6),
            Vec3(10.6, sampleGroundHeight(10.6, 0.25), 0.25),
            Vec3(0, sampleGroundHeight(0, 0.15), 0.15),
          ],
          carriesLantern: true,
          speed: 1.35,
          bobPhase: 1.4,
        ),
        _SimAgent(
          id: EntityId.validated('merchant_traveler'),
          role: StreetAgentRole.nightSmuggler,
          position: Vec3(9.1, sampleGroundHeight(9.1, 12.2), 12.2),
          waypoints: [
            Vec3(9.1, sampleGroundHeight(9.1, 12.2), 12.2),
            Vec3(9.2, sampleGroundHeight(9.2, 8.8), 8.8),
            Vec3(9.2, sampleGroundHeight(9.2, 6.2), 6.2),
            Vec3(10.6, sampleGroundHeight(10.6, 3.6), 3.6),
            Vec3(10.6, sampleGroundHeight(10.6, 0.2), 0.2),
            Vec3(0, sampleGroundHeight(0, -0.2), -0.2),
            Vec3(-8.2, sampleGroundHeight(-8.2, -0.4), -0.4),
            Vec3(-8.3, sampleGroundHeight(-8.3, -5.4), -5.4),
            Vec3(-8.9, sampleGroundHeight(-8.9, -8.9), -8.9),
            Vec3(-10.4, sampleGroundHeight(-10.4, -10.8), -10.8),
            Vec3(-8.9, sampleGroundHeight(-8.9, -8.9), -8.9),
            Vec3(-8.3, sampleGroundHeight(-8.3, -5.4), -5.4),
            Vec3(-8.2, sampleGroundHeight(-8.2, -0.4), -0.4),
            Vec3(0, sampleGroundHeight(0, -0.2), -0.2),
            Vec3(10.6, sampleGroundHeight(10.6, 0.2), 0.2),
            Vec3(10.6, sampleGroundHeight(10.6, 3.6), 3.6),
            Vec3(9.2, sampleGroundHeight(9.2, 6.2), 6.2),
            Vec3(9.2, sampleGroundHeight(9.2, 8.8), 8.8),
          ],
          speed: 1.55,
          bobPhase: 2.8,
        ),
      ]);

    if (rebuildNodes) {
      _rebuildAgentNodes();
    }
  }

  static Node? _findNodeByName(Node root, String targetName) {
    if (root.name == targetName || root.name.contains(targetName)) {
      return root;
    }
    for (final child in root.children) {
      final found = _findNodeByName(child, targetName);
      if (found != null) {
        return found;
      }
    }
    return null;
  }

  static const List<String> _heroAgentAssetPaths = <String>[
    'assets/models/edo_person_merchant.glb',
    'assets/models/edo_person_townswoman.glb',
    'assets/models/edo_person_porter.glb',
    'assets/models/edo_person_watchman.glb',
    'assets/models/edo_person_samurai.glb',
    'assets/models/edo_person_monk.glb',
  ];

  static String _heroAgentAssetFor(_SimAgent agent) {
    if (agent.role == StreetAgentRole.lanternWatchman || agent.carriesLantern) {
      return 'assets/models/edo_person_watchman.glb';
    }
    final name = agent.id.value.toLowerCase();
    if (name.contains('samurai') ||
        name.contains('courier') ||
        name.contains('guard')) {
      return 'assets/models/edo_person_samurai.glb';
    }
    if (name.contains('monk') || name.contains('shrine')) {
      return 'assets/models/edo_person_monk.glb';
    }
    if (name.contains('porter') || name.contains('dock')) {
      return 'assets/models/edo_person_porter.glb';
    }
    if (name.contains('townswoman') || name.contains('shopper')) {
      return 'assets/models/edo_person_townswoman.glb';
    }
    if (name.contains('merchant')) {
      return 'assets/models/edo_person_merchant.glb';
    }
    if (agent.role == StreetAgentRole.nightSmuggler) {
      return agent.id.value.hashCode.abs().isEven
          ? 'assets/models/edo_person_samurai.glb'
          : 'assets/models/edo_person_porter.glb';
    }
    return switch (agent.id.value.hashCode.abs() % 4) {
      0 => 'assets/models/edo_person_merchant.glb',
      1 => 'assets/models/edo_person_townswoman.glb',
      2 => 'assets/models/edo_person_porter.glb',
      _ => 'assets/models/edo_person_monk.glb',
    };
  }

  @visibleForTesting
  static ({Animation? walk, Animation? idle}) selectAgentAnimations(
    List<Animation> animations,
  ) {
    if (animations.isEmpty) {
      return (walk: null, idle: null);
    }
    Animation? walkAnim;
    Animation? idleAnim;
    for (final anim in animations) {
      final lower = anim.name.toLowerCase();
      if (walkAnim == null &&
          (lower.contains('walk') ||
              lower.contains('stride') ||
              lower.contains('run'))) {
        walkAnim = anim;
      } else if (idleAnim == null &&
          (lower.contains('idle') ||
              lower.contains('wait') ||
              lower.contains('stand'))) {
        idleAnim = anim;
      }
    }
    walkAnim ??= animations.first;
    if (identical(idleAnim, walkAnim)) {
      idleAnim = null;
    }
    return (walk: walkAnim, idle: idleAnim);
  }

  static ({AnimationClip? walkClip, AnimationClip? idleClip})
  _bindSkeletalAgentClips(Node cloned, double phaseOffset) {
    final selected = selectAgentAnimations(cloned.parsedAnimations);
    if (selected.walk == null) {
      return (walkClip: null, idleClip: null);
    }
    final walkClip = cloned.createAnimationClip(selected.walk!)
      ..loop = true
      ..weight = 1
      ..playbackTime = phaseOffset
      ..play();
    AnimationClip? idleClip;
    if (selected.idle != null) {
      idleClip = cloned.createAnimationClip(selected.idle!)
        ..loop = true
        ..weight = 0
        ..playbackTime = phaseOffset
        ..play();
    }
    return (walkClip: walkClip, idleClip: idleClip);
  }

  void _rebuildAgentNodes() {
    if (_scene == null) {
      return;
    }
    _agentsNode.removeAll();
    _agentNodes.clear();
    _agentRigs.clear();

    for (final agent in _simAgents) {
      final heroAsset = _heroAgentAssetFor(agent);
      final proto = _heroStructurePrototypes[heroAsset];
      late final Node node;
      if (proto != null) {
        final cloned = proto.clone();
        final clips = _bindSkeletalAgentClips(cloned, agent.bobPhase * 0.25);
        _agentRigs[agent.id] = _AgentRig(
          legL: clips.walkClip == null
              ? _findNodeByName(cloned, 'person_leg_l')
              : null,
          legR: clips.walkClip == null
              ? _findNodeByName(cloned, 'person_leg_r')
              : null,
          upper: clips.walkClip == null
              ? _findNodeByName(cloned, 'person_upper')
              : null,
          walkClip: clips.walkClip,
          idleClip: clips.idleClip,
        );
        node = Node(name: 'hero_agent_${agent.id.value}')
          ..position = agent.position.toVector3()
          ..rotation = Quaternion.axisAngle(Vector3(0, 1, 0), agent.yawRadians)
          ..add(cloned);
      } else {
        node = _kitBuilder.buildStreetAgentNode(agent.role, _resolveMaterial)
          ..position = agent.position.toVector3()
          ..rotation = Quaternion.axisAngle(Vector3(0, 1, 0), agent.yawRadians);
      }

      _agentNodes[agent.id] = node;
      _agentsNode.add(node);
    }
  }

  @override
  void applyGraph(ShukubaGraph nextGraph) {
    if (identical(_graph, nextGraph) && _roadsNode.children.isNotEmpty) {
      return;
    }

    _markGraphDeltaDirty(_graph, nextGraph);
    _graph = nextGraph;
    _rebuildAgentObstacles();
    _rebuildGraphNodes();
  }

  void _markFloraDirty(Aabb2 bounds) {
    const margin = 3.5;
    final minCx =
        ((bounds.min.x - margin - TerrainConfig.minX) / TerrainConfig.chunkSpan)
            .floor()
            .clamp(0, TerrainConfig.gridDimension - 1);
    final maxCx =
        ((bounds.max.x + margin - TerrainConfig.minX) / TerrainConfig.chunkSpan)
            .floor()
            .clamp(0, TerrainConfig.gridDimension - 1);
    final minCz =
        ((bounds.min.y - margin - TerrainConfig.minZ) / TerrainConfig.chunkSpan)
            .floor()
            .clamp(0, TerrainConfig.gridDimension - 1);
    final maxCz =
        ((bounds.max.y + margin - TerrainConfig.minZ) / TerrainConfig.chunkSpan)
            .floor()
            .clamp(0, TerrainConfig.gridDimension - 1);

    for (var cz = minCz; cz <= maxCz; cz++) {
      for (var cx = minCx; cx <= maxCx; cx++) {
        _dirtyFloraChunkIndices.add(cz * TerrainConfig.gridDimension + cx);
      }
    }
  }

  void _markGraphDeltaDirty(ShukubaGraph prev, ShukubaGraph next) {
    Aabb2? boundsForPoints(List<Vec3> pts, double pad) {
      if (pts.isEmpty) return null;
      var minX = pts.first.x;
      var maxX = pts.first.x;
      var minZ = pts.first.z;
      var maxZ = pts.first.z;
      for (var i = 1; i < pts.length; i++) {
        final p = pts[i];
        if (p.x < minX) minX = p.x;
        if (p.x > maxX) maxX = p.x;
        if (p.z < minZ) minZ = p.z;
        if (p.z > maxZ) maxZ = p.z;
      }
      return Aabb2.minMax(
        Vector2(minX - pad, minZ - pad),
        Vector2(maxX + pad, maxZ + pad),
      );
    }

    void markPoints(List<Vec3> pts, double pad) {
      final box = boundsForPoints(pts, pad);
      if (box == null) return;
      _terrainBuilder.markDirty(box);
      _markFloraDirty(box);
    }

    void markFloraOnlyPoints(List<Vec3> pts, double pad) {
      final box = boundsForPoints(pts, pad);
      if (box == null) return;
      _markFloraDirty(box);
    }

    void markStructure(PlacedStructure s) {
      final halfR =
          math.max(s.spec.footprintWidth, s.spec.footprintDepth) * 0.5 + 0.5;
      final box = Aabb2.minMax(
        Vector2(s.position.x - halfR, s.position.z - halfR),
        Vector2(s.position.x + halfR, s.position.z + halfR),
      );
      _terrainBuilder.markDirty(box);
      _markFloraDirty(box);
    }

    final prevRoads = <EntityId, RoadSpline>{
      for (final r in prev.roads) r.id: r,
    };
    final nextRoads = <EntityId, RoadSpline>{
      for (final r in next.roads) r.id: r,
    };
    for (final entry in prevRoads.entries) {
      if (nextRoads[entry.key] != entry.value) {
        markPoints(
          entry.value.controlPoints,
          entry.value.widthMeters * 0.5 + 3.0,
        );
      }
    }
    for (final entry in nextRoads.entries) {
      if (prevRoads[entry.key] != entry.value) {
        markPoints(
          entry.value.controlPoints,
          entry.value.widthMeters * 0.5 + 3.0,
        );
      }
    }

    final prevTerraces = <EntityId, TerraceCourse>{
      for (final t in prev.terraces) t.id: t,
    };
    final nextTerraces = <EntityId, TerraceCourse>{
      for (final t in next.terraces) t.id: t,
    };
    for (final entry in prevTerraces.entries) {
      if (nextTerraces[entry.key] != entry.value) {
        markPoints(entry.value.crestPoints, entry.value.depthMeters + 6.0);
      }
    }
    for (final entry in nextTerraces.entries) {
      if (prevTerraces[entry.key] != entry.value) {
        markPoints(entry.value.crestPoints, entry.value.depthMeters + 6.0);
      }
    }

    final prevWalls = <EntityId, CourtyardWall>{
      for (final w in prev.walls) w.id: w,
    };
    final nextWalls = <EntityId, CourtyardWall>{
      for (final w in next.walls) w.id: w,
    };
    for (final entry in prevWalls.entries) {
      if (nextWalls[entry.key] != entry.value) {
        markFloraOnlyPoints(
          entry.value.controlPoints,
          entry.value.thicknessMeters * 0.5 + 2.5,
        );
      }
    }
    for (final entry in nextWalls.entries) {
      if (prevWalls[entry.key] != entry.value) {
        markFloraOnlyPoints(
          entry.value.controlPoints,
          entry.value.thicknessMeters * 0.5 + 2.5,
        );
      }
    }

    for (final entry in prev.structures.entries) {
      if (next.structures[entry.key] != entry.value) {
        markStructure(entry.value);
      }
    }
    for (final entry in next.structures.entries) {
      if (prev.structures[entry.key] != entry.value) {
        markStructure(entry.value);
      }
    }
  }

  @override
  void syncPreview(BuildPreview preview) {
    if (_activePreview == preview) {
      return;
    }
    _activePreview = preview;
    _rebuildPreviewNode();
  }

  void _rebuildPreviewNode() {
    if (_scene == null) {
      return;
    }
    _previewNode.removeAll();
    if (_activePreview is! NoBuildPreview) {
      _previewNode.add(
        _kitBuilder.buildPreviewNode(
          _activePreview,
          _resolveMaterial,
          sampleGroundHeight,
        ),
      );
    }
  }

  void _rebuildTerrainAndWayNodes() {
    if (_scene == null) {
      return;
    }

    if (_realm == ShowcaseRealm.tsuma) {
      if (_terrainChunkNodes.isEmpty) {
        _terrainContainerNode.removeAll();
        final tsumaRoot = _terrainBuilder.buildTsumaTerrainRootNode(
          _resolveMaterial,
        );
        _terrainChunkNodes[0] = tsumaRoot;
        _terrainContainerNode
          ..add(tsumaRoot)
          ..shadowStatic = true
          ..add(TsumaCityPlan.buildCityPlanRootNode(sampleGroundHeight));
      }
      _builtRoads = _graph.roads;
      _builtTerraces = _graph.terraces;
      _builtWalls = _graph.walls;
      return;
    }

    if (_minatoSeawallNode == null && _realm == ShowcaseRealm.minatoJo) {
      _minatoSeawallNode = _terrainBuilder.buildMinatoSeawallNode(
        _resolveMaterial,
      );
      _worldRoot?.add(_minatoSeawallNode!);
    }
    if (_outerApronNode == null) {
      _outerApronNode = _terrainBuilder.buildOuterTerrainApronNode(
        _resolveMaterial,
        terraces: _graph.terraces,
        roads: _graph.roads,
      );
      _worldRoot?.add(_outerApronNode!);
    }

    if (_terrainChunkNodes.isEmpty) {
      _terrainContainerNode.removeAll();
      for (var cz = 0; cz < TerrainConfig.gridDimension; cz++) {
        for (var cx = 0; cx < TerrainConfig.gridDimension; cx++) {
          final idx = cz * TerrainConfig.gridDimension + cx;
          final chunkNode = _terrainBuilder.buildTerrainChunkNode(
            cx,
            cz,
            _resolveMaterial,
            terraces: _graph.terraces,
            roads: _graph.roads,
            structures: _graph.structures.values,
          );
          _terrainChunkNodes[idx] = chunkNode;
          _terrainContainerNode.add(chunkNode);
        }
      }
      if (_realm == ShowcaseRealm.shukubaValley) {
        _tanadaNode = markSubtreeShadowStatic(
          _terrainBuilder.buildTanadaPaddiesNode(_resolveMaterial),
        );
        _mitsukeNode = markSubtreeShadowStatic(
          _terrainBuilder.buildMitsukeCheckpointsNode(_resolveMaterial),
        );
        _terrainContainerNode
          ..add(_tanadaNode!)
          ..add(_mitsukeNode!);
      }
      _terrainContainerNode.shadowStatic = true;
    } else if (_terrainBuilder.dirtyChunkIndices.isNotEmpty) {
      final dirty = _terrainBuilder.dirtyChunkIndices.toList()..sort();
      for (final idx in dirty) {
        final prevNode = _terrainChunkNodes.remove(idx);
        if (prevNode != null) {
          _terrainContainerNode.remove(prevNode);
        }
        final cx = idx % TerrainConfig.gridDimension;
        final cz = idx ~/ TerrainConfig.gridDimension;
        final nextNode = _terrainBuilder.buildTerrainChunkNode(
          cx,
          cz,
          _resolveMaterial,
          terraces: _graph.terraces,
          roads: _graph.roads,
          structures: _graph.structures.values,
        );
        _terrainChunkNodes[idx] = nextNode;
        _terrainContainerNode.add(nextNode);
      }
    }

    final roadsChanged =
        _builtRoads == null || !listEquals(_builtRoads, _graph.roads);
    final terracesChanged =
        _builtTerraces == null || !listEquals(_builtTerraces, _graph.terraces);
    final wallsChanged =
        _builtWalls == null || !listEquals(_builtWalls, _graph.walls);

    if (roadsChanged || terracesChanged) {
      _gorgeDressingNode.removeAll();
      if (_realm == ShowcaseRealm.shukubaValley) {
        _gorgeDressingNode.add(
          markSubtreeShadowStatic(
            _terrainBuilder.buildGorgeDressingNode(
              _resolveMaterial,
              roads: _graph.roads,
            ),
          ),
        );
      }

      _roadsNode.removeAll();
      for (final road in _graph.roads) {
        _roadsNode.add(
          markSubtreeShadowStatic(
            _terrainBuilder.buildRoadNode(
              road,
              _resolveMaterial,
              sampleGroundHeight,
              allRoads: _graph.roads,
              terraces: _graph.terraces,
            ),
          ),
        );
      }

      _terracesNode.removeAll();
      for (final terrace in _graph.terraces) {
        _terracesNode.add(
          markSubtreeShadowStatic(
            _terrainBuilder.buildTerraceNode(
              terrace,
              _resolveMaterial,
              roads: _graph.roads,
              allTerraces: _graph.terraces,
            ),
          ),
        );
      }
    }

    if (wallsChanged || roadsChanged || terracesChanged) {
      _wallsNode.removeAll();
      for (final wall in _graph.walls) {
        _wallsNode.add(
          markSubtreeShadowStatic(
            _terrainBuilder.buildWallNode(
              wall,
              _resolveMaterial,
              sampleGroundHeight,
            ),
          ),
        );
      }
    }

    _builtRoads = _graph.roads;
    _builtTerraces = _graph.terraces;
    _builtWalls = _graph.walls;
  }

  void _rebuildArchitectureAndAgentNodes() {
    if (_scene == null) {
      return;
    }

    final staleIds = <EntityId>[];
    for (final entry in _structureNodes.entries) {
      final next = _graph.structures[entry.key];
      if (next == null || next != entry.value.data) {
        staleIds.add(entry.key);
      }
    }
    for (final id in staleIds) {
      final removed = _structureNodes.remove(id)!;
      _buildingPeekRigs.remove(id);
      if (!_graph.structures.containsKey(id)) {
        _peekedStructureIds.remove(id);
      }
      _structureTreeRigs.remove(id);
      _structuresNode.remove(removed.node);
    }
    for (final entry in _graph.structures.entries) {
      if (_structureNodes.containsKey(entry.key)) {
        continue;
      }
      final built = _buildStructureOrHeroNode(entry.value);
      _structureNodes[entry.key] = (data: entry.value, node: built);
      _structuresNode.add(built);
    }

    if (_builtLanternSpans == null ||
        !listEquals(_builtLanternSpans, _graph.lanternSpans)) {
      _lanternSpansNode.removeAll();
      for (final span in _graph.lanternSpans) {
        _lanternSpansNode.add(
          markSubtreeShadowStatic(
            _kitBuilder.buildLanternSpanNode(span, _resolveMaterial),
          ),
        );
      }
      _builtLanternSpans = _graph.lanternSpans;
    }

    if (_agentNodes.isEmpty) {
      _rebuildAgentNodes();
    }
  }

  static bool _isSteamStructure(StructureKind kind) => switch (kind) {
    StructureKind.chaya ||
    StructureKind.marketStall ||
    StructureKind.minka => true,
    _ => false,
  };

  static bool _isLanternStructure(StructureKind kind) => switch (kind) {
    StructureKind.chaya ||
    StructureKind.machiya ||
    StructureKind.minka ||
    StructureKind.marketStall ||
    StructureKind.toriiGate ||
    StructureKind.karesansuiGarden => true,
    _ => false,
  };

  bool _anyMatchingStructureChanged(
    ShukubaGraph prev,
    ShukubaGraph next,
    bool Function(StructureKind kind) predicate,
  ) {
    for (final entry in prev.structures.entries) {
      if (predicate(entry.value.kind) &&
          next.structures[entry.key] != entry.value) {
        return true;
      }
    }
    for (final entry in next.structures.entries) {
      if (predicate(entry.value.kind) &&
          prev.structures[entry.key] != entry.value) {
        return true;
      }
    }
    return false;
  }

  void _rebuildFloraAtmosphereAndPreviewNodes() {
    if (_scene == null) {
      return;
    }

    if (_realm == ShowcaseRealm.tsuma) {
      if (_floraChunkNodes.isEmpty) {
        _floraNode.removeAll();
        final tsumaFlora = _floraBuilder.buildTsumaFloraNode(
          resolveMaterial: _resolveMaterial,
          terrain: _terrainBuilder.tsumaTerrain,
        );
        _floraChunkNodes[0] = tsumaFlora;
        _floraNode.add(tsumaFlora);
        _dirtyFloraChunkIndices.clear();
      }
      if (_lastAtmosphereGraph == null) {
        _atmosphereNode.removeAll();
        _atmosphereMistNode.removeAll();
        _riverMistNodes = _atmosphereBuilder.buildTsumaMistNodes(
          _resolveMaterial,
        );
        _riverMistNodes.forEach(_atmosphereMistNode.add);
        _wardSteamNodes = const [];
        _atmosphereNode.add(_atmosphereMistNode);
        _lanternHalosNode = null;
        _airborneMotesNode = _atmosphereBuilder.buildTsumaAirborneMotesNode(
          resolveMaterial: _resolveMaterial,
          sampleGroundY: sampleGroundHeight,
        );
        _atmosphereNode.add(_airborneMotesNode!);
        _lastAtmosphereGraph = _graph;
      }
      _rebuildPreviewNode();
      return;
    }

    final rebuildAll = _floraChunkNodes.isEmpty;
    if (rebuildAll || _dirtyFloraChunkIndices.isNotEmpty) {
      final targetChunks = rebuildAll
          ? null
          : Set<int>.of(_dirtyFloraChunkIndices);
      if (rebuildAll) {
        _floraNode.removeAll();
      } else {
        for (final idx in targetChunks!) {
          final prevNode = _floraChunkNodes.remove(idx);
          if (prevNode != null) {
            _floraNode.remove(prevNode);
          }
        }
      }
      final rebuilt = _floraBuilder.buildFloraChunkNodes(
        graph: _graph,
        resolveMaterial: _resolveMaterial,
        sampleGroundY: sampleGroundHeight,
        realm: _realm,
        onlyChunks: targetChunks,
      );
      final orderedKeys = rebuilt.keys.toList()..sort();
      for (final idx in orderedKeys) {
        final chunkNode = markSubtreeShadowStatic(rebuilt[idx]!);
        _floraChunkNodes[idx] = chunkNode;
        _floraNode.add(chunkNode);
      }
      _dirtyFloraChunkIndices.clear();
    }

    final prevAtmosGraph = _lastAtmosphereGraph;
    if (prevAtmosGraph == null) {
      _atmosphereNode.removeAll();
      _atmosphereMistNode.removeAll();
      _riverMistNodes = _realm == ShowcaseRealm.shukubaValley
          ? _atmosphereBuilder.buildRiverMistNodes(_resolveMaterial)
          : const [];
      _riverMistNodes.forEach(_atmosphereMistNode.add);
      _wardSteamNodes = _atmosphereBuilder.buildWardSteamAndHazeNodes(
        graph: _graph,
        resolveMaterial: _resolveMaterial,
        sampleGroundY: sampleGroundHeight,
      );
      _wardSteamNodes.forEach(_atmosphereMistNode.add);
      _atmosphereNode.add(_atmosphereMistNode);

      _lanternHalosNode = _atmosphereBuilder.buildLanternHalosNode(
        graph: _graph,
        resolveMaterial: _resolveMaterial,
      );
      if (_lanternHalosNode != null) {
        _atmosphereNode.add(_lanternHalosNode!);
      }

      _airborneMotesNode = _atmosphereBuilder.buildAirborneMotesNode(
        graph: _graph,
        resolveMaterial: _resolveMaterial,
        sampleGroundY: sampleGroundHeight,
      );
      if (_airborneMotesNode != null) {
        _atmosphereNode.add(_airborneMotesNode!);
      }
    } else {
      final steamChanged =
          !listEquals(prevAtmosGraph.walls, _graph.walls) ||
          !listEquals(prevAtmosGraph.roads, _graph.roads) ||
          _anyMatchingStructureChanged(
            prevAtmosGraph,
            _graph,
            _isSteamStructure,
          );
      if (steamChanged) {
        _wardSteamNodes.forEach(_atmosphereMistNode.remove);
        _wardSteamNodes = _atmosphereBuilder.buildWardSteamAndHazeNodes(
          graph: _graph,
          resolveMaterial: _resolveMaterial,
          sampleGroundY: sampleGroundHeight,
        );
        _wardSteamNodes.forEach(_atmosphereMistNode.add);
      }

      final halosChanged =
          !listEquals(prevAtmosGraph.lanternSpans, _graph.lanternSpans) ||
          _anyMatchingStructureChanged(
            prevAtmosGraph,
            _graph,
            _isLanternStructure,
          );
      if (halosChanged) {
        if (_lanternHalosNode != null) {
          _atmosphereNode.remove(_lanternHalosNode!);
        }
        _lanternHalosNode = _atmosphereBuilder.buildLanternHalosNode(
          graph: _graph,
          resolveMaterial: _resolveMaterial,
        );
        if (_lanternHalosNode != null) {
          _atmosphereNode.add(_lanternHalosNode!);
        }
      }

      final motesChanged = _anyMatchingStructureChanged(
        prevAtmosGraph,
        _graph,
        (kind) => kind == StructureKind.mapleCluster,
      );
      if (motesChanged) {
        if (_airborneMotesNode != null) {
          _atmosphereNode.remove(_airborneMotesNode!);
        }
        _airborneMotesNode = _atmosphereBuilder.buildAirborneMotesNode(
          graph: _graph,
          resolveMaterial: _resolveMaterial,
          sampleGroundY: sampleGroundHeight,
        );
        if (_airborneMotesNode != null) {
          _atmosphereNode.add(_airborneMotesNode!);
        }
      }
    }
    _lastAtmosphereGraph = _graph;

    _rebuildPreviewNode();
  }

  void _rebuildGraphNodes() {
    if (_scene == null) {
      return;
    }
    _rebuildTerrainAndWayNodes();
    _rebuildArchitectureAndAgentNodes();
    _rebuildFloraAtmosphereAndPreviewNodes();
  }

  static double _lerpAngle(double a, double b, double t) {
    var diff = (b - a) % (math.pi * 2);
    if (diff > math.pi) {
      diff -= math.pi * 2;
    } else if (diff < -math.pi) {
      diff += math.pi * 2;
    }
    return a + diff * t;
  }

  static void _applyTreeWindPose(
    _TreeWindRig rig,
    double timeSec,
    double gust,
  ) {
    const windDirX = 0.7808688;
    const windDirZ = 0.6246950;
    final wavePhase =
        (rig.worldX * windDirX + rig.worldZ * windDirZ) * 0.095 -
        timeSec * 0.85;
    final gustEnv =
        0.45 +
        0.55 *
            (0.5 +
                0.5 *
                    (0.65 * math.sin(wavePhase) +
                        0.35 * math.sin(wavePhase * 0.47 + 1.3)));
    final along =
        (0.32 +
            0.52 * math.sin(timeSec * 0.92 + wavePhase + rig.phaseSeed * 0.7) +
            0.24 *
                math.sin(
                  timeSec * 1.87 - wavePhase * 0.6 + rig.phaseSeed * 2.13,
                ) +
            0.09 * math.sin(timeSec * 3.45 + rig.phaseSeed * 4.71)) *
        gustEnv *
        gust;
    final across =
        (0.45 * math.sin(timeSec * 1.28 + rig.phaseSeed * 1.9) +
            0.25 * math.sin(timeSec * 3.1 + rig.phaseSeed * 3.7)) *
        gustEnv *
        gust *
        0.38;
    final leanAxis = Vector3(rig.localWindZ, 0, -rig.localWindX);
    final crossAxis = Vector3(rig.localWindX, 0, rig.localWindZ);

    rig.primaryPivot.rotation =
        rig.basePrimaryRot *
        Quaternion.axisAngle(leanAxis, along * rig.primaryAmp) *
        Quaternion.axisAngle(crossAxis, across * rig.primaryAmp);

    if (rig.secondaryPivot case final sec?) {
      sec.rotation =
          rig.baseSecondaryRot! *
          Quaternion.axisAngle(leanAxis, along * rig.secondaryAmp) *
          Quaternion.axisAngle(crossAxis, across * rig.secondaryAmp);
    }

    if (rig.scalePivot case final sp?) {
      final baseS = rig.baseScale!;
      final breath =
          0.008 *
          math.sin(timeSec * 1.65 + wavePhase + rig.phaseSeed * 3.1) *
          gustEnv *
          gust;
      sp.scale = Vector3(
        baseS.x * (1.0 + breath * rig.localWindX.abs()),
        baseS.y,
        baseS.z * (1.0 + breath * rig.localWindZ.abs()),
      );
    }
  }

  void _stepWindAndHarborMotion(TimeOfDayRig rig) {
    final gust = rig.windGustStrength;
    final timeSec = _walkTime;
    for (final tree in _structureTreeRigs.values) {
      _applyTreeWindPose(tree, timeSec, gust);
    }
    for (final shrub in _propTreeRigs) {
      _applyTreeWindPose(shrub, timeSec, gust);
    }

    if (_vesselRigs.isEmpty) {
      return;
    }
    final waterGust = gust.clamp(0.5, 1.5);
    for (final vessel in _vesselRigs) {
      final ph0 =
          vessel.baseX * (-0.78) * 0.39 +
          vessel.baseZ * (-0.62) * 0.39 -
          timeSec * 1.35;
      final ph1 =
          vessel.baseX * (-0.34) * 0.60 +
          vessel.baseZ * 0.94 * 0.60 -
          timeSec * 1.68;
      final heaveAmp = vessel.isLargeShip ? 0.055 : 0.075;
      final rollAmp = vessel.isLargeShip ? 0.022 : 0.042;
      final pitchAmp = vessel.isLargeShip ? 0.011 : 0.024;
      final heave =
          (math.sin(ph0) * 0.65 + math.sin(ph1) * 0.35) * heaveAmp * waterGust;
      final roll =
          (math.cos(ph0) * 0.65 + math.cos(ph1) * 0.35) * rollAmp * waterGust;
      final pitch =
          (math.sin(ph0 + 0.9) * 0.6 + math.cos(ph1) * 0.4) *
          pitchAmp *
          waterGust;
      vessel.node
        ..position = Vector3(vessel.baseX, vessel.baseY + heave, vessel.baseZ)
        ..rotation =
            Quaternion.axisAngle(Vector3(0, 1, 0), vessel.baseYaw) *
            Quaternion.axisAngle(Vector3(0, 0, 1), roll) *
            Quaternion.axisAngle(Vector3(1, 0, 0), pitch);
    }
  }

  @override
  void step(double dtSeconds, {required TimeOfDayRig rig}) {
    syncEmissives(rig);
    _walkTime += dtSeconds;
    _stepWindAndHarborMotion(rig);
    if (_simAgents.isEmpty) return;
    final obstacles = agentObstacles;

    for (final agent in _simAgents) {
      final target = agent.waypoints[agent.currentWaypointIndex];
      final prevX = agent.position.x;
      final prevZ = agent.position.z;

      if (agent.dwellSeconds > 0) {
        agent.dwellSeconds = math.max(0, agent.dwellSeconds - dtSeconds);
        agent.velocity *= (1.0 - dtSeconds * 6.0).clamp(0.0, 1.0);
        final resolved = obstacles.resolvePosition(prevX, prevZ, prevX, prevZ);
        if (resolved.hit) {
          agent.position = Vec3(
            resolved.x,
            sampleGroundHeight(resolved.x, resolved.z),
            resolved.z,
          );
        }
      } else {
        final currentPosV = Vector3(prevX, agent.position.y, prevZ);
        final targetPosV = Vector3(target.x, agent.position.y, target.z);
        final steering = Steering.arrive(
          currentPosV,
          agent.velocity,
          targetPosV,
          slowingRadius: 1.35,
          maxSpeed: agent.speed,
          maxForce: 14,
        );
        final avoid = obstacles.computeAvoidanceForce(
          prevX,
          prevZ,
          target.x,
          target.z,
        );

        agent.velocity = Vector3(
          agent.velocity.x + (steering.x + avoid.fx) * dtSeconds,
          0,
          agent.velocity.z + (steering.z + avoid.fz) * dtSeconds,
        );
        final velLen = agent.velocity.length;
        if (velLen > agent.speed) {
          agent.velocity *= agent.speed / velLen;
        }

        final candX = prevX + agent.velocity.x * dtSeconds;
        final candZ = prevZ + agent.velocity.z * dtSeconds;
        final resolved = obstacles.resolvePosition(prevX, prevZ, candX, candZ);
        final groundY = sampleGroundHeight(resolved.x, resolved.z);
        agent.position = Vec3(resolved.x, groundY, resolved.z);

        final dx = resolved.x - prevX;
        final dz = resolved.z - prevZ;
        final moveDist = math.sqrt(dx * dx + dz * dz);
        if (resolved.hit && dtSeconds > 1e-6) {
          agent.velocity = Vector3(dx / dtSeconds, 0, dz / dtSeconds);
        }

        if (moveDist < agent.speed * dtSeconds * 0.18) {
          agent.stuckSeconds += dtSeconds;
          if (agent.stuckSeconds > 1.4) {
            final len = agent.waypoints.length;
            final nextSign = -agent.directionSign;
            agent
              ..directionSign = nextSign
              ..currentWaypointIndex =
                  (agent.currentWaypointIndex + nextSign + len) % len
              ..stuckSeconds = 0
              ..velocity = Vector3.zero();
          }
        } else {
          agent.stuckSeconds = math.max(0, agent.stuckSeconds - dtSeconds * 2);
        }

        if (dtSeconds > 1e-6 && moveDist / dtSeconds > 0.08) {
          final desiredYaw = math.atan2(dx, dz);
          agent.yawRadians = _lerpAngle(
            agent.yawRadians,
            desiredYaw,
            (dtSeconds * 8.5).clamp(0.0, 1.0),
          );
        }

        if (agent.position.horizontalDistanceTo(target) < 0.65) {
          final len = agent.waypoints.length;
          agent.currentWaypointIndex =
              (agent.currentWaypointIndex + agent.directionSign + len) % len;
          if ((agent.currentWaypointIndex + agent.id.value.hashCode).isEven) {
            agent.dwellSeconds =
                0.9 +
                ((agent.id.value.hashCode + agent.currentWaypointIndex * 13)
                            .abs() %
                        5) *
                    0.45;
          }
        }
      }

      final velLen = agent.velocity.length;
      final node = _agentNodes[agent.id];
      if (node != null) {
        final speedRatio = agent.speed > 0
            ? (velLen / agent.speed).clamp(0.0, 1.0)
            : 0.0;
        final rigState = _agentRigs[agent.id];
        final isSkeletal = rigState?.hasSkeletalClips ?? false;
        final phase = _walkTime * 7.2 + agent.bobPhase;
        final bob = isSkeletal
            ? 0.0
            : math.sin(phase).abs() * 0.028 * speedRatio;
        final strideRoll = isSkeletal
            ? 0.0
            : math.sin(phase) * 0.036 * speedRatio;
        final yawRot = Quaternion.axisAngle(Vector3(0, 1, 0), agent.yawRadians);
        final cadenceRot = Quaternion.axisAngle(Vector3(0, 0, 1), strideRoll);
        node
          ..position = Vector3(
            agent.position.x,
            agent.position.y + bob,
            agent.position.z,
          )
          ..rotation = yawRot * cadenceRot;

        if (rigState != null) {
          if (isSkeletal) {
            final walkClip = rigState.walkClip;
            final idleClip = rigState.idleClip;
            if (walkClip != null) {
              if (idleClip != null) {
                walkClip
                  ..weight = speedRatio
                  ..playbackTimeScale = 0.72 + 0.52 * speedRatio;
                idleClip.weight = 1.0 - speedRatio;
              } else {
                walkClip
                  ..weight = 1
                  ..playbackTimeScale = speedRatio > 0.05
                      ? 0.72 + 0.52 * speedRatio
                      : 0.0;
              }
            }
          } else if (speedRatio > 0.05) {
            final legSwing = math.sin(phase) * 0.40 * speedRatio;
            rigState.legL?.rotation =
                rigState.baseLegLRot *
                Quaternion.axisAngle(Vector3(1, 0, 0), legSwing);
            rigState.legR?.rotation =
                rigState.baseLegRRot *
                Quaternion.axisAngle(Vector3(1, 0, 0), -legSwing);
            rigState.upper?.rotation =
                rigState.baseUpperRot *
                Quaternion.axisAngle(Vector3(0, 1, 0), legSwing * 0.14) *
                Quaternion.axisAngle(Vector3(0, 0, 1), strideRoll * 0.55);
          } else {
            final idleSway = math.sin(_walkTime * 1.8 + agent.bobPhase) * 0.025;
            rigState.legL?.rotation = rigState.baseLegLRot;
            rigState.legR?.rotation = rigState.baseLegRRot;
            rigState.upper?.rotation =
                rigState.baseUpperRot *
                Quaternion.axisAngle(Vector3(0, 0, 1), idleSway);
          }
        }
      }
    }
  }

  static const List<String> _heroStructureAssetPaths = <String>[
    'assets/models/tree_maple_hero.glb',
    'assets/models/tree_maple_gold.glb',
    'assets/models/tree_pine_bonsai.glb',
    'assets/models/tree_willow_weeping.glb',
    'assets/models/tree_bamboo_clump.glb',
    'assets/models/machiya_hero.glb',
    'assets/models/machiya_hero_v1.glb',
    'assets/models/machiya_hero_v2.glb',
    'assets/models/machiya_hero_v3.glb',
    'assets/models/kura_warehouse_hero.glb',
    'assets/models/kura_warehouse_hero_v1.glb',
    'assets/models/teahouse_hero.glb',
    'assets/models/teahouse_hero_v1.glb',
    'assets/models/teahouse_hero_v2.glb',
    'assets/models/minka_hero_v0.glb',
    'assets/models/minka_hero_v1.glb',
    'assets/models/yatai_stall_v0.glb',
    'assets/models/yatai_stall_v1.glb',
    'assets/models/yatai_stall_v2.glb',
    'assets/models/yatai_stall_v3.glb',
    'assets/models/rock_cliff_a.glb',
    'assets/models/rock_cliff_b.glb',
  ];

  static String? _heroStructureAssetFor(PlacedStructure structure) {
    final hash = structure.id.value.hashCode.abs();
    return switch (structure.kind) {
      StructureKind.mapleCluster =>
        ((structure.variant + hash) & 1) == 0
            ? 'assets/models/tree_maple_hero.glb'
            : 'assets/models/tree_maple_gold.glb',
      StructureKind.pineTree => 'assets/models/tree_pine_bonsai.glb',
      StructureKind.weepingWillow => 'assets/models/tree_willow_weeping.glb',
      StructureKind.bambooGrove => 'assets/models/tree_bamboo_clump.glb',
      StructureKind.machiya => switch ((structure.variant + hash) & 3) {
        0 => 'assets/models/machiya_hero.glb',
        1 => 'assets/models/machiya_hero_v1.glb',
        2 => 'assets/models/machiya_hero_v2.glb',
        _ => 'assets/models/machiya_hero_v3.glb',
      },
      StructureKind.kura =>
        ((structure.variant + hash) & 1) == 0
            ? 'assets/models/kura_warehouse_hero.glb'
            : 'assets/models/kura_warehouse_hero_v1.glb',
      StructureKind.chaya => switch ((structure.variant + hash) % 3) {
        0 => 'assets/models/teahouse_hero.glb',
        1 => 'assets/models/teahouse_hero_v1.glb',
        _ => 'assets/models/teahouse_hero_v2.glb',
      },
      StructureKind.minka =>
        ((structure.variant + hash) & 1) == 0
            ? 'assets/models/minka_hero_v0.glb'
            : 'assets/models/minka_hero_v1.glb',
      StructureKind.marketStall => switch ((structure.variant + hash) & 3) {
        0 => 'assets/models/yatai_stall_v0.glb',
        1 => 'assets/models/yatai_stall_v1.glb',
        2 => 'assets/models/yatai_stall_v2.glb',
        _ => 'assets/models/yatai_stall_v3.glb',
      },
      StructureKind.rockOutcrop =>
        ((structure.variant + hash) & 1) == 0
            ? 'assets/models/rock_cliff_a.glb'
            : 'assets/models/rock_cliff_b.glb',
      _ => null,
    };
  }

  static void _overrideSubtreeMaterial(
    Node root,
    Material material, {
    bool skipPineNodes = false,
  }) {
    if (skipPineNodes && root.name.contains('IslandPine')) {
      return;
    }
    final mesh = root.mesh;
    if (mesh != null) {
      for (final prim in mesh.primitives) {
        prim.material = material;
      }
    }
    for (final child in root.children) {
      _overrideSubtreeMaterial(child, material, skipPineNodes: skipPineNodes);
    }
  }

  /// Registers mutable GLTF emissive materials (paper shoji panels vs glowing
  /// paper lanterns) so dusk frames do not blast full midnight HDR emission.
  void _collectEmissiveMaterials(Node root, {String hintName = ''}) {
    final mesh = root.mesh;
    final combinedHint = '${hintName}_${root.name}'.toLowerCase();
    if (mesh != null) {
      for (final prim in mesh.primitives) {
        final mat = prim.material;
        if (mat is PhysicallyBasedMaterial &&
            mat.emissiveFactor.length2 > 1e-4 &&
            mat.emissiveStrength > 0 &&
            _seenEmissives.add(mat)) {
          final isLantern =
              combinedHint.contains('lantern') ||
              combinedHint.contains('chochin') ||
              combinedHint.contains('beacon') ||
              combinedHint.contains('fire') ||
              combinedHint.contains('hearth') ||
              combinedHint.contains('andon') ||
              combinedHint.contains('interior_props_glow') ||
              (mat.emissiveFactor.x > 0.70 && mat.emissiveFactor.y < 0.48) ||
              mat.emissiveStrength >= 2.2;
          if (isLantern) {
            _cachedLanternEmissives.add(mat);
          } else {
            _cachedShojiEmissives.add(mat);
          }
          _lastSyncedEmissiveNightFactor = double.nan;
        }
      }
    }
    for (final child in root.children) {
      _collectEmissiveMaterials(child, hintName: combinedHint);
    }
  }

  /// Scales cached GLTF shoji window and lantern emissives with [rig].
  void syncEmissives(TimeOfDayRig rig) {
    _lastEmissiveRig = rig;
    if ((_lastSyncedEmissiveNightFactor - rig.nightFactor).abs() < 1e-4 &&
        _seenEmissives.isNotEmpty) {
      return;
    }
    _lastSyncedEmissiveNightFactor = rig.nightFactor;
    final shojiStrength = 0.36 + 1.88 * rig.nightFactor;
    final lanternStrength = 1.15 + 2.35 * rig.nightFactor;
    for (final mat in _cachedShojiEmissives) {
      mat.emissiveStrength = shojiStrength;
    }
    for (final mat in _cachedLanternEmissives) {
      mat.emissiveStrength = lanternStrength;
    }
  }

  static void _setSubtreeShadowCasting(Node root, ShadowCastingMode mode) {
    root.shadowCastingMode = mode;
    for (final child in root.children) {
      _setSubtreeShadowCasting(child, mode);
    }
  }

  static Node? _findNamedNode(Node root, String name) {
    if (root.name == name) {
      return root;
    }
    for (final child in root.children) {
      final found = _findNamedNode(child, name);
      if (found != null) {
        return found;
      }
    }
    return null;
  }

  static Node? _wrapChildWithPivot(Node root, String childName, double pivotY) {
    final target = _findNamedNode(root, childName);
    final parent = target?.parent;
    if (target == null || parent == null) {
      return null;
    }
    final origPos = target.position;
    final pivot = Node(name: '${childName}_wind_pivot')
      ..position = Vector3(origPos.x, origPos.y + pivotY, origPos.z);
    parent.remove(target);
    target.position = Vector3(0, -pivotY, 0);
    pivot.add(target);
    parent.add(pivot);
    return pivot;
  }

  void _attachPropWithMotion({
    required Node propNode,
    required String assetPath,
    required double x,
    required double y,
    required double z,
    required double yaw,
    required double phaseSeed,
  }) {
    final isVessel =
        assetPath == 'assets/models/ship_sengokubune.glb' ||
        assetPath == 'assets/models/boat_wasen.glb';
    if (isVessel) {
      markSubtreeShadowStatic(propNode, shadowStatic: false);
      _vesselRigs.add(
        _HarborVesselRig(
          node: propNode,
          baseX: x,
          baseY: y,
          baseZ: z,
          baseYaw: yaw,
          isLargeShip: assetPath == 'assets/models/ship_sengokubune.glb',
        ),
      );
      return;
    }

    markSubtreeShadowStatic(propNode);
    if (assetPath == 'assets/models/tree_shrub_cluster.glb') {
      final canopyPivot = _wrapChildWithPivot(propNode, 'shrub_canopy', 0.15);
      if (canopyPivot != null) {
        markSubtreeShadowStatic(canopyPivot, shadowStatic: false);
        const windDirX = 0.7808688;
        const windDirZ = 0.6246950;
        final cosY = math.cos(yaw);
        final sinY = math.sin(yaw);
        _propTreeRigs.add(
          _TreeWindRig(
            primaryPivot: canopyPivot,
            worldX: x,
            worldZ: z,
            localWindX: cosY * windDirX - sinY * windDirZ,
            localWindZ: sinY * windDirX + cosY * windDirZ,
            primaryAmp: 0.024,
            phaseSeed: phaseSeed,
            scalePivot: canopyPivot,
          ),
        );
      }
    }
  }

  Node _buildStructureOrHeroNode(PlacedStructure structure) {
    final assetPath = _heroStructureAssetFor(structure);
    final proto = assetPath == null
        ? null
        : _heroStructurePrototypes[assetPath];
    if (proto != null) {
      if (structure.kind.isBotanicalTree) {
        final hash = structure.id.value.hashCode.abs();
        final isBamboo = structure.kind == StructureKind.bambooGrove;
        final uniformScale = isBamboo
            ? 0.90 + (hash % 29) * 0.01
            : 0.78 + (hash % 59) * 0.01;
        final heightScale = isBamboo
            ? uniformScale
            : uniformScale * (0.94 + ((hash >> 4) % 13) * 0.01);
        final yaw = structure.yawRadians + ((hash % 628) * 0.01);
        final wrapper = Node(name: 'hero_tree_${structure.id.value}')
          ..position = structure.position.toVector3()
          ..rotation = Quaternion.axisAngle(Vector3(0, 1, 0), yaw)
          ..scale = Vector3(uniformScale, heightScale, uniformScale)
          ..add(proto.clone());

        const windDirX = 0.7808688;
        const windDirZ = 0.6246950;
        final cosY = math.cos(yaw);
        final sinY = math.sin(yaw);
        final localWindX = cosY * windDirX - sinY * windDirZ;
        final localWindZ = sinY * windDirX + cosY * windDirZ;
        final phaseSeed = (hash % 1000) * 0.006283185;

        if (isBamboo) {
          markSubtreeShadowStatic(wrapper, shadowStatic: false);
          final canopyPivot = _wrapChildWithPivot(
            wrapper,
            'bamboo_canopy',
            4.60,
          );
          if (canopyPivot != null) {
            markSubtreeShadowStatic(canopyPivot, shadowStatic: false);
          }
          _structureTreeRigs[structure.id] = _TreeWindRig(
            primaryPivot: wrapper,
            secondaryPivot: canopyPivot,
            secondaryAmp: canopyPivot == null ? 0 : 0.022,
            scalePivot: canopyPivot,
            worldX: structure.position.x,
            worldZ: structure.position.z,
            localWindX: localWindX,
            localWindZ: localWindZ,
            primaryAmp: 0.018,
            phaseSeed: phaseSeed,
          );
          return wrapper;
        }

        markSubtreeShadowStatic(wrapper);
        final canopySpec = switch (structure.kind) {
          StructureKind.mapleCluster => ('maple_canopy', 2.60, 0.024),
          StructureKind.pineTree => ('pine_canopy', 2.35, 0.015),
          StructureKind.weepingWillow => ('willow_canopy', 3.55, 0.036),
          _ => null,
        };
        if (canopySpec != null) {
          final (canopyName, pivotY, amp) = canopySpec;
          final canopyPivot = _wrapChildWithPivot(wrapper, canopyName, pivotY);
          if (canopyPivot != null) {
            markSubtreeShadowStatic(canopyPivot, shadowStatic: false);
            _structureTreeRigs[structure.id] = _TreeWindRig(
              primaryPivot: canopyPivot,
              scalePivot: canopyPivot,
              worldX: structure.position.x,
              worldZ: structure.position.z,
              localWindX: localWindX,
              localWindZ: localWindZ,
              primaryAmp: amp,
              phaseSeed: phaseSeed,
            );
          }
        }
        return wrapper;
      }
      if (structure.kind == StructureKind.rockOutcrop) {
        final hash = structure.id.value.hashCode.abs();
        final uniformScale = 0.92 + (hash % 24) * 0.01;
        final wrapper = Node(name: 'hero_rock_${structure.id.value}')
          ..position = structure.position.toVector3()
          ..rotation = Quaternion.axisAngle(
            Vector3(0, 1, 0),
            structure.yawRadians,
          )
          ..scale = Vector3(uniformScale, uniformScale, uniformScale)
          ..add(proto.clone());
        return markSubtreeShadowStatic(wrapper);
      }
      final wrapper = Node(name: 'hero_structure_${structure.id.value}')
        ..position = structure.position.toVector3()
        ..rotation = Quaternion.axisAngle(
          Vector3(0, 1, 0),
          structure.yawRadians,
        )
        ..scale = Vector3(1, 1, 1)
        ..add(proto.clone());
      _collectEmissiveMaterials(wrapper, hintName: structure.id.value);
      syncEmissives(_lastEmissiveRig);
      markSubtreeShadowStatic(wrapper);
      final peekRig = _collectPeekRig(wrapper);
      if (peekRig.isPeekable) {
        for (final roof in peekRig.roofNodes) {
          markSubtreeShadowStatic(roof, shadowStatic: false);
        }
        for (final interior in peekRig.interiorNodes) {
          markSubtreeShadowStatic(interior, shadowStatic: false);
        }
        _buildingPeekRigs[structure.id] = peekRig;
        _applyPeekStateToRig(peekRig, isStructurePeeked(structure.id));
      }
      return wrapper;
    }
    return markSubtreeShadowStatic(
      _kitBuilder.buildStructureNode(structure, _resolveMaterial),
    );
  }

  Future<Node?> _tryLoadHeroScene(String assetPath) async {
    try {
      final loaded = await loadScene(assetPath);
      if (_scene == null || _worldRoot == null) {
        unawaited(releaseScene(assetPath).then((_) {}, onError: (_) {}));
        return null;
      }
      _loadedScenePaths.add(assetPath);
      return loaded;
    } on Object catch (_) {
      return null;
    }
  }

  Future<Node?> _loadCachedGlbPrototype(String assetPath) async {
    final cached = _heroStructurePrototypes[assetPath];
    if (cached != null) {
      return cached;
    }
    final loaded = await _tryLoadHeroScene(assetPath);
    if (loaded != null) {
      _heroStructurePrototypes[assetPath] = loaded;
    }
    return loaded;
  }

  Future<bool> _preloadGlbPrototypes(
    Iterable<String> assetPaths, {
    required int capturedEpoch,
    required ShowcaseRealm capturedRealm,
    required Scene? capturedScene,
    int batchSize = kIsWeb ? 12 : 6,
  }) async {
    final pending = <String>[];
    final seen = <String>{};
    for (final path in assetPaths) {
      if (seen.add(path) && !_heroStructurePrototypes.containsKey(path)) {
        pending.add(path);
      }
    }
    for (var i = 0; i < pending.length; i += batchSize) {
      final end = math.min(i + batchSize, pending.length);
      final batch = pending.sublist(i, end);
      await Future.wait([
        for (final path in batch) _loadCachedGlbPrototype(path),
      ]);
      if (_isStaleAttach(capturedEpoch, capturedRealm, capturedScene)) {
        return false;
      }
    }
    return true;
  }

  Future<void> _attachHeroGlbModels() async {
    if (_scene == null || _worldRoot == null) {
      return;
    }
    final capturedEpoch = _attachEpoch;
    final capturedRealm = _realm;
    final capturedScene = _scene;

    if (_realm == ShowcaseRealm.tsuma) {
      final tsumaPlacements = TsumaTerrain.buildBareLandNaturalPlacements(
        sampleGroundHeight,
      );
      final tsumaCustomModels = TsumaCityPlan.buildCustomModelPlacements(
        sampleGroundHeight,
      );
      final assetsToPreload = <String>[
        'assets/models/sky_cloud_dome.glb',
        TsumaCityPlan.heroCharacterAssetPath,
        for (final item in tsumaPlacements) item.assetPath,
        for (final item in tsumaCustomModels)
          if (!(kShukubaAmaterasuSplat &&
              item.name == 'tsuma_amaterasu_a16_sun_rotunda'))
            item.assetPath,
      ];
      final keepLoading = await _preloadGlbPrototypes(
        assetsToPreload,
        capturedEpoch: capturedEpoch,
        capturedRealm: capturedRealm,
        capturedScene: capturedScene,
      );
      if (!keepLoading) {
        return;
      }

      final skyCloudProto = await _loadCachedGlbPrototype(
        'assets/models/sky_cloud_dome.glb',
      );
      if (_isStaleAttach(capturedEpoch, capturedRealm, capturedScene)) {
        return;
      }
      if (skyCloudProto != null) {
        final skyCloudDome = skyCloudProto.clone()
          ..scale = Vector3.all(5.6 * TsumaTerrain.worldScale);
        _overrideSubtreeMaterial(
          skyCloudDome,
          _resolveMaterial(ShukubaSurfaceRole.paintedClouds),
        );
        _setSubtreeShadowCasting(skyCloudDome, ShadowCastingMode.off);
        if (_skyCloudDomeNode != null) {
          _worldRoot!.remove(_skyCloudDomeNode!);
        }
        _skyCloudDomeNode = skyCloudDome;
        _worldRoot!.add(skyCloudDome);
      }

      _horizonRidgesNode.visible = false;
      _bridgeNode.visible = false;
      _heroPropsNode.removeAll();
      _propTreeRigs.clear();
      _vesselRigs.clear();

      final heroProto = await _loadCachedGlbPrototype(
        TsumaCityPlan.heroCharacterAssetPath,
      );
      if (_isStaleAttach(capturedEpoch, capturedRealm, capturedScene)) {
        return;
      }
      if (heroProto != null) {
        for (var i = 0; i < TsumaCityPlan.heroCharacterSpotsUV.length; i++) {
          final spot = TsumaCityPlan.heroCharacterSpotsUV[i];
          final hx = TsumaTerrain.mapUToX(spot.$1);
          final hz = TsumaTerrain.mapVToZ(spot.$2);
          final hy = TsumaAmaterasuLayout.sampleWalkableSurfaceY(
            hx,
            hz,
            sampleGroundHeight(hx, hz),
          );
          final heroNode = Node(name: 'tsuma_hero_akodo_masako_$i')
            ..position = Vector3(hx, hy, hz)
            ..rotation = Quaternion.axisAngle(Vector3(0, 1, 0), spot.$3)
            ..add(heroProto.clone());
          _heroPropsNode.add(heroNode);
        }
      }

      for (final model in tsumaCustomModels) {
        if (kShukubaAmaterasuSplat &&
            model.name == 'tsuma_amaterasu_a16_sun_rotunda') {
          final splats = await GaussianSplats.fromAsset(
            _kAmaterasuRotundaSplatAssetPath,
          );
          if (_isStaleAttach(capturedEpoch, capturedRealm, capturedScene)) {
            return;
          }
          final splatNode = Node(name: model.name)
            ..position = Vector3(model.x, model.y, model.z)
            ..rotation = Quaternion.axisAngle(Vector3(0, 1, 0), model.yaw)
            ..scale = Vector3.all(model.scaleX)
            ..addComponent(SplatComponent(splats));
          _heroPropsNode.add(splatNode);
          continue;
        }
        final proto = await _loadCachedGlbPrototype(model.assetPath);
        if (_isStaleAttach(capturedEpoch, capturedRealm, capturedScene)) {
          return;
        }
        if (proto == null) {
          continue;
        }
        final archNode = Node(name: model.name)
          ..position = Vector3(model.x, model.y, model.z)
          ..rotation = Quaternion.axisAngle(Vector3(0, 1, 0), model.yaw)
          ..scale = Vector3(model.scaleX, model.scaleY, model.scaleZ)
          ..add(proto.clone());
        final isBoat = model.assetPath.contains('_boat_');
        if (isBoat) {
          markSubtreeShadowStatic(archNode, shadowStatic: false);
          _vesselRigs.add(
            _HarborVesselRig(
              node: archNode,
              baseX: model.x,
              baseY: model.y,
              baseZ: model.z,
              baseYaw: model.yaw,
              isLargeShip:
                  model.assetPath.contains('covered_barge') ||
                  model.assetPath.contains('estuary_sail'),
            ),
          );
        } else {
          markSubtreeShadowStatic(archNode);
          final peekRig = _collectPeekRig(archNode);
          if (peekRig.isPeekable) {
            for (final roof in peekRig.roofNodes) {
              markSubtreeShadowStatic(roof, shadowStatic: false);
            }
            for (final interior in peekRig.interiorNodes) {
              markSubtreeShadowStatic(interior, shadowStatic: false);
            }
            _tsumaPeekRigs.add(peekRig);
            _applyPeekStateToRig(peekRig, _peekAllHouses);
          }
        }
        if (model.name == 'tsuma_amaterasu_a16_sun_rotunda') {
          final glassRing = _findNamedNode(archNode, 'a16_window_glass_ring');
          if (glassRing != null) {
            _setSubtreeShadowCasting(glassRing, ShadowCastingMode.off);
            final glassMesh = glassRing.mesh;
            if (glassMesh != null) {
              for (final prim in glassMesh.primitives) {
                prim.material.depthLayer = -1;
              }
            }
          }
        }
        _heroPropsNode.add(archNode);
      }

      final wallsNode = await buildMiteredWallsNode(
        runs: TsumaCityPlan.buildCompoundWallRunSpecs(),
        sampleGroundY: sampleGroundHeight,
      );
      if (_isStaleAttach(capturedEpoch, capturedRealm, capturedScene)) {
        return;
      }
      _heroPropsNode.add(wallsNode);

      for (final item in tsumaPlacements) {
        final proto = await _loadCachedGlbPrototype(item.assetPath);
        if (_isStaleAttach(capturedEpoch, capturedRealm, capturedScene)) {
          return;
        }
        if (proto == null) {
          continue;
        }
        final propNode = Node(name: item.name)
          ..position = Vector3(item.x, item.y, item.z)
          ..rotation = Quaternion.axisAngle(Vector3(0, 1, 0), item.yaw)
          ..scale = Vector3.all(item.scale)
          ..add(proto.clone());

        final isTree =
            item.assetPath.contains('pine') ||
            item.assetPath.contains('blossom') ||
            item.assetPath.contains('willow');
        if (isTree) {
          markSubtreeShadowStatic(propNode);
          const windDirX = 0.7808688;
          const windDirZ = 0.6246950;
          final cosY = math.cos(item.yaw);
          final sinY = math.sin(item.yaw);
          _propTreeRigs.add(
            _TreeWindRig(
              primaryPivot: propNode,
              worldX: item.x,
              worldZ: item.z,
              localWindX: cosY * windDirX - sinY * windDirZ,
              localWindZ: sinY * windDirX + cosY * windDirZ,
              primaryAmp: item.assetPath.contains('willow') ? 0.018 : 0.011,
              phaseSeed: (item.name.hashCode.abs() % 1000) * 0.006283185,
            ),
          );
        } else {
          markSubtreeShadowStatic(propNode);
        }
        _heroPropsNode.add(propNode);
      }
      return;
    }

    final vistaAsset = _realm == ShowcaseRealm.minatoJo
        ? 'assets/models/minato_coastal_islands.glb'
        : 'assets/models/vista_mountains.glb';
    final minatoPlacements = _realm == ShowcaseRealm.minatoJo
        ? buildMinatoCastleAndHarborPlacements(sampleGroundHeight)
        : null;
    final heroPlacements = _realm == ShowcaseRealm.minatoJo
        ? null
        : buildShukubaHeroPropPlacements(sampleGroundHeight);
    final activeStructureAssets = kIsWeb
        ? <String>{
            for (final structure in _graph.structures.values)
              ?_heroStructureAssetFor(structure),
          }.toList(growable: false)
        : _heroStructureAssetPaths;
    final hasToriiGate = _graph.structures.values.any(
      (s) => s.kind == StructureKind.toriiGate,
    );
    final assetsToPreload = <String>[
      vistaAsset,
      'assets/models/sky_cloud_dome.glb',
      ...activeStructureAssets,
      ..._heroAgentAssetPaths,
      if (_realm == ShowcaseRealm.shukubaValley && !_heroBridgeAttached)
        'assets/models/edo_arched_bridge.glb',
      if (!kIsWeb || hasToriiGate) 'assets/models/edo_torii_gate.glb',
      if (minatoPlacements != null)
        for (final item in minatoPlacements) item.assetPath,
      if (heroPlacements != null)
        for (final item in heroPlacements) item.assetPath,
    ];
    final keepLoading = await _preloadGlbPrototypes(
      assetsToPreload,
      capturedEpoch: capturedEpoch,
      capturedRealm: capturedRealm,
      capturedScene: capturedScene,
    );
    if (!keepLoading) {
      return;
    }

    final vistaProto = await _loadCachedGlbPrototype(vistaAsset);
    if (_isStaleAttach(capturedEpoch, capturedRealm, capturedScene)) {
      return;
    }
    if (vistaProto != null) {
      final vistaMountains = vistaProto.clone();
      _overrideSubtreeMaterial(
        vistaMountains,
        _resolveMaterial(ShukubaSurfaceRole.mountainVista),
        skipPineNodes: true,
      );
      _setSubtreeShadowCasting(vistaMountains, ShadowCastingMode.off);
      _horizonRidgesNode.visible = false;
      if (_vistaMountainsNode != null) {
        _worldRoot!.remove(_vistaMountainsNode!);
      }
      _vistaMountainsNode = vistaMountains;
      _worldRoot!.add(vistaMountains);
    }

    final skyCloudProto = await _loadCachedGlbPrototype(
      'assets/models/sky_cloud_dome.glb',
    );
    if (_isStaleAttach(capturedEpoch, capturedRealm, capturedScene)) {
      return;
    }
    if (skyCloudProto != null) {
      final skyCloudDome = skyCloudProto.clone();
      _overrideSubtreeMaterial(
        skyCloudDome,
        _resolveMaterial(ShukubaSurfaceRole.paintedClouds),
      );
      _setSubtreeShadowCasting(skyCloudDome, ShadowCastingMode.off);
      if (_skyCloudDomeNode != null) {
        _worldRoot!.remove(_skyCloudDomeNode!);
      }
      _skyCloudDomeNode = skyCloudDome;
      _worldRoot!.add(skyCloudDome);
    }

    for (final structureAsset in activeStructureAssets) {
      await _loadCachedGlbPrototype(structureAsset);
      if (_isStaleAttach(capturedEpoch, capturedRealm, capturedScene)) {
        return;
      }
    }

    for (final agentAsset in _heroAgentAssetPaths) {
      await _loadCachedGlbPrototype(agentAsset);
      if (_isStaleAttach(capturedEpoch, capturedRealm, capturedScene)) {
        return;
      }
    }
    if (_scene != null) {
      _rebuildAgentNodes();
    }

    if (_heroStructurePrototypes.isNotEmpty) {
      for (final structure in _graph.structures.values) {
        final assetPath = _heroStructureAssetFor(structure);
        if (assetPath == null ||
            !_heroStructurePrototypes.containsKey(assetPath) ||
            _scene == null) {
          continue;
        }
        final existing = _structureNodes[structure.id];
        _buildingPeekRigs.remove(structure.id);
        _structureTreeRigs.remove(structure.id);
        if (existing != null) {
          _structuresNode.remove(existing.node);
        }
        final heroNode = _buildStructureOrHeroNode(structure);
        _structureNodes[structure.id] = (data: structure, node: heroNode);
        _structuresNode.add(heroNode);
      }
    }

    if (_realm == ShowcaseRealm.shukubaValley && !_heroBridgeAttached) {
      final heroBridgeProto = await _loadCachedGlbPrototype(
        'assets/models/edo_arched_bridge.glb',
      );
      if (_isStaleAttach(capturedEpoch, capturedRealm, capturedScene)) {
        return;
      }
      if (heroBridgeProto != null) {
        _worldRoot!.remove(_bridgeNode);
        _bridgeNode = markSubtreeShadowStatic(heroBridgeProto.clone())
          ..visible = _realm == ShowcaseRealm.shukubaValley;
        _heroBridgeAttached = true;
        _worldRoot!.add(_bridgeNode);
      }
    } else {
      _bridgeNode.visible = _realm == ShowcaseRealm.shukubaValley;
    }

    final heroToriiProto = (!kIsWeb || hasToriiGate)
        ? await _loadCachedGlbPrototype('assets/models/edo_torii_gate.glb')
        : null;
    if (_isStaleAttach(capturedEpoch, capturedRealm, capturedScene)) {
      return;
    }
    if (heroToriiProto != null) {
      for (final structure in _graph.structures.values) {
        if (structure.kind != StructureKind.toriiGate) {
          continue;
        }
        final lanternBuilder = GeometryBuilder();
        final hookBuilder = GeometryBuilder();
        EdoKitBuilder.addLanternBody(
          lanternBuilder,
          hookBuilder,
          Vector3(-1.38, 3.38, 0),
          radius: 0.18,
          height: 0.42,
        );
        EdoKitBuilder.addLanternBody(
          lanternBuilder,
          hookBuilder,
          Vector3(1.38, 3.38, 0),
          radius: 0.18,
          height: 0.42,
        );
        final wrapper = Node(name: 'hero_torii_${structure.id.value}')
          ..position = structure.position.toVector3()
          ..rotation = Quaternion.axisAngle(
            Vector3(0, 1, 0),
            structure.yawRadians,
          )
          ..add(heroToriiProto.clone())
          ..add(
            Node(
              mesh: Mesh(
                lanternBuilder.build(),
                _resolveMaterial(ShukubaSurfaceRole.chochinLantern),
              ),
            ),
          )
          ..add(
            Node(
              mesh: Mesh(
                hookBuilder.build(),
                _resolveMaterial(ShukubaSurfaceRole.charredTimber),
              ),
            ),
          );
        final markedWrapper = markSubtreeShadowStatic(wrapper);
        final existing = _structureNodes[structure.id];
        if (existing != null) {
          _structuresNode.remove(existing.node);
        }
        _structureNodes[structure.id] = (data: structure, node: markedWrapper);
        _structuresNode.add(markedWrapper);
      }
    }

    if (_isStaleAttach(capturedEpoch, capturedRealm, capturedScene)) {
      return;
    }

    _heroPropsNode.removeAll();
    _propTreeRigs.clear();
    _vesselRigs.clear();
    if (minatoPlacements != null) {
      for (final item in minatoPlacements) {
        final proto = await _loadCachedGlbPrototype(item.assetPath);
        if (_isStaleAttach(capturedEpoch, capturedRealm, capturedScene)) {
          return;
        }
        if (proto == null) {
          continue;
        }
        final propNode = Node(name: item.name)
          ..position = Vector3(item.x, item.y, item.z)
          ..rotation = Quaternion.axisAngle(Vector3(0, 1, 0), item.yaw)
          ..add(proto.clone());
        _attachPropWithMotion(
          propNode: propNode,
          assetPath: item.assetPath,
          x: item.x,
          y: item.y,
          z: item.z,
          yaw: item.yaw,
          phaseSeed: (item.name.hashCode.abs() % 1000) * 0.006283185,
        );
        _heroPropsNode.add(propNode);
      }
    } else if (heroPlacements != null) {
      for (final item in heroPlacements) {
        final proto = await _loadCachedGlbPrototype(item.assetPath);
        if (_isStaleAttach(capturedEpoch, capturedRealm, capturedScene)) {
          return;
        }
        if (proto == null) {
          continue;
        }
        final y = sampleGroundHeight(item.x, item.z) + item.yOffset;
        final propNode = Node(name: item.name)
          ..position = Vector3(item.x, y, item.z)
          ..rotation = Quaternion.axisAngle(Vector3(0, 1, 0), item.yaw)
          ..scale = Vector3.all(item.scale)
          ..add(proto.clone());
        _attachPropWithMotion(
          propNode: propNode,
          assetPath: item.assetPath,
          x: item.x,
          y: y,
          z: item.z,
          yaw: item.yaw,
          phaseSeed: (item.name.hashCode.abs() % 1000) * 0.006283185,
        );
        _heroPropsNode.add(propNode);
      }
    }
    for (final proto in _heroStructurePrototypes.entries) {
      _collectEmissiveMaterials(proto.value, hintName: proto.key);
    }
    _collectEmissiveMaterials(_structuresNode, hintName: 'structures');
    _collectEmissiveMaterials(_heroPropsNode, hintName: 'hero_props');
    _collectEmissiveMaterials(_agentsNode, hintName: 'agents');
    syncEmissives(_lastEmissiveRig);
    if (kIsWeb &&
        !_isStaleAttach(capturedEpoch, capturedRealm, capturedScene)) {
      unawaited(
        _preloadGlbPrototypes(
          _heroStructureAssetPaths,
          capturedEpoch: capturedEpoch,
          capturedRealm: capturedRealm,
          capturedScene: capturedScene,
        ),
      );
    }
  }

  @override
  void dispose() {
    detach();
    _simAgents.clear();
    _heroStructurePrototypes.clear();
    for (final path in _loadedScenePaths) {
      unawaited(releaseScene(path).then((_) {}, onError: (_) {}));
    }
    _loadedScenePaths.clear();
  }
}
