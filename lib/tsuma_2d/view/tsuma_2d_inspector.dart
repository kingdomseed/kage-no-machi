import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:kage_no_machi/tsuma_2d/render/cartographic_base_baker.dart';
import 'package:kage_no_machi/tsuma_2d/ships/boat_archetypes.dart';
import 'package:kage_no_machi/tsuma_2d/ships/boat_atlas_baker.dart';
import 'package:kage_no_machi/tsuma_2d/ships/boat_slice_painter.dart';
import 'package:material_ui/material_ui.dart';

enum InspectorTab { sliceStack, splitAtlas }

class Tsuma2dInspector extends StatelessWidget {
  const new({
    required this.boatAtlases,
    required this.archetype,
    required this.tab,
    required this.sliceSpread,
    required this.headingDeg,
    required this.sailTint,
    required this.animTime,
    required this.onSelectArchetype,
    required this.onSelectTab,
    required this.onSpreadChanged,
    required this.onHeadingChanged,
    required this.onTintChanged,
    required this.onClose,
    super.key,
  });

  final BoatAtlasCollection boatAtlases;
  final BoatArchetype archetype;
  final InspectorTab tab;
  final double sliceSpread;
  final double headingDeg;
  final Color sailTint;
  final double animTime;
  final ValueChanged<BoatArchetype> onSelectArchetype;
  final ValueChanged<InspectorTab> onSelectTab;
  final ValueChanged<double> onSpreadChanged;
  final ValueChanged<double> onHeadingChanged;
  final ValueChanged<Color> onTintChanged;
  final VoidCallback onClose;

  static const List<({String name, Color color})> tintSwatches = [
    (name: 'Crane Indigo', color: Color(0xFF4B6D96)),
    (name: 'Russet Clay', color: Color(0xFF9C4B38)),
    (name: 'Royal Plum', color: Color(0xFF7B3E7A)),
    (name: 'Saffron Gold', color: Color(0xFFC59B38)),
    (name: 'Hemp Cream', color: Color(0xFFD9CFAF)),
  ];

