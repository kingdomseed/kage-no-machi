import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:kage_no_machi/shukuba/verify/capture_host.dart';
import 'package:kage_no_machi/shukuba/view/shukuba_page.dart';
import 'package:kage_no_machi/tsuma_2d/data/courts_of_stone_data.dart';
import 'package:kage_no_machi/tsuma_2d/data/tsuma_map_data.dart';
import 'package:kage_no_machi/tsuma_2d/render/cartographic_base_baker.dart';
import 'package:kage_no_machi/tsuma_2d/render/tsuma_2d_camera.dart';
import 'package:kage_no_machi/tsuma_2d/render/tsuma_2d_painter.dart';
import 'package:kage_no_machi/tsuma_2d/render/tsuma_landscape_renderer.dart';
import 'package:kage_no_machi/tsuma_2d/ships/boat_archetypes.dart';
import 'package:kage_no_machi/tsuma_2d/ships/boat_atlas_baker.dart';
import 'package:kage_no_machi/tsuma_2d/view/tsuma_2d_inspector.dart';
import 'package:material_ui/material_ui.dart';

const String kTsuma2dCaptureDir = String.fromEnvironment(
  'TSUMA_2D_CAPTURE_DIR',
);
const bool kTsuma2dAutoExit = bool.fromEnvironment('SHUKUBA_AUTO_EXIT');

class Tsuma2dPage extends StatefulWidget {
  const new({this.enableTicker = true, super.key});

  final bool enableTicker;

  @override
  State<Tsuma2dPage> createState() => _Tsuma2dPageState();
}

