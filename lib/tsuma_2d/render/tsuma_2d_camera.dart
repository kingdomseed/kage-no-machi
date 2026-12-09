import 'dart:math' as math;
import 'dart:ui' show Canvas, Offset, Size;

import 'package:kage_no_machi/tsuma_2d/data/tsuma_map_data.dart';

typedef Tsuma2dDrawItem = ({double depth, void Function(Canvas canvas) draw});

typedef Tsuma2dPreset = ({
  String id,
  String label,
  double targetX,
  double targetZ,
  double zoom,
  double yaw,
});

typedef Tsuma2dQuadrantBox = ({
  String id,
  String label,
  double uMin,
  double vMin,
  double uMax,
  double vMax,
});

class Tsuma2dCamera {
  new({
    this.targetX = 0.0,
    this.targetZ = -25.0,
    this.zoom = 1.22,
    this.yaw = 0.0,
    this.pitchRatio = 0.62,
    this.heightScale = 0.78,
  });

  double targetX;
  double targetZ;
  double zoom;
  double yaw;
  final double pitchRatio;
  final double heightScale;

  static const double minZoom = 0.55;
  static const double maxZoom = 8.5;

  static final List<Tsuma2dPreset> presets = [
    (
      id: 'overview',
      label: 'Tsuma Overview',
      targetX: 0.0,
      targetZ: -25.0,
      zoom: 1.12,
      yaw: 0.0,
    ),
    (
      id: 'harbor_boats',
      label: 'Harbor & Ships',
      targetX: TsumaMapData.mapUToX(0.39),
      targetZ: TsumaMapData.mapVToZ(0.83),
      zoom: 2.65,
      yaw: 0.0,
    ),
    (
      id: 'central_sake_house',
      label: 'Sake House & Market',
      targetX: TsumaMapData.mapUToX(0.49),
      targetZ: TsumaMapData.mapVToZ(0.64),
      zoom: 2.95,
      yaw: 0.0,
    ),
    (
      id: 'amaterasu_shrine',
      label: 'Temple to Amaterasu',
      targetX: TsumaMapData.mapUToX(0.42),
      targetZ: TsumaMapData.mapVToZ(0.39),
      zoom: 2.55,
      yaw: 0.0,
    ),
    (
      id: 'west_gate_estates',
      label: 'West Gate & Estates',
      targetX: TsumaMapData.mapUToX(0.21),
      targetZ: TsumaMapData.mapVToZ(0.51),
      zoom: 2.65,
      yaw: 0.0,
    ),
    (
      id: 'academy_east',
      label: 'Kakita Academy',
      targetX: TsumaMapData.mapUToX(0.80),
      targetZ: TsumaMapData.mapVToZ(0.62),
      zoom: 2.45,
      yaw: 0.0,
    ),
    (
      id: 'rotated_harbor',
      label: 'Rotated Harbor',
      targetX: TsumaMapData.mapUToX(0.39),
      targetZ: TsumaMapData.mapVToZ(0.83),
      zoom: 2.60,
      yaw: 0.72,
    ),
  ];

  static const List<Tsuma2dQuadrantBox> quadrantBoxes = [
    (
      id: 'q1',
      label: 'Q1 NW Estates',
      uMin: 0.10,
      vMin: 0.35,
      uMax: 0.38,
      vMax: 0.57,
    ),
    (
      id: 'q2',
      label: 'Q2 Amaterasu',
      uMin: 0.27,
      vMin: 0.29,
      uMax: 0.52,
      vMax: 0.55,
    ),
    (
      id: 'q3',
      label: 'Q3 West Town',
      uMin: 0.09,
      vMin: 0.52,
      uMax: 0.42,
      vMax: 0.81,
    ),
    (
      id: 'q4',
      label: 'Q4 NE Shrine',
      uMin: 0.45,
      vMin: 0.34,
      uMax: 0.75,
      vMax: 0.57,
    ),
    (
      id: 'q5',
      label: 'Q5 Central West',
      uMin: 0.36,
      vMin: 0.51,
      uMax: 0.54,
      vMax: 0.80,
    ),
    (
      id: 'q6',
      label: 'Q6 Central East',
      uMin: 0.49,
      vMin: 0.52,
      uMax: 0.72,
      vMax: 0.78,
    ),
    (
      id: 'q7',
      label: 'Q7 East Academy',
      uMin: 0.67,
      vMin: 0.44,
      uMax: 0.95,
      vMax: 0.77,
    ),
    (
      id: 'q8',
      label: 'Q8 South Harbor',
      uMin: 0.16,
      vMin: 0.72,
      uMax: 0.76,
      vMax: 0.93,
    ),
  ];

