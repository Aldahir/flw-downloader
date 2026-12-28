import 'package:flutter/material.dart';
import '../theme/app_tokens.dart';

/// Decorative audio waveform bar visualizer synced to playback progress.
class AudioWaveform extends StatelessWidget {
  const AudioWaveform({
    super.key,
    required this.progress,
    this.height = 42,
  });

  final double progress;
  final double height;

  static const List<double> _bars = [
    0.22, 0.38, 0.65, 0.45, 0.85, 0.55, 0.92, 0.48,
    0.72, 0.35, 0.98, 0.62, 0.80, 0.42, 0.68, 0.90,
    0.52, 0.76, 0.34, 0.60, 0.88, 0.46, 0.70, 0.30,
    0.58, 0.40, 0.28, 0.50, 0.36, 0.22,
  ];

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: CustomPaint(
        size: Size.infinite,
        painter: _WaveformPainter(
          bars: _bars,
          progress: progress.clamp(0.0, 1.0),
        ),
      ),
    );
  }
}

class _WaveformPainter extends CustomPainter {
  const _WaveformPainter({
    required this.bars,
    required this.progress,
  });

  final List<double> bars;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final count = bars.length;
    final slotWidth = size.width / count;
    final barWidth = (slotWidth * 0.52).clamp(2.5, 4.5);

    final activePaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.bottomCenter,
        end: Alignment.topCenter,
        colors: [AppColors.accentPink, AppColors.audioEnd],
      ).createShader(Offset.zero & size);

    final inactivePaint = Paint()..color = AppColors.textSubtle.withValues(alpha: 0.35);

    for (var i = 0; i < count; i++) {
      final barHeight = (bars[i] * size.height).clamp(6.0, size.height);
      final left = i * slotWidth + (slotWidth - barWidth) / 2;
      final top = (size.height - barHeight) / 2;
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(left, top, barWidth, barHeight),
        const Radius.circular(4),
      );
      final isPlayed = (i / count) <= progress;
      canvas.drawRRect(rect, isPlayed ? activePaint : inactivePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _WaveformPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