class _Tsuma2dPageState extends State<Tsuma2dPage>
    with SingleTickerProviderStateMixin {
  final GlobalKey _captureKey = GlobalKey();
  final FocusNode _focusNode = FocusNode();
  final Tsuma2dCamera _camera = Tsuma2dCamera();

  CartographicAssets? _cartographicAssets;
  BoatAtlasCollection? _boatAtlases;
  ui.FragmentProgram? _paperProgram;
  ui.FragmentProgram? _waterProgram;
  Ticker? _ticker;

  double _animTime = 0;
  String _activePresetId = Tsuma2dCamera.presets.first.id;
  bool _showDistrictLabels = true;
  bool _showHatchShadows = true;
  bool _showInteriors = false;
  final bool _useWindShader = true;

  bool _showInspector = false;
  BoatArchetype _inspectorArchetype = BoatArchetype.merchantTwinSail;
  InspectorTab _inspectorTab = InspectorTab.sliceStack;
  double _inspectorSpread = 2.8;
  double _inspectorHeadingDeg = 32;
  Color _inspectorTint = BoatArchetype.merchantTwinSail.defaultSailTint;

  String? _hoveredLabel;
  ({double x, double z})? _hoveredWorldPos;
  Offset? _pointerDownPos;
  String? _selectedTitle;
  String? _selectedMeta;
  ({double x, double z})? _selectedWorldPos;
  String? _selectedConceptAsset;
  int _activeButtons = 0;
  bool _captureStarted = false;

  @override
  void initState() {
    super.initState();
    _camera.applyPreset(Tsuma2dCamera.presets.first);
    if (widget.enableTicker) {
      _ticker = createTicker((elapsed) {
        if (!mounted) return;
        setState(() {
          _animTime = elapsed.inMicroseconds / 1000000.0;
        });
      })..start();
    }
    unawaited(_initAssets());
  }

  Future<void> _initAssets() async {
    final cartoFuture = CartographicBaseBaker.bakeAll();
    final boatsFuture = BoatAtlasBaker.bakeAll();
    ui.FragmentProgram? paper;
    try {
      paper = await ui.FragmentProgram.fromAsset(
        'shaders/cartographic_paper.frag',
      );
    } on Exception {
      paper = null;
    }
    ui.FragmentProgram? water;
    try {
      water = await ui.FragmentProgram.fromAsset('shaders/tsuma_water.frag');
    } on Exception {
      water = null;
    }

    final carto = await cartoFuture;
    final boats = await boatsFuture;
    if (!mounted) {
      carto.dispose();
      boats.dispose();
      return;
    }

    setState(() {
      _cartographicAssets = carto;
      _boatAtlases = boats;
      _paperProgram = paper;
      _waterProgram = water;
    });

    if (kTsuma2dCaptureDir.isNotEmpty && !_captureStarted) {
      _captureStarted = true;
      unawaited(_runCaptureSequence());
    }
  }

  @override
  void dispose() {
    _ticker?.dispose();
    _focusNode.dispose();
    _cartographicAssets?.dispose();
    _boatAtlases?.dispose();
    super.dispose();
  }

  Future<void> _waitFrames(int count) async {
    for (var i = 0; i < count; i++) {
      final completer = Completer<void>();
      WidgetsBinding.instance.addPostFrameCallback((_) => completer.complete());
      await completer.future;
    }
  }

  Future<Uint8List?> _grabPngBytes() async {
    final ctx = _captureKey.currentContext;
    if (ctx == null) return null;
    final boundary = ctx.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return null;
    final image = await boundary.toImage(pixelRatio: 2);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data?.buffer.asUint8List();
  }

  Future<void> _runCaptureSequence() async {
    await _waitFrames(4);
    final captured = <String>[];
    final shots =
        <
          ({
            String file,
            String presetId,
            bool labels,
            bool inspector,
            InspectorTab tab,
            double spread,
            double headingDeg,
          })
        >[
          (
            file: '01_overview.png',
            presetId: 'overview',
            labels: true,
            inspector: false,
            tab: InspectorTab.sliceStack,
            spread: 2.8,
            headingDeg: 32,
          ),
          (
            file: '02_harbor_boats.png',
            presetId: 'harbor_boats',
            labels: false,
            inspector: false,
            tab: InspectorTab.sliceStack,
            spread: 2.8,
            headingDeg: 32,
          ),
          (
            file: '03_central_sake_house.png',
            presetId: 'central_sake_house',
            labels: true,
            inspector: false,
            tab: InspectorTab.sliceStack,
            spread: 2.8,
            headingDeg: 32,
          ),
          (
            file: '04_amaterasu_shrine.png',
            presetId: 'amaterasu_shrine',
            labels: false,
            inspector: false,
            tab: InspectorTab.sliceStack,
            spread: 2.8,
            headingDeg: 32,
          ),
          (
            file: '05_west_gate_estates.png',
            presetId: 'west_gate_estates',
            labels: true,
            inspector: false,
            tab: InspectorTab.sliceStack,
            spread: 2.8,
            headingDeg: 32,
          ),
          (
            file: '06_academy_east.png',
            presetId: 'academy_east',
            labels: false,
            inspector: false,
            tab: InspectorTab.sliceStack,
            spread: 2.8,
            headingDeg: 32,
          ),
          (
            file: '07_tsuma_poster.png',
            presetId: 'rotated_harbor',
            labels: false,
            inspector: false,
            tab: InspectorTab.sliceStack,
            spread: 2.8,
            headingDeg: 32,
          ),
          (
            file: '08_slice_inspector_exploded.png',
            presetId: 'harbor_boats',
            labels: false,
            inspector: true,
            tab: InspectorTab.sliceStack,
            spread: 3.2,
            headingDeg: 28,
          ),
          (
            file: '09_slice_inspector_atlas.png',
            presetId: 'harbor_boats',
            labels: false,
            inspector: true,
            tab: InspectorTab.splitAtlas,
            spread: 3.2,
            headingDeg: 28,
          ),
          (
            file: '10_northern_crane.png',
            presetId: 'kakita_region',
            labels: true,
            inspector: false,
            tab: InspectorTab.sliceStack,
            spread: 2.8,
            headingDeg: 32,
          ),
          (
            file: '11_courts_of_stone_full.png',
            presetId: 'courts_of_stone',
            labels: true,
            inspector: false,
            tab: InspectorTab.sliceStack,
            spread: 2.8,
            headingDeg: 32,
          ),
        ];

    for (final s in shots) {
      if (!mounted) return;
      final preset = Tsuma2dCamera.presets.firstWhere(
        (p) => p.id == s.presetId,
      );
      setState(() {
        _camera.applyPreset(preset);
        _activePresetId = preset.id;
        _showDistrictLabels = s.labels;
        _showInspector = s.inspector;
        _inspectorTab = s.tab;
        _inspectorSpread = s.spread;
        _inspectorHeadingDeg = s.headingDeg;
        _inspectorArchetype = BoatArchetype.merchantTwinSail;
        _inspectorTint = BoatArchetype.merchantTwinSail.defaultSailTint;
      });
      await _waitFrames(3);
      final bytes = await _grabPngBytes();
      if (bytes != null) {
        final path = '$kTsuma2dCaptureDir/${s.file}';
        await captureWriteFileBytes(path, bytes);
        captured.add(s.file);
        captureWriteStdout('TSUMA_2D_SHOT ${s.file}');
        await captureFlushStdout();
      }
    }

    if (mounted) {
      setState(() {
        _camera
          ..targetX = CourtsOfStoneData.fxToWorldX(0.558)
          ..targetZ = CourtsOfStoneData.fyToWorldZ(0.188)
          ..zoom = 0.40
          ..yaw = 0.0;
        _activePresetId = 'kakita_region';
        _showDistrictLabels = true;
        _showInspector = false;
        _hoveredLabel = null;
        _hoveredWorldPos = null;
        _selectedTitle = null;
        _selectedMeta = null;
        _selectedWorldPos = null;
      });
      await _waitFrames(3);
      final dojiBytes = await _grabPngBytes();
      if (dojiBytes != null) {
        await captureWriteFileBytes(
          '$kTsuma2dCaptureDir/12_kyuden_doji_coast.png',
          dojiBytes,
        );
        captured.add('12_kyuden_doji_coast.png');
      }
    }

    final summary = <String, Object?>{
      'allPassed': captured.length == shots.length + 1,
      'capturedCount': captured.length,
      'capturedFiles': captured,
      'baseBakeMillis': _cartographicAssets?.bakeMillis,
      'boatAtlasBakeMillis': _boatAtlases?.bakeMillis,
      'totalBoatSprites': _boatAtlases?.totalSpriteCount,
      'buildingsCount': TsumaMapData.buildings.length,
      'spansCount': TsumaMapData.spans.length,
      'gatesCount': TsumaMapData.gates.length,
      'wallsCount': TsumaMapData.walls.length,
      'boatsCount': TsumaMapData.boats.length,
      'floraCount': TsumaLandscapeRenderer.flora.length,
    };
    final summaryBytes = Uint8List.fromList(
      utf8.encode(const JsonEncoder.withIndent('  ').convert(summary)),
    );
    await captureWriteFileBytes(
      '$kTsuma2dCaptureDir/summary.json',
      summaryBytes,
    );
    captureWriteStdout(
      'TSUMA_2D_CAPTURE_DONE ${captured.length}/${shots.length + 1}',
    );
    await captureFlushStdout();

    if (kTsuma2dAutoExit) {
      captureExit(0);
    }
  }

  void _selectPreset(Tsuma2dPreset preset) {
    setState(() {
      _camera.applyPreset(preset);
      _activePresetId = preset.id;
    });
  }

  String? _conceptAssetForId(String id, String district) {
    final lower = id.toLowerCase();
    final d = district.toLowerCase();
    if (lower.contains('sun_rotunda') || lower.contains('amaterasu')) {
      return 'assets/tsuma_2d/concept_art/a16_sun_rotunda.jpg';
    }
    if (lower.contains('poisoned_water') || lower.contains('sake')) {
      return 'assets/tsuma_2d/concept_art/poisoned_water_sake_house.jpg';
    }
    if (lower.contains('shrine_fortunes') ||
        lower.contains('fortune') ||
        lower.contains('sanctuary')) {
      return 'assets/tsuma_2d/concept_art/shrine_fortunes_sanctuary.jpg';
    }
    if (lower.contains('shrine_east') || lower.contains('priest')) {
      return 'assets/tsuma_2d/concept_art/shrine_east_priest_hall.jpg';
    }
    if (lower.contains('watchtower')) {
      return 'assets/tsuma_2d/concept_art/magistrate_watchtower.jpg';
    }
    if (lower.contains('magistrate')) {
      return 'assets/tsuma_2d/concept_art/magistrate_main_hall.jpg';
    }
    if (lower.contains('kakita')) {
      return 'assets/tsuma_2d/concept_art/kakita_main_hall.jpg';
    }
    if (lower.contains('laughing_carp') || lower.contains('carp')) {
      return 'assets/tsuma_2d/concept_art/laughing_carp_main_inn.jpg';
    }
    if (lower.contains('red_lotus') || lower.contains('lotus')) {
      return 'assets/tsuma_2d/concept_art/red_lotus_grand_hall.jpg';
    }
    if (lower.contains('waterwheel')) {
      return 'assets/tsuma_2d/concept_art/g02_waterwheel_bridge.jpg';
    }
    if (lower.contains('bridge')) {
      return 'assets/tsuma_2d/concept_art/g01_gate_of_tsuma_bridge.jpg';
    }
    if (lower.contains('gate')) {
      return 'assets/tsuma_2d/concept_art/g05_gate_of_tsuma.jpg';
    }
    if (lower.contains('warehouse') ||
        d.contains('dock') ||
        d.contains('harbor')) {
      return 'assets/tsuma_2d/concept_art/g10_se_docks_warehouse.jpg';
    }
    if (d.contains('amaterasu')) {
      return 'assets/tsuma_2d/concept_art/a16_sun_rotunda.jpg';
    }
    if (d.contains('academy')) {
      return 'assets/tsuma_2d/concept_art/kakita_main_hall.jpg';
    }
    if (d.contains('magistrate')) {
      return 'assets/tsuma_2d/concept_art/magistrate_main_hall.jpg';
    }
    if (d.contains('shrine')) {
      return 'assets/tsuma_2d/concept_art/shrine_fortunes_sanctuary.jpg';
    }
    if (d.contains('red lotus')) {
      return 'assets/tsuma_2d/concept_art/red_lotus_grand_hall.jpg';
    }
    if (d.contains('laughing carp')) {
      return 'assets/tsuma_2d/concept_art/laughing_carp_main_inn.jpg';
    }
    return 'assets/tsuma_2d/concept_art/g10_central_market_shop.jpg';
  }

  ({
    String label,
    String title,
    String meta,
    ({double x, double z}) pos,
    String? conceptAsset,
  })?
  _pickEntityAt(Offset localPos, Size viewport) {
    final w = _camera.screenToWorldXZ(localPos, viewport);
    final t = CourtsOfStoneData.worldToTsumaLocal(w.x, w.z);
    ({
      String label,
      String title,
      String meta,
      ({double x, double z}) pos,
      String? conceptAsset,
    })?
    best;
    var bestDist = (18.0 / math.max(0.25, _camera.zoom)).clamp(14.0, 90.0);

    for (final boat in TsumaMapData.boats) {
      final bx = TsumaMapData.mapUToX(boat.u);
      final bz = TsumaMapData.mapVToZ(boat.v);
      final d = math.sqrt((t.x - bx) * (t.x - bx) + (t.z - bz) * (t.z - bz));
      if (d < bestDist) {
        bestDist = d;
        final arch = BoatArchetype.forBoat(boat);
        best = (
          label: '${arch.displayName} (${boat.id})',
          title: arch.displayName,
          meta:
              'Harbor Vessel · ${boat.id} · '
              '(${boat.u.toStringAsFixed(2)}, ${boat.v.toStringAsFixed(2)})',
          pos: CourtsOfStoneData.tsumaLocalToWorld(bx, bz),
          conceptAsset: null,
        );
      }
    }

    if (best == null) {
      for (final b in TsumaMapData.buildings) {
        final bx = TsumaMapData.mapUToX(b.u);
        final bz = TsumaMapData.mapVToZ(b.v);
        final d = math.sqrt((t.x - bx) * (t.x - bx) + (t.z - bz) * (t.z - bz));
        if (d < bestDist) {
          bestDist = d;
          final deg = (b.yawRadians * 180 / math.pi).round();
          best = (
            label: '${b.district} · ${b.id}',
            title: b.id,
            meta:
                '${b.district} · ${b.kind.name} · '
                '${b.widthMeters.toStringAsFixed(1)}×'
                '${b.depthMeters.toStringAsFixed(1)}m · yaw $deg° · '
                'uv(${b.u.toStringAsFixed(3)}, ${b.v.toStringAsFixed(3)})',
            pos: CourtsOfStoneData.tsumaLocalToWorld(bx, bz),
            conceptAsset: _conceptAssetForId(b.id, b.district),
          );
        }
      }
    }

    if (best == null) {
      for (final g in TsumaMapData.gates) {
        final gx = TsumaMapData.mapUToX(g.u);
        final gz = TsumaMapData.mapVToZ(g.v);
        final d = math.sqrt((t.x - gx) * (t.x - gx) + (t.z - gz) * (t.z - gz));
        if (d < bestDist) {
          bestDist = d;
          final deg = (g.yawRadians * 180 / math.pi).round();
          best = (
            label: '${g.kind.name} · ${g.id}',
            title: g.id,
            meta:
                '${g.kind.name} · '
                '${g.widthMeters.toStringAsFixed(1)}×'
                '${g.depthMeters.toStringAsFixed(1)}m · yaw $deg° · '
                'uv(${g.u.toStringAsFixed(3)}, ${g.v.toStringAsFixed(3)})',
            pos: CourtsOfStoneData.tsumaLocalToWorld(gx, gz),
            conceptAsset: _conceptAssetForId(g.id, 'Gate'),
          );
        }
      }
    }

    if (best == null) {
      for (final sp in TsumaMapData.spans) {
        final sx = TsumaMapData.mapUToX((sp.u0 + sp.u1) * 0.5);
        final sz = TsumaMapData.mapVToZ((sp.v0 + sp.v1) * 0.5);
        final d = math.sqrt((t.x - sx) * (t.x - sx) + (t.z - sz) * (t.z - sz));
        if (d < bestDist) {
          bestDist = d;
          best = (
            label: '${sp.isBridge ? "Bridge" : "Pier"} · ${sp.id}',
            title: sp.id,
            meta:
                '${sp.isBridge ? "Bridge" : "Pier"}'
                '${sp.hasWaterwheel ? " + Waterwheel" : ""} · '
                'w ${sp.widthMeters.toStringAsFixed(1)}m · '
                'uv(${((sp.u0 + sp.u1) * 0.5).toStringAsFixed(3)}, '
                '${((sp.v0 + sp.v1) * 0.5).toStringAsFixed(3)})',
            pos: CourtsOfStoneData.tsumaLocalToWorld(sx, sz),
            conceptAsset: _conceptAssetForId(sp.id, 'Bridge'),
          );
        }
      }
    }

    if (best == null) {
      var cosBestDist = (35.0 / _camera.zoom).clamp(24.0, 950.0);
      for (final b in CourtsOfStoneData.placeholderBuildings) {
        final bx = CourtsOfStoneData.fxToWorldX(b.u);
        final bz = CourtsOfStoneData.fyToWorldZ(b.v);
        final d = math.sqrt((w.x - bx) * (w.x - bx) + (w.z - bz) * (w.z - bz));
        if (d < cosBestDist) {
          cosBestDist = d;
          best = (
            label: '${b.district} · ${b.id}',
            title: b.district,
            meta:
                'Courts of Stone · ${b.kind.name} · '
                'fx(${b.u.toStringAsFixed(3)}, ${b.v.toStringAsFixed(3)})',
            pos: (x: bx, z: bz),
            conceptAsset: null,
          );
        }
      }
      for (final s in CourtsOfStoneData.cosSettlements) {
        final sx = CourtsOfStoneData.fxToWorldX(s.fx);
        final sz = CourtsOfStoneData.fyToWorldZ(s.fy);
        final d = math.sqrt((w.x - sx) * (w.x - sx) + (w.z - sz) * (w.z - sz));
        if (d < cosBestDist) {
          cosBestDist = d;
          best = (
            label: '${s.name} · ${s.kind}',
            title: s.name,
            meta:
                'Courts of Stone · ${s.kind} · '
                'fx(${s.fx.toStringAsFixed(3)}, ${s.fy.toStringAsFixed(3)})',
            pos: (x: sx, z: sz),
            conceptAsset: null,
          );
        }
      }
    }

    return best;
  }

  void _updateHover(Offset localPos, Size viewport) {
    final hit = _pickEntityAt(localPos, viewport);
    if (hit?.label != _hoveredLabel) {
      setState(() {
        _hoveredLabel = hit?.label;
        _hoveredWorldPos = hit?.pos;
      });
    }
  }

  void _handleTapSelect(Offset localPos, Size viewport) {
    final hit = _pickEntityAt(localPos, viewport);
    setState(() {
      if (hit == null) {
        _selectedTitle = null;
        _selectedMeta = null;
        _selectedWorldPos = null;
        _selectedConceptAsset = null;
      } else {
        _selectedTitle = hit.title;
        _selectedMeta = hit.meta;
        _selectedWorldPos = hit.pos;
        _selectedConceptAsset = hit.conceptAsset;
      }
    });
  }

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    const panStep = 24.0;
    if (key == LogicalKeyboardKey.keyW || key == LogicalKeyboardKey.arrowUp) {
      setState(() => _camera.panByScreenDelta(const Offset(0, panStep)));
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyS || key == LogicalKeyboardKey.arrowDown) {
      setState(() => _camera.panByScreenDelta(const Offset(0, -panStep)));
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyA || key == LogicalKeyboardKey.arrowLeft) {
      setState(() => _camera.panByScreenDelta(const Offset(panStep, 0)));
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyD ||
        key == LogicalKeyboardKey.arrowRight) {
      setState(() => _camera.panByScreenDelta(const Offset(-panStep, 0)));
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyQ) {
      setState(() => _camera.yaw -= 0.14);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyE) {
      setState(() => _camera.yaw += 0.14);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyR) {
      _selectPreset(Tsuma2dCamera.presets.first);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyI) {
      setState(() => _showInspector = !_showInspector);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyL) {
      setState(() => _showDistrictLabels = !_showDistrictLabels);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyH) {
      setState(() => _showHatchShadows = !_showHatchShadows);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyX) {
      setState(() => _showInteriors = !_showInteriors);
      return KeyEventResult.handled;
    }
    final digitKeys = [
      LogicalKeyboardKey.digit1,
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.digit3,
      LogicalKeyboardKey.digit4,
      LogicalKeyboardKey.digit5,
      LogicalKeyboardKey.digit6,
      LogicalKeyboardKey.digit7,
    ];
    final idx = digitKeys.indexOf(key);
    if (idx >= 0 && idx < Tsuma2dCamera.presets.length) {
      _selectPreset(Tsuma2dCamera.presets[idx]);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final carto = _cartographicAssets;
    final boats = _boatAtlases;

    return Scaffold(
      backgroundColor: CartographicPalette.waterBase,
      body: Focus(
        focusNode: _focusNode,
        autofocus: true,
        onKeyEvent: _onKeyEvent,
        child: RepaintBoundary(
          key: _captureKey,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (carto != null && boats != null)
                LayoutBuilder(
                  builder: (context, constraints) {
                    final viewport = constraints.biggest;
                    return Listener(
                      onPointerDown: (e) {
                        _focusNode.requestFocus();
                        _activeButtons = e.buttons;
                        if ((e.buttons & kPrimaryMouseButton) != 0) {
                          _pointerDownPos = e.localPosition;
                        }
                      },
                      onPointerUp: (e) {
                        final down = _pointerDownPos;
                        final wasPrimary =
                            (_activeButtons & kPrimaryMouseButton) != 0;
                        _activeButtons = e.buttons;
                        _pointerDownPos = null;
                        if (wasPrimary &&
                            down != null &&
                            (e.localPosition - down).distance < 6) {
                          _handleTapSelect(e.localPosition, viewport);
                        }
                      },
                      onPointerMove: (e) {
                        if ((_activeButtons & kSecondaryMouseButton) != 0 ||
                            (_activeButtons & kMiddleMouseButton) != 0) {
                          setState(() => _camera.yaw += e.delta.dx * 0.008);
                        } else if ((_activeButtons & kPrimaryMouseButton) !=
                            0) {
                          setState(() => _camera.panByScreenDelta(e.delta));
                        }
                      },
                      onPointerHover: (e) =>
                          _updateHover(e.localPosition, viewport),
                      onPointerSignal: (e) {
                        if (e is PointerScrollEvent) {
                          final factor = e.scrollDelta.dy > 0 ? 0.90 : 1.11;
                          setState(
                            () => _camera.zoomAtScreenPoint(
                              factor,
                              e.localPosition,
                              viewport,
                            ),
                          );
                        }
                      },
                      child: CustomPaint(
                        size: viewport,
                        painter: Tsuma2dPainter(
                          camera: _camera,
                          cartographicAssets: carto,
                          boatAtlases: boats,
                          animTime: _animTime,
                          paperProgram: _paperProgram,
                          waterProgram: _waterProgram,
                          showDistrictLabels: _showDistrictLabels,
                          showHatchShadows: _showHatchShadows,
                          showInteriors: _showInteriors,
                          useWindShader: _useWindShader,
                          hoveredLabel: _hoveredLabel,
                          hoveredWorldPos: _hoveredWorldPos,
                          selectedWorldPos: _selectedWorldPos,
                        ),
                      ),
                    );
                  },
                )
              else
                const Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(
                        color: CartographicPalette.inkDark,
                      ),
                      SizedBox(height: 14),
                      Text(
                        'Inking Tsuma sea chart & baking 64-heading ships…',
                        style: TextStyle(
                          color: CartographicPalette.inkDark,
                          fontFamily: 'Georgia',
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),

              // Compact parchment HUD shell
              Positioned(
                top: 12,
                left: 14,
                right: 14,
                child: _buildTopHud(context),
              ),
              Positioned(
                bottom: 12,
                left: 14,
                right: 14,
                child: Align(
                  alignment: Alignment.bottomLeft,
                  child: _buildBottomBadge(),
                ),
              ),
              if (_selectedTitle != null && !_showInspector)
                Positioned(
                  bottom: 48,
                  right: 14,
                  child: _buildSelectedConceptCard(),
                ),
              if (_showInspector && boats != null)
                Tsuma2dInspector(
                  boatAtlases: boats,
                  archetype: _inspectorArchetype,
                  tab: _inspectorTab,
                  sliceSpread: _inspectorSpread,
                  headingDeg: _inspectorHeadingDeg,
                  sailTint: _inspectorTint,
                  animTime: _animTime,
                  onSelectArchetype: (a) => setState(() {
                    _inspectorArchetype = a;
                    _inspectorTint = a.defaultSailTint;
                  }),
                  onSelectTab: (t) => setState(() => _inspectorTab = t),
                  onSpreadChanged: (v) => setState(() => _inspectorSpread = v),
                  onHeadingChanged: (v) =>
                      setState(() => _inspectorHeadingDeg = v),
                  onTintChanged: (c) => setState(() => _inspectorTint = c),
                  onClose: () => setState(() => _showInspector = false),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopHud(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _ParchmentPill(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              InkWell(
                onTap: () => setState(() => _camera.yaw = 0),
                child: Transform.rotate(
                  angle: -_camera.yaw,
                  child: const Icon(
                    Icons.explore,
                    size: 18,
                    color: CartographicPalette.inkDark,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                'TSUMA · 2D Sea Chart',
                style: TextStyle(
                  color: CartographicPalette.inkDark,
                  fontFamily: 'Georgia',
                  fontWeight: FontWeight.w700,
                  fontSize: 13.5,
                ),
              ),
            ],
          ),
        ),
        for (final preset in Tsuma2dCamera.presets)
          _HudButton(
            label: preset.label,
            selected: _activePresetId == preset.id,
            onTap: () => _selectPreset(preset),
          ),
        _HudButton(
          key: const Key('toggle_inspector_btn'),
          label: 'Ship Craft (I)',
          selected: _showInspector,
          onTap: () => setState(() => _showInspector = !_showInspector),
        ),
        _HudButton(
          key: const Key('toggle_labels_btn'),
          label: 'Labels (L)',
          selected: _showDistrictLabels,
          onTap: () =>
              setState(() => _showDistrictLabels = !_showDistrictLabels),
        ),
        _HudButton(
          key: const Key('toggle_shadows_btn'),
          label: 'Shadows (H)',
          selected: _showHatchShadows,
          onTap: () => setState(() => _showHatchShadows = !_showHatchShadows),
        ),
        _HudButton(
          key: const Key('toggle_interiors_btn'),
          label: 'Interiors (X)',
          selected: _showInteriors,
          onTap: () => setState(() => _showInteriors = !_showInteriors),
        ),
        _HudButton(
          label: '3D Mode',
          selected: false,
          onTap: () => Navigator.of(context).pushReplacement(
            MaterialPageRoute<void>(builder: (_) => const ShukubaPage()),
          ),
        ),
      ],
    );
  }

  Widget _buildSelectedConceptCard() {
    final asset = _selectedConceptAsset;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 265, maxHeight: 300),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xF5F2EAD6),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: CartographicPalette.inkDark, width: 1.4),
          boxShadow: const [
            BoxShadow(
              color: Color(0x401D140E),
              blurRadius: 12,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _selectedTitle ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: CartographicPalette.inkDark,
                        fontFamily: 'Georgia',
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: () => setState(() {
                      _selectedTitle = null;
                      _selectedMeta = null;
                      _selectedWorldPos = null;
                      _selectedConceptAsset = null;
                    }),
                    child: const Icon(
                      Icons.close,
                      size: 16,
                      color: CartographicPalette.inkDark,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                _selectedMeta ?? '',
                style: const TextStyle(
                  color: CartographicPalette.inkSoft,
                  fontSize: 10.5,
                  height: 1.25,
                ),
              ),
              if (asset != null) ...[
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(5),
                  child: Image.asset(
                    asset,
                    width: 242,
                    height: 148,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBottomBadge() {
    final deg = (((-_camera.yaw * 180 / math.pi) % 360) + 360) % 360;
    return _ParchmentPill(
      child: Text(
        _hoveredLabel ??
            'Zero 3D models · ${TsumaMapData.buildings.length} buildings · '
                '7 ships (64 headings) · Heading ${deg.round()}° · '
                'Drag pan · Right-drag/Q-E rotate',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: CartographicPalette.inkDark,
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _ParchmentPill extends StatelessWidget {
  const new({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xEAF2EAD6),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: CartographicPalette.inkDark, width: 1.1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x331E1A14),
            blurRadius: 4,
            offset: Offset(1, 2),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _HudButton extends StatelessWidget {
  const new({
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected
              ? CartographicPalette.inkDark
              : const Color(0xEAF2EAD6),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: CartographicPalette.inkDark, width: 1.1),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.white : CartographicPalette.inkDark,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