  void frameUvBox(
    double uMin,
    double vMin,
    double uMax,
    double vMax,
    Size viewport,
  ) {
    final centerU = (uMin + uMax) * 0.5;
    final centerV = (vMin + vMax) * 0.5;
    targetX = TsumaMapData.mapUToX(centerU);
    targetZ = TsumaMapData.mapVToZ(centerV);
    yaw = 0;
    final worldW = (uMax - uMin) * TsumaMapData.mapSpanX;
    final worldH = (vMax - vMin) * TsumaMapData.mapSpanZ;
    final zoomX = viewport.width / math.max(1, worldW);
    final zoomZ = viewport.height / math.max(1, worldH * pitchRatio);
    zoom = math.min(zoomX, zoomZ).clamp(minZoom, maxZoom);
  }

  void applyPreset(Tsuma2dPreset preset) {
    targetX = preset.targetX;
    targetZ = preset.targetZ;
    zoom = preset.zoom.clamp(minZoom, maxZoom);
    yaw = preset.yaw;
  }

  void panByScreenDelta(Offset delta) {
    final rx = -delta.dx / zoom;
    final rz = delta.dy / (zoom * pitchRatio);
    final c = math.cos(yaw);
    final s = math.sin(yaw);
    targetX = (targetX + rx * c + rz * s).clamp(-740.0, 740.0);
    targetZ = (targetZ - rx * s + rz * c).clamp(-620.0, 660.0);
  }

  void zoomAtScreenPoint(double factor, Offset screenPos, Size viewport) {
    final before = screenToWorldXZ(screenPos, viewport);
    zoom = (zoom * factor).clamp(minZoom, maxZoom);
    final after = screenToWorldXZ(screenPos, viewport);
    targetX = (targetX + before.x - after.x).clamp(-740.0, 740.0);
    targetZ = (targetZ + before.z - after.z).clamp(-620.0, 660.0);
  }

  ({double rx, double rz}) toCameraPlane(double x, double z) {
    final dx = x - targetX;
    final dz = z - targetZ;
    final c = math.cos(yaw);
    final s = math.sin(yaw);
    return (rx: dx * c - dz * s, rz: dx * s + dz * c);
  }

  Offset project(double x, double y, double z, Size viewport) {
    final p = toCameraPlane(x, z);
    final sx = viewport.width * 0.5 + p.rx * zoom;
    final sy =
        viewport.height * 0.5 -
        p.rz * zoom * pitchRatio -
        y * zoom * heightScale;
    return Offset(sx, sy);
  }

  /// Depth sort key along the camera look axis: larger values are farther
  /// from the viewer and should be painted first.
  double depthKey(double x, double z) => toCameraPlane(x, z).rz;

  ({double x, double z}) screenToWorldXZ(Offset screenPos, Size viewport) {
    final rx = (screenPos.dx - viewport.width * 0.5) / zoom;
    final rz = -(screenPos.dy - viewport.height * 0.5) / (zoom * pitchRatio);
    final c = math.cos(yaw);
    final s = math.sin(yaw);
    return (x: targetX + rx * c + rz * s, z: targetZ - rx * s + rz * c);
  }
}
