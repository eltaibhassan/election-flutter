import 'dart:math' as math;

import 'package:election/utils/constants/stage.dart';
import 'package:material_ui/material_ui.dart';

/// One shared clock drives the canvas and rank badges without rebuilding rows.
class FinalResultsEffects extends StatefulWidget {
  const FinalResultsEffects({
    super.key,
    required this.stageName,
    required this.ready,
    required this.child,
  });

  final String? stageName;
  final bool ready;
  final Widget child;

  static Animation<double>? animationOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_EffectsScope>()?.animation;

  @override
  State<FinalResultsEffects> createState() => _FinalResultsEffectsState();
}

class _FinalResultsEffectsState extends State<FinalResultsEffects>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _clock;
  AppLifecycleState? _lifecycle;
  bool _reduceMotion = true;
  bool _tickerEnabled = false;

  bool get _enabled =>
      widget.stageName == Stages.publicationFinalResults &&
      widget.ready &&
      !_reduceMotion &&
      _tickerEnabled &&
      (_lifecycle == null || _lifecycle == AppLifecycleState.resumed);

  @override
  void initState() {
    super.initState();
    _clock = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    );
    _lifecycle = WidgetsBinding.instance.lifecycleState;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    _tickerEnabled = TickerMode.valuesOf(context).enabled;
    _syncClock();
  }

  @override
  void didUpdateWidget(covariant FinalResultsEffects oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncClock();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _lifecycle = state;
    _syncClock();
    if (mounted) setState(() {});
  }

  void _syncClock() {
    if (_enabled) {
      if (!_clock.isAnimating) _clock.repeat();
    } else {
      _clock.stop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _EffectsScope(
    animation: _enabled ? _clock : null,
    child: Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (_enabled)
          Positioned.fill(
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: RepaintBoundary(
                  child: CustomPaint(
                    key: const ValueKey('final-results-fireworks'),
                    painter: _FireworksPainter(
                      animation: _clock,
                      primary: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class _EffectsScope extends InheritedWidget {
  const _EffectsScope({required this.animation, required super.child});

  final Animation<double>? animation;

  @override
  bool updateShouldNotify(_EffectsScope oldWidget) =>
      animation != oldWidget.animation;
}

/// The server's rank remains unchanged; this decorates only the final stage.
class FinalResultRankGlow extends StatelessWidget {
  const FinalResultRankGlow({
    super.key,
    required this.rank,
    required this.child,
  });

  final int rank;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final clock = FinalResultsEffects.animationOf(context);
    final color = switch (rank) {
      1 => const Color(0xFFC49A3C),
      2 => const Color(0xFF8998AA),
      3 => const Color(0xFFB47A50),
      _ => null,
    };
    if (clock == null || color == null) return child;
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: clock,
        child: child,
        builder: (context, badge) {
          final strength = (math.sin(clock.value * math.pi * 2) + 1) / 2;
          return DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: 0.12 + strength * 0.18),
                  blurRadius: 8 + strength * 10,
                  spreadRadius: strength * 2,
                ),
              ],
            ),
            child: badge,
          );
        },
      ),
    );
  }
}

class _FireworksPainter extends CustomPainter {
  _FireworksPainter({required this.animation, required this.primary})
    : super(repaint: animation);

  final Animation<double> animation;
  final Color primary;
  final _ink = Paint()..isAntiAlias = true;

  // Fixed reusable particles prevent the continuous animation growing in memory.
  static final _confetti = List.generate(64, (index) {
    final random = math.Random(index * 31 + 7);
    return (
      right: index.isOdd,
      delay: 0.4 + random.nextDouble() * 0.6,
      speed: 85 + random.nextDouble() * 150,
      lift: -100 + random.nextDouble() * 90,
      rotation: random.nextDouble() * math.pi,
      spin: random.nextDouble() * 5 - 2.5,
      size: 3 + random.nextDouble() * 3,
      color: index % 4,
    );
  });
  static final _bursts = List.generate(5, (index) {
    final random = math.Random(index * 43 + 11);
    return (
      x: 0.18 + random.nextDouble() * 0.64,
      y: 0.06 + random.nextDouble() * 0.2,
      delay: 0.65 + index * 0.46,
      green: index.isOdd,
    );
  });
  static final _sparkles = List.generate(12, (index) {
    final random = math.Random(index * 19 + 3);
    return (
      x: 0.08 + random.nextDouble() * 0.84,
      y: 0.04 + random.nextDouble() * 0.32,
      phase: random.nextDouble() * math.pi,
      green: index.isOdd,
    );
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    const gold = Color(0xFFC9A646);
    const green = Color(0xFF249B74);
    final colors = [gold, green, const Color(0xFFABB9CA), primary];
    final elapsed = animation.value * 4;
    final scale = math.min(size.width / 420, 1.0);
    for (final particle in _confetti) {
      final age = elapsed - particle.delay;
      if (age < 0) continue;
      final direction = particle.right ? -1 : 1;
      final x =
          (particle.right ? size.width - 8 : 8.0) +
          direction * (particle.speed * age - 10 * age * age) * scale;
      final y = 5.0 + particle.lift * age + 85 * age * age;
      final opacity = ((4 - elapsed) / 1.2).clamp(0.0, 0.65).toDouble();
      _ink
        ..style = PaintingStyle.fill
        ..color = colors[particle.color].withValues(alpha: opacity);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(particle.rotation + age * particle.spin);
      canvas.drawRect(
        Rect.fromCenter(
          center: Offset.zero,
          width: particle.size,
          height: particle.size * 1.7,
        ),
        _ink,
      );
      canvas.restore();
    }
    for (final burst in _bursts) {
      final age = (elapsed - burst.delay) / 0.8;
      if (age < 0 || age > 1) continue;
      _ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = (burst.green ? green : gold).withValues(
          alpha: 0.65 * (1 - age) * (1 - age),
        );
      final radius = (8 + 65 * (1 - (1 - age) * (1 - age))) * scale;
      for (var index = 0; index < 14; index++) {
        final angle = index * math.pi * 2 / 14;
        final center = Offset(
          burst.x * size.width + math.cos(angle) * radius,
          burst.y * size.height + math.sin(angle) * radius + age * age * 16,
        );
        canvas.drawLine(
          center,
          center + Offset(math.cos(angle) * 5, math.sin(angle) * 5),
          _ink,
        );
      }
    }
    for (final sparkle in _sparkles) {
      final opacity =
          math.max(0.0, math.sin(elapsed * 1.4 + sparkle.phase)) * 0.28;
      _ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = (sparkle.green ? green : gold).withValues(alpha: opacity);
      final center = Offset(sparkle.x * size.width, sparkle.y * size.height);
      canvas.drawLine(
        center - const Offset(3, 0),
        center + const Offset(3, 0),
        _ink,
      );
      canvas.drawLine(
        center - const Offset(0, 3),
        center + const Offset(0, 3),
        _ink,
      );
    }
  }

  @override
  bool shouldRepaint(_FireworksPainter oldDelegate) =>
      oldDelegate.animation != animation || oldDelegate.primary != primary;
}
