import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ChangeNotifier, kIsWeb;
import 'package:flutter_scene/scene.dart' show Camera, RenderView, Scene;
import 'package:kage_no_machi/shukuba/look/edo_look_driver.dart'
    show EdoLookDriver;
import 'package:kage_no_machi/shukuba/model/shukuba_types.dart';
import 'package:kage_no_machi/shukuba/view/shukuba_boot_models.dart';
import 'package:kage_no_machi/shukuba/world/edo_world_driver.dart'
    show EdoWorldDriver;

class ShukubaController extends ChangeNotifier {
  new({
    required this.look,
    required this.world,
    required this.audio,
    TimeOfDayRig initialTimeOfDay = TimeOfDayRig.goldenDusk,
  }) : _timeOfDay = initialTimeOfDay;

  static const int _maxUndoEntries = 30;

  final ShukubaLookDriver look;
  final ShukubaWorldDriver world;
  final ShukubaAudioDriver audio;

  TimeOfDayRig _timeOfDay;
  PlacementTool _activeTool = const ExploreTool();
  MagistrateVisionState _explicitVision = MagistrateVisionState.hidden;
  final List<Vec3> _strokePoints = [];
  final List<ShukubaGraph> _undoStack = [];
  final Map<StructureKind, int> _nextVariantByKind = {};
  Vec3? _hoverPoint;
  BuildPreview _activePreview = const NoBuildPreview();
  bool _isReady = false;
  int _nextEntitySeq = 1;
  double _elapsedSeconds = 0;
  int _sceneEpoch = 0;
  bool _peekAllHouses = false;
  final Set<EntityId> _peekedStructureIds = {};

  bool get isReady => _isReady;

  bool get peekAllHouses => world is EdoWorldDriver
      ? (world as EdoWorldDriver).peekAllHouses
      : _peekAllHouses;

  Set<EntityId> get peekedStructureIds => world is EdoWorldDriver
      ? (world as EdoWorldDriver).peekedStructureIds
      : Set<EntityId>.unmodifiable(_peekedStructureIds);

  bool get hasOpenInterior => world is EdoWorldDriver
      ? (world as EdoWorldDriver).hasOpenInterior
      : (_peekAllHouses || _peekedStructureIds.isNotEmpty);

  ShowcaseRealm get activeRealm => world is EdoWorldDriver
      ? (world as EdoWorldDriver).realm
      : ShowcaseRealm.shukubaValley;

  TimeOfDayRig get timeOfDay => _timeOfDay;

  PlacementTool get activeTool => _activeTool;

  MagistrateVisionState get explicitVision => _explicitVision;

  MagistrateVisionState get effectiveVision =>
      _activeTool.resolveVision(_explicitVision);

  List<Vec3> get strokePoints => List<Vec3>.unmodifiable(_strokePoints);

  bool get canUndo => _undoStack.isNotEmpty;

  BuildPreview get activePreview => _activePreview;

  ShukubaGraph get graph => world.graph;

  BootReport? _bootReport;

  BootReport? get bootReport => _bootReport;

  Future<void> initialize([Scene? scene]) async {
    if (look case final EdoLookDriver edoLook) {
      edoLook.configureForRealm(activeRealm);
    }
    if (scene != null) {
      scene.camera ??= CameraPreset.duskOverview.toPerspectiveCamera();
      await look.attach(scene);
      await world.attach(scene, resolveMaterial: look.materialFor);
      await audio.attach(scene, loopAnchors: world.ambientLoopAnchors);
    }
    if (world case final EdoWorldDriver edoWorld) {
      edoWorld.syncEmissives(_timeOfDay);
    }
    look.syncFrame(
      rig: _timeOfDay,
      vision: effectiveVision,
      sightcones: world.activeSightcones,
      lanternOrigins: world.activeLanternOrigins,
      elapsedSeconds: 0,
    );
    audio.syncAtmosphere(
      rig: _timeOfDay,
      loopAnchors: world.ambientLoopAnchors,
    );
    _isReady = true;
    notifyListeners();
  }

