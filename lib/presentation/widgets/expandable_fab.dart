import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Genişletilebilir Floating Action Button.
///
/// Kapalı durumdayken tek bir FAB, açık durumdayken
/// birden fazla mini FAB seçeneği gösterir.
class ExpandableFab extends StatefulWidget {
  final List<FabAction> actions;
  final IconData icon;
  final IconData closeIcon;

  const ExpandableFab({
    super.key,
    required this.actions,
    this.icon = Icons.add_rounded,
    this.closeIcon = Icons.close_rounded,
  });

  @override
  State<ExpandableFab> createState() => _ExpandableFabState();
}

class _ExpandableFabState extends State<ExpandableFab>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _expandAnimation;
  bool _isOpen = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _expandAnimation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _toggle() {
    setState(() {
      _isOpen = !_isOpen;
      if (_isOpen) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return SizedBox(
      width: 200,
      height: 56.0 + (widget.actions.length * 64.0) + 16,
      child: Stack(
        alignment: Alignment.bottomRight,
        children: [
          // Overlay scrim
          if (_isOpen)
            Positioned.fill(
              child: GestureDetector(
                onTap: _toggle,
                child: const SizedBox.expand(),
              ),
            ),
          // Mini FABs
          ...widget.actions.asMap().entries.map((entry) {
            final index = entry.key;
            final action = entry.value;
            final offset = (index + 1) * 64.0;

            return AnimatedBuilder(
              animation: _expandAnimation,
              builder: (context, child) {
                return Positioned(
                  bottom: offset * _expandAnimation.value,
                  right: 0,
                  child: Opacity(
                    opacity: _expandAnimation.value,
                    child: Transform.scale(
                      scale: _expandAnimation.value,
                      child: child,
                    ),
                  ),
                );
              },
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Label chip
                  Material(
                    elevation: 2,
                    borderRadius: BorderRadius.circular(8),
                    color: colorScheme.surfaceContainerHigh,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      child: Text(
                        action.label,
                        style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  // Mini FAB
                  FloatingActionButton.small(
                    heroTag: 'fab_action_$index',
                    onPressed: () {
                      _toggle();
                      action.onPressed();
                    },
                    backgroundColor: action.color ?? colorScheme.secondaryContainer,
                    foregroundColor: action.foregroundColor ?? colorScheme.onSecondaryContainer,
                    child: Icon(action.icon),
                  ),
                ],
              ),
            );
          }),
          // Main FAB
          AnimatedBuilder(
            animation: _expandAnimation,
            builder: (context, child) {
              return FloatingActionButton(
                heroTag: 'main_fab',
                onPressed: _toggle,
                child: Transform.rotate(
                  angle: _expandAnimation.value * math.pi / 4,
                  child: Icon(widget.icon),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// FAB seçenek bilgilerini tutan veri sınıfı.
class FabAction {
  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final Color? color;
  final Color? foregroundColor;

  const FabAction({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.color,
    this.foregroundColor,
  });
}
