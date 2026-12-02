import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Compact dotted spinner used for loading states.
class DotsLoadingIndicator extends StatefulWidget {
  const DotsLoadingIndicator({
    super.key,
    this.color,
    this.size = 34,
    this.dotCount = 10,
  });

  final Color? color;
  final double size;
  final int dotCount;

  @override
  State<DotsLoadingIndicator> createState() => _DotsLoadingIndicatorState();
}

class _DotsLoadingIndicatorState extends State<DotsLoadingIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 850),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? Theme.of(context).colorScheme.primary;
    return Semantics(
      label: 'Đang tải',
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) => Transform.rotate(
          angle: _controller.value * math.pi * 2,
          child: SizedBox.square(
            dimension: widget.size,
            child: Stack(
              children: List.generate(widget.dotCount, (index) {
                final angle = (math.pi * 2 * index) / widget.dotCount;
                final dotSize = widget.size * 0.16;
                final radius = (widget.size - dotSize) / 2;
                final center = widget.size / 2;
                final opacity = 0.18 + ((index + 1) / widget.dotCount) * 0.82;
                return Positioned(
                  left: center + math.cos(angle) * radius - dotSize / 2,
                  top: center + math.sin(angle) * radius - dotSize / 2,
                  child: Opacity(
                    opacity: opacity,
                    child: Container(
                      width: dotSize,
                      height: dotSize,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
        ),
      ),
    );
  }
}
