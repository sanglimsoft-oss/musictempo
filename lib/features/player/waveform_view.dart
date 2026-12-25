import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:sanglimsoft_design/sanglimsoft_design.dart';

import '../../audio/worker.dart';

/// The waveform of a song. Tap to move, drag sideways to choose a section.
class WaveformView extends StatefulWidget {
  const WaveformView({
    super.key,
    required this.peaks,
    required this.progress,
    required this.onSeek,
    required this.onSelect,
    this.selection,
    this.marker,
  });

  final Peaks peaks;

  /// All positions are fractions of the song, 0 to 1.
  final double progress;
  final (double, double)? selection;
  final double? marker;
  final ValueChanged<double> onSeek;
  final void Function(double, double) onSelect;

  @override
  State<WaveformView> createState() => _WaveformViewState();
}

class _WaveformViewState extends State<WaveformView> {
  (double, double)? _drag;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        double at(Offset p) => (p.dx / constraints.maxWidth).clamp(0.0, 1.0);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) => widget.onSeek(at(d.localPosition)),
          onHorizontalDragStart: (d) => setState(
            () => _drag = (at(d.localPosition), at(d.localPosition)),
          ),
          onHorizontalDragUpdate: (d) =>
              setState(() => _drag = (_drag!.$1, at(d.localPosition))),
          onHorizontalDragEnd: (_) {
            final drag = _drag;
            setState(() => _drag = null);
            if (drag != null) widget.onSelect(drag.$1, drag.$2);
          },
          child: ClipRRect(
            borderRadius: slCorners,
            child: CustomPaint(
              size: Size(constraints.maxWidth, 120),
              painter: _WaveformPainter(
                peaks: widget.peaks,
                progress: widget.progress,
                selection: _drag ?? widget.selection,
                marker: widget.marker,
                colors: Theme.of(context).colorScheme,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _WaveformPainter extends CustomPainter {
  _WaveformPainter({
    required this.peaks,
    required this.progress,
    required this.selection,
    required this.marker,
    required this.colors,
  });

  final Peaks peaks;
  final double progress;
  final (double, double)? selection;
  final double? marker;
  final ColorScheme colors;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = colors.surfaceContainer,
    );
    final selection = this.selection;
    if (selection != null) {
      canvas.drawRect(
        Rect.fromLTRB(
          math.min(selection.$1, selection.$2) * size.width,
          0,
          math.max(selection.$1, selection.$2) * size.width,
          size.height,
        ),
        Paint()..color = colors.primary.withValues(alpha: 0.18),
      );
    }
    final count = peaks.min.length;
    final wave = Paint()
      ..color = colors.onSurfaceVariant
      ..strokeWidth = 1.5;
    final middle = size.height / 2;
    for (var x = 0.0; x < size.width && count > 0; x += 2) {
      final from = (x / size.width * count).floor();
      final to = math.min(
        count,
        math.max(from + 1, ((x + 2) / size.width * count).floor()),
      );
      var low = 0.0, high = 0.0;
      for (var i = from; i < to; i++) {
        low = math.min(low, peaks.min[i]);
        high = math.max(high, peaks.max[i]);
      }
      canvas.drawLine(
        Offset(x + 1, middle - high * middle - 0.5),
        Offset(x + 1, middle - low * middle + 0.5),
        wave,
      );
    }
    void line(double fraction, Color color) => canvas.drawRect(
      Rect.fromLTWH(fraction * size.width - 1, 0, 2, size.height),
      Paint()..color = color,
    );
    final marker = this.marker;
    if (marker != null) line(marker, colors.primary);
    line(progress, colors.tertiary);
  }

  @override
  bool shouldRepaint(_WaveformPainter old) =>
      old.progress != progress ||
      old.selection != selection ||
      old.marker != marker ||
      old.peaks != peaks ||
      old.colors != colors;
}