  @override
  Widget build(BuildContext context) {
    final atlas = boatAtlases.atlases[archetype.id];
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 880, maxHeight: 560),
          child: Material(
            color: const Color(0xF5EFE6D0),
            elevation: 18,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: const BorderSide(
                color: CartographicPalette.inkDark,
                width: 1.8,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildHeader(),
                  const SizedBox(height: 10),
                  _buildArchetypeBar(),
                  const SizedBox(height: 12),
                  Expanded(
                    child: tab == InspectorTab.sliceStack
                        ? _buildSliceView()
                        : _buildAtlasView(atlas),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        const Icon(Icons.explore_outlined, color: CartographicPalette.inkDark),
        const SizedBox(width: 8),
        const Expanded(
          child: Text(
            'Ship Craft Inspector — Zero 3D Models',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: CartographicPalette.inkDark,
              fontFamily: 'Georgia',
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        _TabPill(
          label: '18-Slice Stack',
          selected: tab == InspectorTab.sliceStack,
          onTap: () => onSelectTab(InspectorTab.sliceStack),
        ),
        const SizedBox(width: 8),
        _TabPill(
          label: '64-Heading Split Atlas',
          selected: tab == InspectorTab.splitAtlas,
          onTap: () => onSelectTab(InspectorTab.splitAtlas),
        ),
        const SizedBox(width: 10),
        IconButton(
          key: const Key('inspector_close_btn'),
          onPressed: onClose,
          icon: const Icon(Icons.close, color: CartographicPalette.inkDark),
          tooltip: 'Close Inspector (I)',
        ),
      ],
    );
  }

  Widget _buildArchetypeBar() {
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        for (final a in BoatArchetype.all)
          ChoiceChip(
            label: Text(a.displayName),
            selected: a.id == archetype.id,
            selectedColor: CartographicPalette.craneSlateLit,
            backgroundColor: const Color(0xFFE3DAC2),
            labelStyle: TextStyle(
              color: a.id == archetype.id
                  ? Colors.white
                  : CartographicPalette.inkDark,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
            onSelected: (_) => onSelectArchetype(a),
          ),
      ],
    );
  }

  Widget _buildSliceView() {
    return Row(
      children: [
        Expanded(
          flex: 3,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: CartographicPalette.waterBase,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: CartographicPalette.inkDark),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(7),
              child: CustomPaint(
                painter: _SlicePreviewPainter(
                  archetype: archetype,
                  sliceSpread: sliceSpread,
                  headingRad: headingDeg * math.pi / 180.0,
                  sailTint: sailTint,
                  animTime: animTime,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 14),
        SizedBox(
          width: 245,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '1. One Top-Down Hull Drawing',
                  style: TextStyle(
                    color: CartographicPalette.inkDark,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Stacked vertically across 18 slices: slices 1–13 form the '
                  'hull & planked deck; slices 14–18 draw gunwales or cabin.',
                  style: TextStyle(color: Color(0xFF3E3B35), fontSize: 12),
                ),
                const SizedBox(height: 14),
                Text(
                  'Slice Spread: ${sliceSpread.toStringAsFixed(1)}×',
                  style: const TextStyle(
                    color: CartographicPalette.inkDark,
                    fontWeight: FontWeight.w600,
                    fontSize: 12.5,
                  ),
                ),
                Slider(
                  key: const Key('slice_spread_slider'),
                  value: sliceSpread,
                  min: 1,
                  max: 4.5,
                  activeColor: CartographicPalette.craneSlateLit,
                  onChanged: onSpreadChanged,
                ),
                Text(
                  'Heading: ${headingDeg.round()}°',
                  style: const TextStyle(
                    color: CartographicPalette.inkDark,
                    fontWeight: FontWeight.w600,
                    fontSize: 12.5,
                  ),
                ),
                Slider(
                  key: const Key('heading_slider'),
                  value: headingDeg,
                  max: 360,
                  activeColor: CartographicPalette.craneSlateLit,
                  onChanged: onHeadingChanged,
                ),
                const SizedBox(height: 6),
                const Text(
                  'Runtime Sail Tint',
                  style: TextStyle(
                    color: CartographicPalette.inkDark,
                    fontWeight: FontWeight.w600,
                    fontSize: 12.5,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final sw in tintSwatches)
                      GestureDetector(
                        onTap: () => onTintChanged(sw.color),
                        child: Tooltip(
                          message: sw.name,
                          child: Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: sw.color,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: sailTint == sw.color
                                    ? CartographicPalette.inkDark
                                    : Colors.black26,
                                width: sailTint == sw.color ? 2.5 : 1,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAtlasView(BakedBoatAtlas? atlas) {
    if (atlas == null) {
      return const Center(child: Text('Atlas not baked'));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '64 headings (5.625° steps) · Split Hull + Neutral Sail sheets · '
          '${boatAtlases.totalSpriteCount ~/ 3} hull/sail frames across '
          '${boatAtlases.atlases.length} archetypes baked in '
          '${boatAtlases.bakeMillis} ms',
          style: const TextStyle(
            color: Color(0xFF3E3B35),
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: Row(
            children: [
              Expanded(
                child: _AtlasPane(
                  title: 'Hull Sheet (64 Headings)',
                  image: atlas.hullSheet,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _AtlasPane(
                  title: 'Neutral Sail Sheet (Shader-Bent & Tinted)',
                  image: atlas.sailSheet,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TabPill extends StatelessWidget {
  const new({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected
              ? CartographicPalette.inkDark
              : const Color(0xFFE0D7BF),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: CartographicPalette.inkDark),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.white : CartographicPalette.inkDark,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _AtlasPane extends StatelessWidget {
  const new({required this.title, required this.image});

  final String title;
  final ui.Image image;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: CartographicPalette.waterBase,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: CartographicPalette.inkDark),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(
              title,
              style: const TextStyle(
                color: CartographicPalette.inkDark,
                fontWeight: FontWeight.w700,
                fontSize: 12.5,
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: RawImage(image: image, fit: BoxFit.contain),
            ),
          ),
        ],
      ),
    );
  }
}

class _SlicePreviewPainter extends CustomPainter {
  const new({
    required this.archetype,
    required this.sliceSpread,
    required this.headingRad,
    required this.sailTint,
    required this.animTime,
  });

  final BoatArchetype archetype;
  final double sliceSpread;
  final double headingRad;
  final Color sailTint;
  final double animTime;

  @override
  void paint(Canvas canvas, Size size) {
    // Sea-chart grid lines behind ship preview
    final gridPaint = Paint()
      ..color = CartographicPalette.rhumbLine
      ..strokeWidth = 0.9;
    for (var i = -2; i <= 5; i++) {
      final offset = i * 90.0;
      canvas
        ..drawLine(
          Offset(0, size.height * 0.2 + offset * 0.6),
          Offset(size.width, size.height * 0.8 + offset * 0.6),
          gridPaint,
        )
        ..drawLine(
          Offset(offset * 1.4, size.height),
          Offset(offset * 1.4 + size.width * 0.8, 0),
          gridPaint,
        );
    }

    final ppm = (size.height * 0.25) / math.max(archetype.lengthMeters, 10);
    final anchor = Offset(size.width * 0.44, size.height * 0.78);
    BoatSlicePainter.paintShipStack(
      canvas: canvas,
      center: anchor,
      archetype: archetype,
      headingRad: headingRad,
      pixelsPerMeter: ppm,
      sliceSpread: sliceSpread,
      showAnnotations: true,
      windPhase: animTime,
      sailColorOverride: sailTint,
    );
  }

  @override
  bool shouldRepaint(covariant _SlicePreviewPainter oldDelegate) => true;
}