  /// Detaches scene-bound world/look/audio state so a new [Scene] can be
  /// attached later without leaking or double-parenting nodes.
  void detachFromScene() {
    _sceneEpoch++;
    _isReady = false;
    _strokePoints.clear();
    _hoverPoint = null;
    _peekAllHouses = false;
    _peekedStructureIds.clear();
    _activePreview = const NoBuildPreview();
    audio.dispose();
    if (world case final EdoWorldDriver edoWorld) {
      edoWorld.detach();
    }
    if (look case final EdoLookDriver edoLook) {
      edoLook.detach();
    }
  }

  Future<BootReport> initializeStaged({
    required Scene scene,
    required Camera camera,
    void Function(BootStageId stage, double elapsedMs)? onStage,
  }) async {
    final epoch = ++_sceneEpoch;
    final timings = <BootStageTiming>[];
    final totalSw = Stopwatch()..start();
    final stageSw = Stopwatch()..start();

    BootReport abortedReport() => BootReport(
      stages: timings,
      totalMs: totalSw.elapsedMicroseconds / 1000.0,
    );

    await Scene.initializeStaticResources();
    if (epoch != _sceneEpoch) {
      return abortedReport();
    }
    scene.camera = camera;
    if (look case final EdoLookDriver edoLook) {
      edoLook.configureForRealm(activeRealm);
    }
    await look.attach(scene);
    if (epoch != _sceneEpoch) {
      return abortedReport();
    }
    var elapsed = stageSw.elapsedMicroseconds / 1000.0;
    timings.add(
      BootStageTiming(stage: BootStageId.lookAndShaders, durationMs: elapsed),
    );
    onStage?.call(BootStageId.lookAndShaders, elapsed);
    await Future<void>.delayed(Duration.zero);
    if (epoch != _sceneEpoch) {
      return abortedReport();
    }

    stageSw.reset();
    await audio.prewarm();
    if (epoch != _sceneEpoch) {
      return abortedReport();
    }
    elapsed = stageSw.elapsedMicroseconds / 1000.0;
    timings.add(
      BootStageTiming(stage: BootStageId.audioSynthesis, durationMs: elapsed),
    );
    onStage?.call(BootStageId.audioSynthesis, elapsed);
    await Future<void>.delayed(Duration.zero);
    if (epoch != _sceneEpoch) {
      return abortedReport();
    }

    if (world is EdoWorldDriver) {
      await (world as EdoWorldDriver).attachStaged(
        scene,
        resolveMaterial: look.materialFor,
        onStage: (stage, ms) async {
          if (epoch != _sceneEpoch) {
            return;
          }
          timings.add(BootStageTiming(stage: stage, durationMs: ms));
          onStage?.call(stage, ms);
        },
      );
    } else {
      await world.attach(scene, resolveMaterial: look.materialFor);
      for (final stage in [
        BootStageId.valleyTerrain,
        BootStageId.townArchitecture,
        BootStageId.floraAndAir,
      ]) {
        if (epoch != _sceneEpoch) {
          return abortedReport();
        }
        timings.add(BootStageTiming(stage: stage, durationMs: 1));
        onStage?.call(stage, 1);
        await Future<void>.delayed(Duration.zero);
      }
    }
    if (epoch != _sceneEpoch) {
      return abortedReport();
    }
    await audio.attach(scene, loopAnchors: world.ambientLoopAnchors);
    if (epoch != _sceneEpoch) {
      return abortedReport();
    }

    stageSw.reset();
    if (world case final EdoWorldDriver edoWorld) {
      edoWorld.syncEmissives(_timeOfDay);
    }
    look.syncFrame(
      rig: _timeOfDay,
      vision: effectiveVision,
      sightcones: world.activeSightcones,
      lanternOrigins: world.activeLanternOrigins,
      elapsedSeconds: 0,
    );
    audio.syncAtmosphere(
      rig: _timeOfDay,
      loopAnchors: world.ambientLoopAnchors,
    );
    await scene.warmUp(
      [RenderView(camera: camera)],
      includeOffscreen: !kIsWeb,
      sliceBudget: kIsWeb ? null : const Duration(milliseconds: 50),
    );
    if (epoch != _sceneEpoch) {
      return abortedReport();
    }
    elapsed = stageSw.elapsedMicroseconds / 1000.0;
    timings.add(
      BootStageTiming(stage: BootStageId.gpuWarmup, durationMs: elapsed),
    );
    onStage?.call(BootStageId.gpuWarmup, elapsed);

    final report = BootReport(
      stages: timings,
      totalMs: totalSw.elapsedMicroseconds / 1000.0,
    );
    _bootReport = report;
    _isReady = true;
    notifyListeners();
    return report;
  }

