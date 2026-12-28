import 'package:flutter/material.dart';
import '../theme/app_tokens.dart';

/// Marca do FLW Downloader: quatro pontos num círculo escuro.
class FlwMark extends StatelessWidget {
  const FlwMark({super.key, this.size = 44});

  final double size;

  @override
  Widget build(BuildContext context) {
    final dot = size * 7 / 44;
    final gap = size * 4 / 44;
    Widget row() => Row(
          mainAxisSize: MainAxisSize.min,
          spacing: gap,
          children: [
            for (var i = 0; i < 2; i++)
              Container(
                width: dot,
                height: dot,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
              ),
          ],
        );
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.isDark(context) ? AppColors.darkRaised : AppColors.dark,
        shape: BoxShape.circle,
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: gap,
        children: [row(), row()],
      ),
    );
  }
}

/// Nome da marca com o traço de marcador amarelo por baixo.
class FlwWordmark extends StatelessWidget {
  const FlwWordmark({super.key, this.fontSize = 20});

  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final dark = AppColors.isDark(context);
    return Stack(
      children: [
        Positioned(
          left: 0,
          right: 0,
          bottom: fontSize * 0.1,
          height: fontSize * 0.42,
          child: ColoredBox(
            color: AppColors.highlight.withValues(alpha: dark ? 0.35 : 1),
          ),
        ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: fontSize * 0.12),
          child: Text(
            'FLW Downloader',
            style: TextStyle(
              fontSize: fontSize,
              height: 1.25,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
              color: AppColors.textOf(context),
            ),
          ),
        ),
      ],
    );
  }
}
