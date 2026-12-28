import 'package:flutter/material.dart';
import '../l10n/app_strings.dart';
import '../theme/app_tokens.dart';

class BottomNavItemData {
  const BottomNavItemData({
    required this.icon,
    required this.activeIcon,
  });

  final IconData icon;
  final IconData activeIcon;
}

/// Persistent pill-highlighted bottom navigation bar supporting light/dark themes and i18n.
class VidSnapBottomNavBar extends StatelessWidget {
  const VidSnapBottomNavBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
  });

  final int currentIndex;
  final ValueChanged<int> onTap;

  static const List<BottomNavItemData> items = [
    BottomNavItemData(
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
    ),
    BottomNavItemData(
      icon: Icons.donut_large_rounded,
      activeIcon: Icons.donut_large_rounded,
    ),
    BottomNavItemData(
      icon: Icons.download_outlined,
      activeIcon: Icons.download_rounded,
    ),
    BottomNavItemData(
      icon: Icons.settings_outlined,
      activeIcon: Icons.settings_rounded,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final labels = [s.navHome, s.navProgress, s.navDownloads, s.navSettings];
    final isDark = AppColors.isDark(context);

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceOf(context),
        border: Border(
          top: BorderSide(color: AppColors.borderOf(context), width: 0.8),
        ),
        boxShadow: isDark ? null : AppShadows.navBar,
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: List.generate(items.length, (index) {
              final item = items[index];
              final label = labels[index];
              final isSelected = index == currentIndex;
              return Expanded(
                child: Semantics(
                  selected: isSelected,
                  button: true,
                  label: label,
                  child: InkWell(
                    onTap: () => onTap(index),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      padding: const EdgeInsets.symmetric(
                        vertical: 6,
                        horizontal: 4,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? AppColors.surfaceTintOf(context)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isSelected ? item.activeIcon : item.icon,
                            size: 21,
                            color: isSelected
                                ? AppColors.accentTextOf(context)
                                : AppColors.mutedOf(context),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: isSelected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: isSelected
                                  ? AppColors.accentTextOf(context)
                                  : AppColors.mutedOf(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}