  Future<void> switchRealm(ShowcaseRealm nextRealm) async {
    if (world is! EdoWorldDriver) {
      return;
    }
    final edoWorld = world as EdoWorldDriver;
    if (edoWorld.realm == nextRealm) {
      return;
    }
    _undoStack.clear();
    _strokePoints.clear();
    _hoverPoint = null;
    _peekAllHouses = false;
    _peekedStructureIds.clear();
    if (look case final EdoLookDriver edoLook) {
      edoLook.configureForRealm(nextRealm);
    }
    await edoWorld.switchRealm(nextRealm);
    _timeOfDay = nextRealm.defaultPreset.timeOfDay;
    _refreshPreview();
    _syncLookImmediate();
    audio.syncAtmosphere(
      rig: _timeOfDay,
      loopAnchors: world.ambientLoopAnchors,
    );
    notifyListeners();
  }

  void setTimeOfDay(double rawValue) {
    final next = TimeOfDayRig(rawValue);
    if (next == _timeOfDay) {
      return;
    }
    _timeOfDay = next;
    audio.syncAtmosphere(
      rig: _timeOfDay,
      loopAnchors: world.ambientLoopAnchors,
    );
    if (_isReady) {
      if (world case final EdoWorldDriver edoWorld) {
        edoWorld.syncEmissives(_timeOfDay);
      }
      look.syncFrame(
        rig: _timeOfDay,
        vision: effectiveVision,
        sightcones: world.activeSightcones,
        lanternOrigins: world.activeLanternOrigins,
        elapsedSeconds: _elapsedSeconds,
      );
    }
    notifyListeners();
  }

  void selectTool(PlacementTool tool) {
    if (tool == _activeTool) {
      return;
    }
    _strokePoints.clear();
    _activeTool = tool;
    if (tool case StampStructureTool(:final kind)) {
      _nextVariantByKind[kind] = tool.resolvedVariant;
    }
    _refreshPreview();
    _syncLookImmediate();
    notifyListeners();
  }

  void toggleTool(PlacementTool tool) {
    final isSameKind = switch ((_activeTool, tool)) {
      (StampStructureTool(kind: final a), StampStructureTool(kind: final b)) =>
        a == b,
      (DrawLaneTool(style: final a), DrawLaneTool(style: final b)) => a == b,
      _ => _activeTool.runtimeType == tool.runtimeType,
    };
    if (isSameKind) {
      selectTool(const ExploreTool());
      return;
    }
    if (tool case StampStructureTool(:final kind, :final yawOffsetRadians)) {
      selectTool(
        StampStructureTool(
          kind: kind,
          yawOffsetRadians: yawOffsetRadians,
          variant: _nextVariantByKind[kind] ?? tool.resolvedVariant,
        ),
      );
      return;
    }
    selectTool(tool);
  }

  void rotateStampYaw([double deltaRadians = math.pi / 4]) {
    if (_activeTool case StampStructureTool(
      :final kind,
      :final yawOffsetRadians,
      :final variant,
    )) {
      _activeTool = StampStructureTool(
        kind: kind,
        yawOffsetRadians: yawOffsetRadians + deltaRadians,
        variant: variant,
      );
      _refreshPreview();
      notifyListeners();
    }
  }

  void cycleStampVariant([int delta = 1]) {
    if (_activeTool case StampStructureTool(
      :final kind,
      :final yawOffsetRadians,
    )) {
      final count = kind.spec.variantCount;
      if (count <= 1) {
        return;
      }
      final current = (_activeTool as StampStructureTool).resolvedVariant;
      final nextVariant = ((current + delta) % count + count) % count;
      _nextVariantByKind[kind] = nextVariant;
      _activeTool = StampStructureTool(
        kind: kind,
        yawOffsetRadians: yawOffsetRadians,
        variant: nextVariant,
      );
      _refreshPreview();
      notifyListeners();
    }
  }

