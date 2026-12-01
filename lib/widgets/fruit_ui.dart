import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

enum PillTone { lime, teal, rose, amber, neutral }
enum PillSize { sm, md }

class FruitPill extends StatelessWidget {
  final Widget child;
  final PillTone tone;
  final PillSize size;

  const FruitPill({
    super.key,
    required this.child,
    this.tone = PillTone.neutral,
    this.size = PillSize.sm,
  });

  @override
  Widget build(BuildContext context) {
    Color bg;
    Color border;
    Color fg;

    switch (tone) {
      case PillTone.lime:
        bg = AppTheme.lime300.withValues(alpha: 0.12);
        border = AppTheme.lime300.withValues(alpha: 0.35);
        fg = const Color(0xFFD9F99D);
        break;
      case PillTone.teal:
        bg = AppTheme.teal.withValues(alpha: 0.12);
        border = AppTheme.teal.withValues(alpha: 0.35);
        fg = const Color(0xFF9FE9DD);
        break;
      case PillTone.rose:
        bg = AppTheme.rose.withValues(alpha: 0.12);
        border = AppTheme.rose.withValues(alpha: 0.35);
        fg = const Color(0xFFFECDD3);
        break;
      case PillTone.amber:
        bg = AppTheme.amber.withValues(alpha: 0.12);
        border = AppTheme.amber.withValues(alpha: 0.35);
        fg = const Color(0xFFFDE68A);
        break;
      case PillTone.neutral:
        bg = Colors.black.withValues(alpha: 0.25);
        border = Colors.white.withValues(alpha: 0.12);
        fg = AppTheme.textSlate300;
        break;
    }

    final padH = size == PillSize.sm ? 8.0 : 10.0;
    final padV = size == PillSize.sm ? 3.0 : 5.0;
    final fontSz = size == PillSize.sm ? 10.5 : 12.0;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: padH, vertical: padV),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: border, width: 1),
      ),
      child: DefaultTextStyle(
        style: TextStyle(
          color: fg,
          fontSize: fontSz,
          fontWeight: FontWeight.w600,
        ),
        child: child,
      ),
    );
  }
}

class FruitCard extends StatelessWidget {
  final int? step;
  final Widget? icon;
  final String? title;
  final String? subtitle;
  final Widget? action;
  final Widget child;
  final EdgeInsetsGeometry padding;

  const FruitCard({
    super.key,
    this.step,
    this.icon,
    this.title,
    this.subtitle,
    this.action,
    required this.child,
    this.padding = const EdgeInsets.all(20),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.darkCardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.darkCardBorder, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null || action != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        if (step != null) ...[
                          Container(
                            width: 32,
                            height: 32,
                            decoration: const BoxDecoration(
                              color: AppTheme.lime300,
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              '$step',
                              style: const TextStyle(
                                color: AppTheme.limeDarkText,
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                        ] else if (icon != null) ...[
                          Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: AppTheme.lime300.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            alignment: Alignment.center,
                            child: IconTheme(
                              data: const IconThemeData(color: AppTheme.lime300, size: 18),
                              child: icon!,
                            ),
                          ),
                          const SizedBox(width: 12),
                        ],
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title!,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: -0.2,
                                ),
                              ),
                              if (subtitle != null) ...[
                                const SizedBox(height: 2),
                                Text(
                                  subtitle!,
                                  style: const TextStyle(
                                    color: AppTheme.textSlate500,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  ?action,
                ],
              ),
            ),
          Padding(
            padding: padding,
            child: child,
          ),
        ],
      ),
    );
  }
}

class PageHeader extends StatelessWidget {
  final String? eyebrow;
  final String title;
  final String? subtitle;
  final Widget? right;

  const PageHeader({
    super.key,
    this.eyebrow,
    required this.title,
    this.subtitle,
    this.right,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (eyebrow != null) ...[
                  Text(
                    eyebrow!.toUpperCase(),
                    style: TextStyle(
                      color: AppTheme.lime300.withValues(alpha: 0.85),
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 2.0,
                    ),
                  ),
                  const SizedBox(height: 4),
                ],
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                    letterSpacing: -0.4,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    subtitle!,
                    style: const TextStyle(
                      color: AppTheme.textSlate400,
                      fontSize: 14,
                      height: 1.4,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (right != null) ...[
            const SizedBox(width: 16),
            right!,
          ],
        ],
      ),
    );
  }
}

class SectionHeading extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? right;

  const SectionHeading({
    super.key,
    required this.title,
    this.subtitle,
    this.right,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    letterSpacing: -0.2,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    subtitle!,
                    style: const TextStyle(
                      color: AppTheme.textSlate400,
                      fontSize: 13,
                    ),
                  ),
                ],
              ],
            ),
          ),
          ?right,
        ],
      ),
    );
  }
}

class StatusChip extends StatelessWidget {
  final bool ready;

  const StatusChip({super.key, required this.ready});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: AppTheme.darkCardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.darkCardBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: ready ? AppTheme.lime300 : AppTheme.textSlate500,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            ready ? 'Ready · works offline' : 'Getting ready…',
            style: const TextStyle(
              color: AppTheme.textSlate400,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class MeterBar extends StatelessWidget {
  final double value; // 0 to 100
  final Color color;

  const MeterBar({
    super.key,
    required this.value,
    this.color = AppTheme.lime300,
  });

  @override
  Widget build(BuildContext context) {
    final clamped = (value / 100.0).clamp(0.02, 1.0);
    return Container(
      height: 8,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(4),
      ),
      alignment: Alignment.centerLeft,
      child: FractionallySizedBox(
        widthFactor: clamped,
        child: Container(
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(4),
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: 0.35),
                blurRadius: 8,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class FruitAvatar extends StatelessWidget {
  final String name;
  final double size;

  const FruitAvatar({super.key, required this.name, this.size = 40});

  @override
  Widget build(BuildContext context) {
    String initials = 'F';
    final parts = name.trim().split(' ').where((p) => p.isNotEmpty).toList();
    if (parts.isNotEmpty) {
      initials = parts.first[0];
      if (parts.length > 1 && parts.last.isNotEmpty) {
        initials += parts.last[0];
      }
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppTheme.lime300, AppTheme.teal],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      alignment: Alignment.center,
      child: Text(
        initials.toUpperCase(),
        style: TextStyle(
          color: AppTheme.limeDarkText,
          fontSize: size * 0.38,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}
