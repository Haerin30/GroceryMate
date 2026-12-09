import 'package:flutter/material.dart';

/// One labeled action displayed when [SpeedDialFab] expands.
class SpeedDialAction {
  const SpeedDialAction({
    required this.key,
    required this.heroTag,
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final Key key;
  final Object heroTag;
  final String label;
  final IconData icon;
  final VoidCallback onPressed;
}

/// Material 3 expandable Floating Action Button placed in
/// [Scaffold.floatingActionButton] so [SnackBar] messages lift it cleanly
/// without overlapping.
class SpeedDialFab extends StatefulWidget {
  const SpeedDialFab({
    super.key,
    required this.isOpen,
    required this.onToggle,
    required this.onClose,
    required this.actions,
    this.fabKey = const Key('home-speed-dial-fab'),
  });

  final bool isOpen;
  final VoidCallback onToggle;
  final VoidCallback onClose;
  final List<SpeedDialAction> actions;
  final Key fabKey;

  @override
  State<SpeedDialFab> createState() => _SpeedDialFabState();
}

class _SpeedDialFabState extends State<SpeedDialFab>
    with SingleTickerProviderStateMixin {
  static const Duration _animationDuration = Duration(milliseconds: 220);

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: _animationDuration,
    value: widget.isOpen ? 1.0 : 0.0,
  );
  late final Animation<double> _expandAnimation = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _controller.duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : _animationDuration;
  }

  @override
  void didUpdateWidget(covariant SpeedDialFab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isOpen != oldWidget.isOpen) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _controller.value = widget.isOpen ? 1.0 : 0.0;
      } else if (widget.isOpen) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    }
  }

  void _triggerAction(SpeedDialAction action) {
    widget.onClose();
    action.onPressed();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _expandAnimation,
      builder: (BuildContext context, Widget? child) {
        final bool showMenu = widget.isOpen || !_controller.isDismissed;
        final double progress = _expandAnimation.value;

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            if (showMenu)
              IgnorePointer(
                ignoring: !widget.isOpen,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    for (int index = 0; index < widget.actions.length; index++)
                      _SpeedDialActionItem(
                        action: widget.actions[index],
                        progress: _itemProgress(index),
                        onTap: () => _triggerAction(widget.actions[index]),
                      ),
                  ],
                ),
              ),
            FloatingActionButton(
              key: widget.fabKey,
              heroTag: 'home-speed-dial-main-fab',
              tooltip: widget.isOpen ? 'Close quick actions' : 'Quick actions',
              onPressed: widget.onToggle,
              child: Transform.rotate(
                angle: progress * 0.7853981633974483, // 45 deg (+ -> x)
                child: const Icon(Icons.add),
              ),
            ),
          ],
        );
      },
    );
  }

  /// Staggers items from bottom (closest to main FAB) upward for a smooth
  /// slide-up reveal.
  double _itemProgress(int index) {
    final int total = widget.actions.length;
    if (total <= 1) return _expandAnimation.value;
    final int reverseIndex = (total - 1) - index;
    final double start = (reverseIndex * 0.12).clamp(0.0, 0.4);
    final double end = (start + 0.6).clamp(start + 0.1, 1.0);
    return Interval(
      start,
      end,
      curve: Curves.easeOutCubic,
    ).transform(_expandAnimation.value);
  }
}

class _SpeedDialActionItem extends StatelessWidget {
  const _SpeedDialActionItem({
    required this.action,
    required this.progress,
    required this.onTap,
  });

  final SpeedDialAction action;
  final double progress;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Opacity(
        opacity: progress.clamp(0.0, 1.0),
        child: Transform.translate(
          offset: Offset(0, (1.0 - progress) * 24),
          child: Transform.scale(
            scale: 0.82 + 0.18 * progress,
            alignment: Alignment.centerRight,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Material(
                  color: colors.surfaceContainerLowest,
                  elevation: 3,
                  shape: StadiumBorder(
                    side: BorderSide(color: colors.outlineVariant),
                  ),
                  child: InkWell(
                    customBorder: const StadiumBorder(),
                    onTap: onTap,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      child: Text(
                        action.label,
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: colors.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                FloatingActionButton.small(
                  key: action.key,
                  heroTag: action.heroTag,
                  tooltip: action.label,
                  backgroundColor: colors.primary,
                  foregroundColor: colors.onPrimary,
                  shape: const CircleBorder(),
                  onPressed: onTap,
                  child: Icon(action.icon),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