  void toggleMagistrateEye() {
    _explicitVision = _explicitVision == MagistrateVisionState.fullOverlay
        ? MagistrateVisionState.hidden
        : MagistrateVisionState.fullOverlay;
    _syncLookImmediate();
    notifyListeners();
  }

  void togglePeekAllHouses() {
    setPeekAllHouses(!hasOpenInterior);
  }

  void setPeekAllHouses(bool enabled) {
    if (world case final EdoWorldDriver edoWorld) {
      edoWorld.setPeekAllHouses(enabled);
    }
    _peekAllHouses = enabled;
    if (!enabled) {
      _peekedStructureIds.clear();
    }
    _syncLookImmediate();
    notifyListeners();
  }

  void clearPeekedHouses() {
    if (!hasOpenInterior) {
      return;
    }
    if (world case final EdoWorldDriver edoWorld) {
      edoWorld.clearPeekedStructures();
    }
    _peekAllHouses = false;
    _peekedStructureIds.clear();
    _syncLookImmediate();
    notifyListeners();
  }

  bool togglePeekAt(Vec3 rawWorldPoint) {
    EntityId? hitId;
    if (world case final EdoWorldDriver edoWorld) {
      hitId = edoWorld.findPeekableStructureAt(rawWorldPoint);
      if (hitId == null) {
        return false;
      }
      edoWorld.togglePeekStructure(hitId);
      _peekAllHouses = edoWorld.peekAllHouses;
      _peekedStructureIds
        ..clear()
        ..addAll(edoWorld.peekedStructureIds);
    } else {
      for (final structure in world.graph.structures.values) {
        if (!EdoWorldDriver.isPeekableStructureKind(structure.kind)) {
          continue;
        }
        final dx = rawWorldPoint.x - structure.position.x;
        final dz = rawWorldPoint.z - structure.position.z;
        final cosY = math.cos(-structure.yawRadians);
        final sinY = math.sin(-structure.yawRadians);
        final lx = dx * cosY + dz * sinY;
        final lz = -dx * sinY + dz * cosY;
        if (lx.abs() <= structure.spec.footprintWidth * 0.5 + 0.45 &&
            lz.abs() <= structure.spec.footprintDepth * 0.5 + 0.45) {
          hitId = structure.id;
          break;
        }
      }
      if (hitId == null) {
        return false;
      }
      if (_peekAllHouses) {
        _peekAllHouses = false;
        _peekedStructureIds
          ..clear()
          ..addAll(
            world.graph.structures.values
                .where(
                  (s) =>
                      EdoWorldDriver.isPeekableStructureKind(s.kind) &&
                      s.id != hitId,
                )
                .map((s) => s.id),
          );
      } else if (!_peekedStructureIds.remove(hitId)) {
        _peekedStructureIds.add(hitId);
      }
    }
    final anchor = world.graph.structures[hitId]?.position ?? rawWorldPoint;
    audio.playPlacementNote(
      PlacementNoteEvent(
        instrument: EdoInstrument.hyoshigi,
        scale: _timeOfDay.scale,
        scaleDegree: 2,
        position: anchor,
        volume: 0.30,
      ),
    );
    _syncLookImmediate();
    notifyListeners();
    return true;
  }

  void applyCameraPresetState(CameraPreset preset) {
    _strokePoints.clear();
    _hoverPoint = null;
    _timeOfDay = preset.timeOfDay;
    _explicitVision = preset.visionState;
    _refreshPreview();
    _syncLookImmediate();
    audio.syncAtmosphere(
      rig: _timeOfDay,
      loopAnchors: world.ambientLoopAnchors,
    );
    notifyListeners();
  }

  void updateHoverPoint(Vec3? rawWorldPoint) {
    _hoverPoint = rawWorldPoint;
    final prev = _activePreview;
    _refreshPreview();
    if (_activePreview != prev) {
      notifyListeners();
    }
  }

