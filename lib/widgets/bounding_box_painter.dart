import 'package:flutter/material.dart';

import '../models/fruit_detection.dart';
import '../theme/app_theme.dart';

/// High-precision, modern AI Vision Bounding Box Painter.
/// Renders sleek bounding boxes with subtle glowing outlines, corner brackets,
/// and frosted glass floating badges displaying the box index, fruit name, and accuracy percentage.
class BoundingBoxPainter extends CustomPainter {
  final List<DetectionBoundingBox> boxes;
  final int? imageWidth;
  final int? imageHeight;
  final bool showLabels;
  final double strokeWidth;
  final int? hoveredIndex;
  final String? filterFruitType;

  BoundingBoxPainter({
    required this.boxes,
    this.imageWidth,
    this.imageHeight,
    this.showLabels = true,
    this.strokeWidth = 2.0,
    this.hoveredIndex,
    this.filterFruitType,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (boxes.isEmpty) return;

    // Calculate exact rendered image rectangle when BoxFit.contain is used
    final bool hasValidDimensions =
        imageWidth != null &&
        imageHeight != null &&
        imageWidth! > 0 &&
        imageHeight! > 0;

    double renderedW = size.width;
    double renderedH = size.height;
    double dx = 0.0;
    double dy = 0.0;

    if (hasValidDimensions) {
      final double scale =
          (size.width / imageWidth! < size.height / imageHeight!)
          ? size.width / imageWidth!
          : size.height / imageHeight!;
      renderedW = imageWidth! * scale;
      renderedH = imageHeight! * scale;
      dx = (size.width - renderedW) / 2.0;
      dy = (size.height - renderedH) / 2.0;
    }

    final renderedBounds = Rect.fromLTWH(dx, dy, renderedW, renderedH);

    // Keep track of placed badge positions to prevent overlapping collision
    final List<Rect> placedBadges = [];

    for (int i = 0; i < boxes.length; i++) {
      final box = boxes[i];
      final int boxIndex = box.index ?? (i + 1);
      final bool isHovered = hoveredIndex == boxIndex;

      final bool isFilteredOut =
          filterFruitType != null &&
          filterFruitType!.isNotEmpty &&
          filterFruitType!.toLowerCase() != 'all' &&
          !box.fruitType.toLowerCase().contains(filterFruitType!.toLowerCase());

      final rect = hasValidDimensions
          ? Rect.fromLTRB(
              dx + (box.xmin * renderedW),
              dy + (box.ymin * renderedH),
              dx + (box.xmax * renderedW),
              dy + (box.ymax * renderedH),
            )
          : box.toRect(size);

      final color = AppTheme.getFruitColor(box.fruitType);
      final double effectiveStroke = isHovered
          ? (strokeWidth + 1.2)
          : strokeWidth;

      // 1. Ultra-subtle interior tint: preserves natural fruit texture and visibility
      final fillPaint = Paint()
        ..color = color.withValues(
          alpha: isFilteredOut ? 0.01 : (isHovered ? 0.12 : 0.04),
        )
        ..style = PaintingStyle.fill;

      // 2. Soft outer glow / shadow for high contrast on light or dark fruit backgrounds
      final shadowPaint = Paint()
        ..color = Colors.black.withValues(alpha: isFilteredOut ? 0.20 : 0.60)
        ..style = PaintingStyle.stroke
        ..strokeWidth = effectiveStroke + 1.8
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5);

      // 3. Crisp modern bounding box border
      final strokePaint = Paint()
        ..color = color.withValues(
          alpha: isFilteredOut ? 0.20 : (isHovered ? 1.0 : 0.90),
        )
        ..style = PaintingStyle.stroke
        ..strokeWidth = effectiveStroke;

      final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(8));

      canvas.drawRRect(rrect, shadowPaint);
      canvas.drawRRect(rrect, fillPaint);
      canvas.drawRRect(rrect, strokePaint);

      // 4. Modern Corner Reticle Brackets (Professional AI Vision Aesthetic)
      final cornerPaint = Paint()
        ..color = color.withValues(alpha: isFilteredOut ? 0.25 : 1.0)
        ..style = PaintingStyle.stroke
        ..strokeWidth = effectiveStroke + 1.0
        ..strokeCap = StrokeCap.round;

      final double cornerW = (rect.width * 0.16).clamp(8.0, 20.0);
      final double cornerH = (rect.height * 0.16).clamp(8.0, 20.0);

      // Top-Left Reticle
      canvas.drawLine(
        Offset(rect.left + 4, rect.top),
        Offset(rect.left + cornerW, rect.top),
        cornerPaint,
      );
      canvas.drawLine(
        Offset(rect.left, rect.top + 4),
        Offset(rect.left, rect.top + cornerH),
        cornerPaint,
      );

      // Top-Right Reticle
      canvas.drawLine(
        Offset(rect.right - 4, rect.top),
        Offset(rect.right - cornerW, rect.top),
        cornerPaint,
      );
      canvas.drawLine(
        Offset(rect.right, rect.top + 4),
        Offset(rect.right, rect.top + cornerH),
        cornerPaint,
      );

      // Bottom-Left Reticle
      canvas.drawLine(
        Offset(rect.left + 4, rect.bottom),
        Offset(rect.left + cornerW, rect.bottom),
        cornerPaint,
      );
      canvas.drawLine(
        Offset(rect.left, rect.bottom - 4),
        Offset(rect.left, rect.bottom - cornerH),
        cornerPaint,
      );

      // Bottom-Right Reticle
      canvas.drawLine(
        Offset(rect.right - 4, rect.bottom),
        Offset(rect.right - cornerW, rect.bottom),
        cornerPaint,
      );
      canvas.drawLine(
        Offset(rect.right, rect.bottom - 4),
        Offset(rect.right, rect.bottom - cornerH),
        cornerPaint,
      );

      // 5. Sleek Frosted Glass Floating Badge
      if (showLabels) {
        final confidenceStr = box.confidence != null
            ? '${(box.confidence! * 100).toStringAsFixed(1)}%'
            : '';

        final textSpan = TextSpan(
          children: [
            TextSpan(
              text: '#$boxIndex ',
              style: TextStyle(
                color: color,
                fontSize: 11.0,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.2,
              ),
            ),
            TextSpan(
              text: '${box.fruitType} ',
              style: const TextStyle(
                color: Color(0xFFF8FAFC),
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.1,
              ),
            ),
            if (confidenceStr.isNotEmpty)
              TextSpan(
                text: confidenceStr,
                style: const TextStyle(
                  color: Color(0xFFD9F99D), // luminous lime-green
                  fontSize: 11.0,
                  fontWeight: FontWeight.w800,
                ),
              ),
          ],
        );

        final textPainter = TextPainter(
          text: textSpan,
          textDirection: TextDirection.ltr,
        )..layout();

        const double hPadding = 8.0;
        const double vPadding = 4.0;
        final double badgeW =
            textPainter.width +
            (hPadding * 2) +
            8.0; // includes space for indicator dot
        final double badgeH = textPainter.height + (vPadding * 2);

        // Position badge above top-left of box
        double badgeLeft = rect.left.clamp(
          renderedBounds.left + 4.0,
          renderedBounds.right - badgeW - 4.0,
        );
        double badgeTop = rect.top - badgeH - 4.0;

        // If overflowing the top of the image, place inside the box
        if (badgeTop < renderedBounds.top + 2.0) {
          badgeTop = rect.top + 5.0;
        }

        // Collision avoidance with other placed badges
        Rect candidateBadge = Rect.fromLTWH(
          badgeLeft,
          badgeTop,
          badgeW,
          badgeH,
        );
        for (final placed in placedBadges) {
          if (candidateBadge.overlaps(placed)) {
            badgeTop = placed.bottom + 2.0;
            if (badgeTop + badgeH > rect.bottom) {
              badgeTop = rect.top + 5.0;
              badgeLeft = (placed.right + 4.0).clamp(
                renderedBounds.left + 4.0,
                renderedBounds.right - badgeW - 4.0,
              );
            }
            candidateBadge = Rect.fromLTWH(badgeLeft, badgeTop, badgeW, badgeH);
          }
        }
        placedBadges.add(candidateBadge);

        final badgeRRect = RRect.fromRectAndRadius(
          candidateBadge,
          const Radius.circular(6.0),
        );

        // Dark obsidian glass background
        final badgeBgPaint = Paint()
          ..color =
              const Color(0xF2090D16) // 95% opaque deep slate
          ..style = PaintingStyle.fill;

        // Subtle soft shadow
        final badgeShadowPaint = Paint()
          ..color = Colors.black.withValues(alpha: 0.70)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.0);

        // Thin luminous border matching fruit color
        final badgeBorderPaint = Paint()
          ..color = color.withValues(alpha: 0.70)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0;

        canvas.drawRRect(badgeRRect, badgeShadowPaint);
        canvas.drawRRect(badgeRRect, badgeBgPaint);
        canvas.drawRRect(badgeRRect, badgeBorderPaint);

        // Accent indicator dot on the left
        final dotCenter = Offset(
          badgeLeft + hPadding + 2.0,
          badgeTop + (badgeH / 2),
        );
        final dotPaint = Paint()
          ..color = color
          ..style = PaintingStyle.fill;
        canvas.drawCircle(dotCenter, 3.0, dotPaint);

        // Paint rich typography
        textPainter.paint(
          canvas,
          Offset(badgeLeft + hPadding + 8.0, badgeTop + vPadding),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant BoundingBoxPainter oldDelegate) {
    return oldDelegate.boxes != boxes ||
        oldDelegate.imageWidth != imageWidth ||
        oldDelegate.imageHeight != imageHeight ||
        oldDelegate.showLabels != showLabels ||
        oldDelegate.strokeWidth != strokeWidth ||
        oldDelegate.hoveredIndex != hoveredIndex ||
        oldDelegate.filterFruitType != filterFruitType;
  }
}
