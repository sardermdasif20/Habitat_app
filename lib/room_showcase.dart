import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/data.dart';

enum _Motion {
  cycle('Cycle effects'),
  glide('Glide'),
  reveal('Architectural reveal'),
  focus('Focus shift'),
  fold('Spatial fold');

  const _Motion(this.label);
  final String label;
}

const _stageInk = Color(0xfff6f5ea);
const _stageMuted = Color(0xffc7d3c4);
const _stageLine = Color(0xff647d6c);
const _forest = Color(0xff22372e);

class SpaceReading {
  const SpaceReading({
    required this.room,
    required this.temperature,
    required this.humidity,
    required this.comfort,
    required this.status,
  });

  final Record room;
  final double? temperature, humidity;
  final int? comfort;
  final String status;

  String get id => s(room, 'id');
  String get title => s(room, 'title');
}

class RoomShowcase extends StatefulWidget {
  const RoomShowcase({
    super.key,
    required this.rooms,
    required this.reading,
    required this.onSelect,
    required this.onRegister,
  });

  final List<Record> rooms;
  final SpaceReading? reading;
  final ValueChanged<String> onSelect;
  final VoidCallback onRegister;

  @override
  State<RoomShowcase> createState() => _RoomShowcaseState();
}

class _RoomShowcaseState extends State<RoomShowcase>
    with SingleTickerProviderStateMixin {
  static const _effects = [
    _Motion.glide,
    _Motion.reveal,
    _Motion.focus,
    _Motion.fold,
  ];

  late final _animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 620),
    value: 1,
  );
  final _focus = FocusNode(debugLabel: 'Room slideshow');
  SpaceReading? _departing;
  _Motion _preferred = _Motion.cycle;
  _Motion _effect = _Motion.glide;
  bool _reducedMotion = false;
  bool _playing = false;
  int _changes = 0;
  int _direction = 1;
  int? _nextDirection;
  double _drag = 0;
  Timer? _timer;

  int get _index => widget.rooms.indexWhere(
    (room) => s(room, 'id') == widget.reading?.id,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reducedMotion = MediaQuery.disableAnimationsOf(context);
    if (_reducedMotion) {
      _departing = null;
      if (_animation.isAnimating) _animation.value = 1;
    }
  }

  @override
  void didUpdateWidget(covariant RoomShowcase oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.rooms.length < 2 && _playing) {
      _timer?.cancel();
      _playing = false;
    }

    final outgoing = oldWidget.reading;
    final incoming = widget.reading;
    if (outgoing?.id == incoming?.id) return;
    if (_nextDirection == null && _playing) {
      _timer?.cancel();
      _playing = false;
    }
    if (outgoing == null || incoming == null || _reducedMotion) {
      _departing = null;
      _nextDirection = null;
      _animation.value = 1;
      return;
    }

    final previousIndex = oldWidget.rooms.indexWhere(
      (room) => s(room, 'id') == outgoing.id,
    );
    _direction = _nextDirection ?? (_index < previousIndex ? -1 : 1);
    _nextDirection = null;
    _effect = _preferred == _Motion.cycle
        ? _effects[_changes % _effects.length]
        : _preferred;
    _changes++;
    _departing = outgoing;
    _animation.forward(from: 0);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _focus.dispose();
    _animation.dispose();
    super.dispose();
  }

  void _step(int direction, {bool automatic = false}) {
    if (widget.rooms.length < 2) return;
    if (!automatic && _playing) _togglePlayback();
    final next = (_index + direction) % widget.rooms.length;
    _nextDirection = direction;
    widget.onSelect(s(widget.rooms[next], 'id'));
    if (!automatic) unawaited(HapticFeedback.selectionClick());
  }

  void _togglePlayback() {
    _timer?.cancel();
    setState(() => _playing = !_playing);
    if (_playing) {
      _timer = Timer.periodic(
        const Duration(seconds: 7),
        (_) => _step(1, automatic: true),
      );
    }
  }

  void _finishSwipe(DragEndDetails details) {
    final speed = details.primaryVelocity ?? 0;
    if (_drag.abs() < 42 && speed.abs() < 320) return;
    final signedMovement = _drag.abs() >= 42 ? _drag : speed;
    _step(signedMovement < 0 ? 1 : -1);
  }

  @override
  Widget build(BuildContext context) {
    final reading = widget.reading;
    final multiple = widget.rooms.length > 1;
    final colors = Theme.of(context).colorScheme;
    final prior = _departing;
    final outgoingFrame = prior == null
        ? null
        : ExcludeSemantics(child: _RoomFrame(reading: prior, frozen: true));

    if (reading == null) {
      return Material(
        color: _forest,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(26),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Your room slideshow starts here',
                style: TextStyle(
                  color: _stageInk,
                  fontSize: 24,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Register a room to organize its sensors and readings.',
                style: TextStyle(color: _stageMuted),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: widget.onRegister,
                child: const Text('Open room registry'),
              ),
            ],
          ),
        ),
      );
    }

    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: 'Room slideshow',
      child: CallbackShortcuts(
        bindings: multiple
            ? {
                const SingleActivator(LogicalKeyboardKey.arrowLeft):
                    () => _step(-1),
                const SingleActivator(LogicalKeyboardKey.arrowRight):
                    () => _step(1),
              }
            : const {},
        child: Focus(
          focusNode: _focus,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: colors.surface,
              border: Border.all(color: colors.outlineVariant),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(13),
                  ),
                  child: AnimatedContainer(
                    color: _stageColor(reading.temperature),
                    duration: _reducedMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 570),
                    curve: Curves.easeInOut,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: multiple ? _focus.requestFocus : null,
                      onHorizontalDragStart: multiple
                          ? (_) => _drag = 0
                          : null,
                      onHorizontalDragUpdate: multiple
                          ? (details) => _drag += details.delta.dx
                          : null,
                      onHorizontalDragEnd: multiple ? _finishSwipe : null,
                      child: AnimatedBuilder(
                        animation: _animation,
                        child: _RoomFrame(
                          key: ValueKey(reading.id),
                          reading: reading,
                        ),
                        builder: (context, current) {
                          if (outgoingFrame == null || _animation.isCompleted) {
                            return current!;
                          }
                          return Stack(
                            alignment: AlignmentDirectional.topStart,
                            children: [
                              _transition(outgoingFrame, incoming: false),
                              _transition(current!, incoming: true),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    runAlignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 14,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (multiple)
                            IconButton(
                              tooltip: 'Previous room',
                              onPressed: () => _step(-1),
                              icon: const Icon(Icons.arrow_back_rounded),
                            ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: Text(
                              'Room ${_index + 1} of ${widget.rooms.length}',
                              style: TextStyle(
                                color: colors.onSurface,
                                fontWeight: FontWeight.w600,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                          if (multiple)
                            IconButton(
                              tooltip: 'Next room',
                              onPressed: () => _step(1),
                              icon: const Icon(Icons.arrow_forward_rounded),
                            ),
                        ],
                      ),
                      if (multiple)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: _playing
                                  ? 'Pause slideshow'
                                  : 'Play slideshow',
                              onPressed: _togglePlayback,
                              icon: Icon(
                                _playing
                                    ? Icons.pause_rounded
                                    : Icons.play_arrow_rounded,
                              ),
                            ),
                            PopupMenuButton<_Motion>(
                              tooltip: 'Slide transition',
                              enabled: !_reducedMotion,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 12,
                                ),
                                child: Text(
                                  _reducedMotion ? 'Reduced motion' : 'Transitions',
                                ),
                              ),
                              onSelected: (motion) =>
                                  setState(() => _preferred = motion),
                              itemBuilder: (context) => [
                                for (final motion in _Motion.values)
                                  CheckedPopupMenuItem(
                                    value: motion,
                                    checked: _preferred == motion,
                                    child: Text(motion.label),
                                  ),
                              ],
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _transition(Widget child, {required bool incoming}) {
    final progress = Curves.easeInOutCubic.transform(_animation.value);
    final remaining = 1 - progress;
    final direction = Directionality.of(context) == TextDirection.ltr
        ? _direction
        : -_direction;
    final visible = incoming ? progress : remaining;
    final travel = incoming ? remaining : -progress;

    return switch (_effect) {
      _Motion.reveal => incoming
          ? ClipRect(
              clipper: _RoomReveal(progress, direction),
              child: ColoredBox(
                color: _stageColor(widget.reading?.temperature),
                child: child,
              ),
            )
          : child,
      _Motion.focus => Opacity(
          opacity: visible,
          child: Transform.scale(
            scale: incoming ? 1 + .09 * remaining : 1 - .06 * progress,
            child: child,
          ),
        ),
      _Motion.fold => Opacity(
          opacity: visible,
          child: Transform(
            alignment: direction > 0
                ? Alignment.centerLeft
                : Alignment.centerRight,
            transform: Matrix4.identity()
              ..setEntry(3, 2, .001)
              ..rotateY(direction * travel * .32),
            child: FractionalTranslation(
              translation: Offset(direction * travel * .12, 0),
              child: child,
            ),
          ),
        ),
      _Motion.glide || _Motion.cycle => Opacity(
          opacity: visible,
          child: FractionalTranslation(
            translation: Offset(direction * travel * (incoming ? .24 : .13), 0),
            child: child,
          ),
        ),
    };
  }
}

Color _stageColor(double? temperature) {
  if (temperature == null) return _forest;
  if (temperature >= 25) return const Color(0xff483a30);
  if (temperature < 19) return const Color(0xff24393c);
  return _forest;
}

class _RoomReveal extends CustomClipper<Rect> {
  const _RoomReveal(this.progress, this.direction);
  final double progress;
  final int direction;

  @override
  Rect getClip(Size size) {
    final width = size.width * progress;
    return Rect.fromLTWH(
      direction > 0 ? size.width - width : 0,
      0,
      width,
      size.height,
    );
  }

  @override
  bool shouldReclip(covariant _RoomReveal oldClipper) =>
      oldClipper.progress != progress || oldClipper.direction != direction;
}

class _RoomFrame extends StatelessWidget {
  const _RoomFrame({super.key, required this.reading, this.frozen = false});
  final SpaceReading reading;
  final bool frozen;

  @override
  Widget build(BuildContext context) {
    final reduced = frozen || MediaQuery.disableAnimationsOf(context);
    final temperature = reading.temperature;
    final humidity = reading.humidity;
    final comfort = reading.comfort;
    final information = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (s(reading.room, 'floor').isNotEmpty)
          Text(
            s(reading.room, 'floor'),
            style: const TextStyle(
              color: _stageMuted,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        const SizedBox(height: 5),
        Text(
          reading.title,
          style: const TextStyle(
            color: _stageInk,
            fontSize: 34,
            height: 1.05,
            letterSpacing: -1.3,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 18),
        if (temperature == null)
          const Text(
            'No temperature reading',
            style: TextStyle(color: _stageInk, fontSize: 19),
          )
        else
          TweenAnimationBuilder<double>(
            tween: Tween(begin: temperature, end: temperature),
            duration: reduced
                ? Duration.zero
                : const Duration(milliseconds: 560),
            curve: Curves.easeOutCubic,
            builder: (context, value, _) => FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                '${value.toStringAsFixed(1)}°C',
                style: const TextStyle(
                  color: _stageInk,
                  fontSize: 56,
                  height: 1,
                  fontWeight: FontWeight.w400,
                  letterSpacing: -2.7,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
        const SizedBox(height: 13),
        if (humidity != null || comfort != null)
          Wrap(
            spacing: 22,
            runSpacing: 8,
            children: [
              if (humidity != null)
                _RoomMeasure('Humidity', '${humidity.toStringAsFixed(0)}%'),
              if (comfort != null) _RoomMeasure('Comfort', '$comfort / 100'),
            ],
          ),
        const SizedBox(height: 15),
        Text(
          reading.status,
          style: const TextStyle(color: _stageMuted, fontSize: 12),
        ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 630;
        final diagram = SizedBox(
          height: wide ? 237 : 172,
          width: double.infinity,
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _RoomDrawing(_roomKind(reading.room)),
            ),
          ),
        );
        return Padding(
          padding: wide
              ? const EdgeInsets.fromLTRB(34, 24, 24, 24)
              : const EdgeInsets.fromLTRB(20, 22, 20, 13),
          child: wide
              ? Row(
                  children: [
                    Expanded(flex: 5, child: information),
                    const SizedBox(width: 20),
                    Expanded(flex: 6, child: diagram),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [information, const SizedBox(height: 8), diagram],
                ),
        );
      },
    );
  }
}

class _RoomMeasure extends StatelessWidget {
  const _RoomMeasure(this.label, this.value);
  final String label, value;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        value,
        style: const TextStyle(
          color: _stageInk,
          fontSize: 19,
          fontWeight: FontWeight.w600,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      ),
      Text(label, style: const TextStyle(color: _stageMuted, fontSize: 12)),
    ],
  );
}

enum _RoomKind { living, kitchen, work, bed, other }

_RoomKind _roomKind(Record room) {
  final id = s(room, 'id');
  final name = s(room, 'title').toLowerCase();
  if (id == 'living' || name.contains('living')) return _RoomKind.living;
  if (id == 'kitchen' || name.contains('kitchen')) return _RoomKind.kitchen;
  if (id == 'bed' || name.contains('bed')) return _RoomKind.bed;
  if (id == 'work' || name.contains('studio') || name.contains('office')) {
    return _RoomKind.work;
  }
  return _RoomKind.other;
}

class _RoomDrawing extends CustomPainter {
  const _RoomDrawing(this.kind);
  final _RoomKind kind;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final scale = math.min(size.width / 345, size.height / 217);
    canvas.save();
    canvas.translate(
      (size.width - 345 * scale) / 2,
      (size.height - 217 * scale) / 2,
    );
    canvas.scale(scale);

    Offset point(double x, double y, [double z = 0]) =>
        Offset(144 + (x - y) * .93, 62 + (x + y) * .48 - z);

    void line(Offset a, Offset b, Color color, [double width = 1]) {
      canvas.drawLine(
        a,
        b,
        Paint()
          ..color = color
          ..strokeWidth = width,
      );
    }

    void face(List<Offset> corners, Color fill, Color outline) {
      final path = Path()..addPolygon(corners, true);
      canvas.drawPath(path, Paint()..color = fill);
      canvas.drawPath(
        path,
        Paint()
          ..color = outline
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1
          ..strokeJoin = StrokeJoin.round,
      );
    }

    const outline = Color(0xffa4b7a3);
    const furniture = Color(0xff849986);
    const light = Color(0xffaab9a0);
    const clay = Color(0xffc68769);
    const wall = Color(0xff3d5347);

    void box(
      double x,
      double y,
      double z,
      double width,
      double depth,
      double height,
      Color top,
    ) {
      final a = x + width;
      final b = y + depth;
      final cap = z + height;
      face([
        point(x, b, z), point(a, b, z), point(a, b, cap), point(x, b, cap),
      ], Color.lerp(top, Colors.black, .30)!, outline);
      face([
        point(a, y, z), point(a, b, z), point(a, b, cap), point(a, y, cap),
      ], Color.lerp(top, Colors.black, .44)!, outline);
      face([
        point(x, y, cap), point(a, y, cap), point(a, b, cap), point(x, b, cap),
      ], top, outline);
    }

    for (var x = 18.0; x < 340; x += 16) {
      line(Offset(x, 12), Offset(x, 201), _stageLine.withValues(alpha: .28));
    }
    for (var y = 12.0; y <= 201; y += 16) {
      line(Offset(18, y), Offset(338, y), _stageLine.withValues(alpha: .28));
    }

    face([
      point(0, 0), point(174, 0), point(174, 124), point(0, 124),
    ], const Color(0xff506659), outline);
    for (var x = 18.0; x < 174; x += 18) {
      line(point(x, 0), point(x, 124), _stageLine);
    }
    for (var y = 18.0; y < 124; y += 18) {
      line(point(0, y), point(174, y), _stageLine);
    }

    face([
      point(0, 0), point(174, 0), point(174, 0, 46), point(0, 0, 46),
    ], wall, outline);
    face([
      point(0, 0), point(0, 124), point(0, 124, 46), point(0, 0, 46),
    ], const Color(0xff34483e), outline);

    face([
      point(57, 0, 13), point(117, 0, 13), point(117, 0, 37), point(57, 0, 37),
    ], const Color(0xff607f75), outline);
    line(point(87, 0, 13), point(87, 0, 37), outline);
    line(point(57, 0, 25), point(117, 0, 25), outline);

    switch (kind) {
      case _RoomKind.living:
        box(26, 22, 0, 78, 35, 10, furniture);
        box(26, 22, 10, 78, 8, 15, furniture);
        box(26, 30, 10, 8, 27, 8, furniture);
        box(96, 30, 10, 8, 27, 8, furniture);
        box(59, 73, 0, 49, 25, 9, clay);
        box(129, 25, 0, 17, 17, 24, wall);
      case _RoomKind.kitchen:
        box(19, 14, 0, 135, 23, 24, furniture);
        box(22, 15, 24, 30, 20, 2, clay);
        box(95, 17, 24, 27, 15, 1, wall);
        box(56, 71, 0, 65, 26, 23, light);
        box(67, 104, 0, 17, 14, 12, clay);
        box(95, 104, 0, 17, 14, 12, clay);
      case _RoomKind.work:
        box(32, 19, 0, 85, 24, 21, clay);
        box(58, 24, 21, 39, 3, 18, wall);
        box(62, 60, 0, 27, 24, 11, furniture);
        box(62, 76, 11, 27, 7, 12, furniture);
        box(137, 35, 0, 22, 40, 26, light);
      case _RoomKind.bed:
        box(49, 26, 0, 78, 69, 11, wall);
        box(49, 24, 11, 78, 5, 17, furniture);
        box(51, 30, 11, 74, 63, 6, light);
        box(55, 33, 17, 30, 17, 4, furniture);
        box(91, 33, 17, 29, 17, 4, furniture);
        box(51, 59, 17, 74, 34, 2, clay);
        box(19, 28, 0, 21, 20, 14, furniture);
      case _RoomKind.other:
        face([
          point(37, 35), point(129, 35), point(129, 94), point(37, 94),
        ], wall, outline);
        box(25, 17, 0, 43, 19, 17, furniture);
        box(128, 22, 0, 24, 22, 12, clay);
    }

    line(point(0, 124), point(174, 124), outline, 1.3);
    line(point(174, 0), point(174, 124), outline, 1.3);
    final sensor = point(13, 69, 39);
    canvas.drawCircle(sensor, 8, Paint()..color = clay.withValues(alpha: .23));
    canvas.drawCircle(sensor, 3.2, Paint()..color = clay);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _RoomDrawing oldDelegate) =>
      oldDelegate.kind != kind;
}