  bool undo() {
    if (_undoStack.isEmpty) {
      return false;
    }
    _strokePoints.clear();
    final previous = _undoStack.removeLast();
    world.applyGraph(previous);
    audio.playPlacementNote(
      PlacementNoteEvent(
        instrument: EdoInstrument.hyoshigi,
        scale: _timeOfDay.scale,
        scaleDegree: 0,
        position: _hoverPoint ?? Vec3.zero,
        volume: 0.36,
      ),
    );
    _refreshPreview();
    _syncLookImmediate();
    notifyListeners();
    return true;
  }

  void beginStrokeAt(Vec3 rawWorldPoint) {
    if (!_activeTool.isStrokeTool) {
      return;
    }
    final snappedY = world.sampleGroundHeight(rawWorldPoint.x, rawWorldPoint.z);
    final point = rawWorldPoint.withY(snappedY);
    _hoverPoint = rawWorldPoint;
    _strokePoints
      ..clear()
      ..add(point);
    _playBrushTick(point, volume: 0.35);
    _refreshPreview();
    notifyListeners();
  }

  void extendStrokeTo(Vec3 rawWorldPoint) {
    _hoverPoint = rawWorldPoint;
    if (!_activeTool.isStrokeTool || _strokePoints.isEmpty) {
      _refreshPreview();
      return;
    }
    final snappedY = world.sampleGroundHeight(rawWorldPoint.x, rawWorldPoint.z);
    final point = rawWorldPoint.withY(snappedY);
    if (_strokePoints.last.horizontalDistanceTo(point) >= 1.25) {
      _strokePoints.add(point);
      if (_strokePoints.length.isOdd) {
        _playBrushTick(point, volume: 0.22);
      }
    }
    _refreshPreview();
    notifyListeners();
  }

  bool finishDragStroke() {
    if (_strokePoints.length >= 2) {
      return commitActiveStroke();
    }
    _refreshPreview();
    notifyListeners();
    return false;
  }

  void handlePrimaryPlotTap(Vec3 rawWorldPoint) {
    _hoverPoint = rawWorldPoint;
    switch (_activeTool) {
      case final StampStructureTool stampTool:
        _stampStructure(
          kind: stampTool.kind,
          rawWorldPoint: rawWorldPoint,
          yawOffsetRadians: stampTool.yawOffsetRadians,
          variant: stampTool.resolvedVariant,
        );
      case DrawLaneTool() || BuildTerraceTool() || BuildWallTool():
        final snappedY = world.sampleGroundHeight(
          rawWorldPoint.x,
          rawWorldPoint.z,
        );
        final point = rawWorldPoint.withY(snappedY);
        if (_strokePoints.isNotEmpty &&
            _strokePoints.last.horizontalDistanceTo(point) < 1.1) {
          commitActiveStroke();
          return;
        }
        _strokePoints.add(point);
        _playBrushTick(point, volume: 0.42);
        _refreshPreview();
        notifyListeners();
      case DemolishTool():
        _demolishAt(rawWorldPoint);
      case ExploreTool():
        togglePeekAt(rawWorldPoint);
      case InspectWatchTool():
        toggleMagistrateEye();
    }
  }

  bool commitActiveStroke() {
    if (_strokePoints.length < 2) {
      return false;
    }
    final points = List<Vec3>.unmodifiable(_strokePoints);
    _strokePoints.clear();

    switch (_activeTool) {
      case DrawLaneTool(:final widthMeters, :final style):
        _pushUndoSnapshot();
        final prefix = style == RoadStyle.gardenPath ? 'path' : 'road';
        final id = EntityId.validated('${prefix}_user_${_nextEntitySeq++}');
        final road = RoadSpline.validated(
          id: id,
          controlPoints: points,
          widthMeters: widthMeters,
          style: style,
        );
        world.applyGraph(world.graph.putRoad(road));
        _emitStrokeChord(EdoInstrument.hyoshigi, points.last);
      case BuildTerraceTool(:final riseMeters, :final depthMeters):
        _pushUndoSnapshot();
        final id = EntityId.validated('terrace_user_${_nextEntitySeq++}');
        final maxGround = points
            .map((p) => world.sampleGroundHeight(p.x, p.z))
            .reduce(math.max);
        final topY = maxGround + riseMeters;
        final crest = [for (final p in points) p.withY(topY)];
        final terrace = TerraceCourse.alignedToTerrain(
          id: id,
          crestPoints: crest,
          topElevation: topY,
          sampleGroundY: world.sampleGroundHeight,
          riseMeters: riseMeters,
          depthMeters: depthMeters,
        );
        world.applyGraph(world.graph.putTerrace(terrace));
        _emitStrokeChord(EdoInstrument.bonsho, crest.last);
      case BuildWallTool(:final heightMeters, :final thicknessMeters):
        _pushUndoSnapshot();
        final id = EntityId.validated('wall_user_${_nextEntitySeq++}');
        final wall = CourtyardWall.validated(
          id: id,
          controlPoints: points,
          heightMeters: heightMeters,
          thicknessMeters: thicknessMeters,
        );
        world.applyGraph(world.graph.putWall(wall));
        _emitStrokeChord(EdoInstrument.hyoshigi, points.last);
      case ExploreTool() ||
          StampStructureTool() ||
          DemolishTool() ||
          InspectWatchTool():
        return false;
    }

    _refreshPreview();
    _syncLookImmediate();
    notifyListeners();
    return true;
  }

