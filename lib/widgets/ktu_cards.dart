import 'package:flutter/material.dart';

import '../core/theme/ktu_theme.dart';
import '../models/exam.dart';

class MinimalCard extends StatelessWidget {
  const MinimalCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.borderColor,
    this.color,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? borderColor;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final defaultBg = isDark ? KtuColors.cardDark : KtuColors.cardLight;
    final defaultBorder = isDark ? KtuColors.borderDark : KtuColors.borderLight;

    return Material(
      color: color ?? defaultBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: borderColor ?? defaultBorder, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: padding,
          child: child,
        ),
      ),
    );
  }
}

class KtuLogoMark extends StatelessWidget {
  const KtuLogoMark({
    super.key,
    this.size = 44,
    this.inverted = false,
  });

  final double size;
  final bool inverted;

  @override
  Widget build(BuildContext context) {
    final bg = inverted ? Colors.white : KtuColors.primary;
    final fg = inverted ? KtuColors.primary : Colors.white;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(size * 0.28),
      ),
      alignment: Alignment.center,
      child: Icon(
        Icons.school_rounded,
        color: fg,
        size: size * 0.56,
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

class CountdownBadge extends StatelessWidget {
  const CountdownBadge({
    super.key,
    required this.exam,
    this.now,
  });

  final Exam exam;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final ref = now ?? DateTime.now();
    final urgency = exam.urgency(ref);
    final text = exam.countdownText(ref);

    final Color bg;
    final Color fg;
    switch (urgency) {
      case ExamUrgency.critical:
        bg = KtuColors.danger.withOpacity(0.12);
        fg = KtuColors.danger;
        break;
      case ExamUrgency.soon:
        bg = KtuColors.warning.withOpacity(0.14);
        fg = KtuColors.warning;
        break;
      case ExamUrgency.upcoming:
        bg = KtuColors.secondary.withOpacity(0.12);
        fg = Theme.of(context).brightness == Brightness.dark
            ? const Color(0xFF7BC0F5)
            : KtuColors.primary;
        break;
      case ExamUrgency.past:
        bg = Theme.of(context).colorScheme.surfaceContainerHighest;
        fg = Theme.of(context).colorScheme.onSurfaceVariant;
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: fg,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class AbsenceProgressBar extends StatelessWidget {
  const AbsenceProgressBar({
    super.key,
    required this.usedHours,
    required this.maxHours,
    this.height = 7,
  });

  final int usedHours;
  final int maxHours;
  final double height;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ratio = maxHours <= 0 ? 0.0 : (usedHours / maxHours).clamp(0.0, 1.0);
    final Color color;
    if (maxHours > 0 && usedHours >= maxHours) {
      color = KtuColors.danger;
    } else if (ratio >= 0.7) {
      color = KtuColors.warning;
    } else {
      color = isDark ? const Color(0xFF4DA3E8) : KtuColors.secondary;
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: LinearProgressIndicator(
        value: ratio,
        minHeight: height,
        backgroundColor: isDark ? KtuColors.borderDark : KtuColors.iceBlue,
        valueColor: AlwaysStoppedAnimation<Color>(color),
      ),
    );
  }
}

class EmptyStateView extends StatelessWidget {
  const EmptyStateView({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF172D44) : KtuColors.iceBlue,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Icon(
                  icon,
                  size: 28,
                  color: isDark ? const Color(0xFF7BC0F5) : KtuColors.primary,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                message,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: onAction,
                  icon: const Icon(Icons.add, size: 18),
                  label: Text(actionLabel!),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