  void cancelActiveStroke() {
    if (_strokePoints.isEmpty) {
      return;
    }
    _strokePoints.clear();
    _refreshPreview();
    notifyListeners();
  }

  void onFrameTick(Duration elapsed, double deltaSeconds) {
    if (!_isReady) {
      return;
    }
    final clampedDt = deltaSeconds <= 0
        ? 1 / 60
        : deltaSeconds > 0.1
        ? 0.1
        : deltaSeconds;
    _elapsedSeconds = elapsed.inMicroseconds / 1e6;
    world.step(clampedDt, rig: _timeOfDay);
    look.syncFrame(
      rig: _timeOfDay,
      vision: effectiveVision,
      sightcones: world.activeSightcones,
      lanternOrigins: world.activeLanternOrigins,
      elapsedSeconds: _elapsedSeconds,
    );
  }

  void _pushUndoSnapshot() {
    _undoStack.add(world.graph);
    if (_undoStack.length > _maxUndoEntries) {
      _undoStack.removeAt(0);
    }
  }

  void _stampStructure({
    required StructureKind kind,
    required Vec3 rawWorldPoint,
    required double yawOffsetRadians,
    required int variant,
  }) {
    final snapped = world.graph.snapStructure(
      kind: kind,
      rawPoint: rawWorldPoint,
      sampleGroundY: world.sampleGroundHeight,
    );
    _pushUndoSnapshot();
    final id = EntityId.validated('${kind.name}_user_${_nextEntitySeq++}');
    final placed = PlacedStructure(
      id: id,
      kind: kind,
      position: snapped.position,
      yawRadians: snapped.yawRadians + yawOffsetRadians,
      variant: variant,
    );
    world.applyGraph(world.graph.putStructure(placed));
    final count = kind.spec.variantCount;
    if (count > 1) {
      final nextVariant = (variant + 1) % count;
      _nextVariantByKind[kind] = nextVariant;
      if (_activeTool
          case StampStructureTool(
            kind: final activeKind,
            yawOffsetRadians: final activeYaw,
          )
          when activeKind == kind) {
        _activeTool = StampStructureTool(
          kind: activeKind,
          yawOffsetRadians: activeYaw,
          variant: nextVariant,
        );
      }
    }
    audio.playPlacementNote(
      PlacementNoteEvent.fromSnap(
        instrument: placed.spec.instrument,
        rig: _timeOfDay,
        snapped: snapped,
      ),
    );
    _refreshPreview();
    _syncLookImmediate();
    notifyListeners();
  }

  void _demolishAt(Vec3 rawWorldPoint) {
    final hit = world.graph.findDemolishCandidate(rawWorldPoint);
    if (hit == null) {
      return;
    }
    _pushUndoSnapshot();
    world.applyGraph(world.graph.removeEntity(hit.id));
    audio.playPlacementNote(
      PlacementNoteEvent(
        instrument: EdoInstrument.hyoshigi,
        scale: _timeOfDay.scale,
        scaleDegree: 1,
        position: hit.center,
        volume: 0.48,
      ),
    );
    _refreshPreview();
    _syncLookImmediate();
    notifyListeners();
  }

  void _refreshPreview() {
    final hover = _hoverPoint;
    BuildPreview next = const NoBuildPreview();

    switch (_activeTool) {
      case final StampStructureTool stampTool:
        if (hover != null) {
          final kind = stampTool.kind;
          final variant = stampTool.resolvedVariant;
          final snapped = world.graph.snapStructure(
            kind: kind,
            rawPoint: hover,
            sampleGroundY: world.sampleGroundHeight,
          );
          final finalYaw = snapped.yawRadians + stampTool.yawOffsetRadians;
          final candidate = PlacedStructure(
            id: const EntityId('__ghost_preview__'),
            kind: kind,
            position: snapped.position,
            yawRadians: finalYaw,
            variant: variant,
          );
          next = StampGhostPreview(
            kind: kind,
            position: snapped.position,
            yawRadians: finalYaw,
            variant: variant,
            lanternSpans: world.graph.previewLanternSpansFor(candidate),
          );
        }
      case DrawLaneTool(:final widthMeters, :final style):
        next = _buildStrokePreview(
          style: style == RoadStyle.gardenPath
              ? StrokePreviewStyle.gardenPath
              : StrokePreviewStyle.lane,
          widthMeters: widthMeters,
          hover: hover,
        );
      case BuildTerraceTool():
        next = _buildStrokePreview(
          style: StrokePreviewStyle.terrace,
          widthMeters: 1.4,
          hover: hover,
        );
      case BuildWallTool(:final thicknessMeters):
        next = _buildStrokePreview(
          style: StrokePreviewStyle.wall,
          widthMeters: thicknessMeters,
          hover: hover,
        );
      case DemolishTool():
        if (hover != null) {
          final hit = world.graph.findDemolishCandidate(hover);
          if (hit != null) {
            next = DemolishHoverPreview(candidate: hit);
          }
        }
      case ExploreTool() || InspectWatchTool():
        next = const NoBuildPreview();
    }

    _activePreview = next;
    world.syncPreview(next);
  }

  BuildPreview _buildStrokePreview({
    required StrokePreviewStyle style,
    required double widthMeters,
    required Vec3? hover,
  }) {
    final pts = <Vec3>[..._strokePoints];
    if (hover != null) {
      final gy = world.sampleGroundHeight(hover.x, hover.z);
      final hp = hover.withY(gy);
      if (pts.isEmpty || pts.last.horizontalDistanceTo(hp) > 0.30) {
        pts.add(hp);
      }
    }
    if (pts.isEmpty) {
      return const NoBuildPreview();
    }
    return StrokeRibbonPreview(
      style: style,
      points: List<Vec3>.unmodifiable(pts),
      widthMeters: widthMeters,
    );
  }

  void _playBrushTick(Vec3 point, {required double volume}) {
    final instrument = _activeTool.placementInstrument;
    if (instrument == null) {
      return;
    }
    final degree = ((point.x.abs() + point.z.abs()) / 3).floor();
    audio.playPlacementNote(
      PlacementNoteEvent(
        instrument: instrument,
        scale: _timeOfDay.scale,
        scaleDegree: degree,
        position: point,
        volume: volume,
      ),
    );
  }

  void _emitStrokeChord(EdoInstrument instrument, Vec3 anchor) {
    final baseDegree = ((anchor.x.abs() + anchor.z.abs()) / 2.6).floor();
    audio.playPlacementNote(
      PlacementNoteEvent(
        instrument: instrument,
        scale: _timeOfDay.scale,
        scaleDegree: baseDegree,
        position: anchor,
      ),
    );
  }

  void _syncLookImmediate() {
    if (!_isReady) {
      return;
    }
    if (world case final EdoWorldDriver edoWorld) {
      edoWorld.syncEmissives(_timeOfDay);
    }
    look.syncFrame(
      rig: _timeOfDay,
      vision: effectiveVision,
      sightcones: world.activeSightcones,
      lanternOrigins: world.activeLanternOrigins,
      elapsedSeconds: _elapsedSeconds,
    );
  }

  @override
  void dispose() {
    _sceneEpoch++;
    audio.dispose();
    world.dispose();
    look.dispose();
    super.dispose();
  }
}
