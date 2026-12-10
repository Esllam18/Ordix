import 'package:flutter/material.dart';

class OrdixMark extends StatelessWidget {
  const OrdixMark({super.key, this.size = 40, this.inverse = false});
  final double size;
  final bool inverse;

  @override
  Widget build(BuildContext context) {
    final lightMark = inverse || Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      label: 'ORDIX',
      image: true,
      child: CustomPaint(
        size: Size.square(size),
        painter: _MarkPainter(
          lightMark ? const Color(0xFFD0E87A) : const Color(0xFF252B27),
          lightMark ? const Color(0xFF181C1A) : const Color(0xFFD0E87A),
        ),
      ),
    );
  }
}

class OrdixWordmark extends StatelessWidget {
  const OrdixWordmark({super.key, this.size = 32});
  final double size;

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.ltr,
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      OrdixMark(size: size),
      const SizedBox(width: 8),
      Text('ordix.', style: Theme.of(context).textTheme.titleLarge?.copyWith(
        fontWeight: FontWeight.w800, letterSpacing: -1,
      )),
    ]),
  );
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter(this.background, this.foreground);
  final Color background;
  final Color foreground;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 64, size.height / 64);
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(3, 3, 58, 58), const Radius.circular(6)),
      Paint()..color = background,
    );
    final path = Path()
      ..moveTo(17, 18)..lineTo(46, 18)..lineTo(46, 26)
      ..lineTo(25, 26)..lineTo(25, 46)..lineTo(17, 46)..close()
      ..moveTo(30, 31)..lineTo(47, 31)..lineTo(47, 46)
      ..lineTo(39, 46)..lineTo(39, 39)..lineTo(30, 39)..close();
    canvas.drawPath(path, Paint()..color = foreground);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MarkPainter oldDelegate) =>
      oldDelegate.background != background || oldDelegate.foreground != foreground;
}

class SignalBlueprint extends StatelessWidget {
  const SignalBlueprint({super.key});
  @override
  Widget build(BuildContext context) => const CustomPaint(painter: _BlueprintPainter());
}

class _BlueprintPainter extends CustomPainter {
  const _BlueprintPainter();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 320, size.height / 160);
    final grid = Paint()..color = const Color(0xFF414A3D)..strokeWidth = 1;
    for (var x = 0.0; x <= 320; x += 20) {
      canvas.drawLine(Offset(x, 0), Offset(x, 160), grid);
    }
    for (var y = 0.0; y <= 160; y += 20) {
      canvas.drawLine(Offset(0, y), Offset(320, y), grid);
    }
    final outline = Paint()..color = const Color(0xFFD0E87A)..style = PaintingStyle.stroke..strokeWidth = 1.5;
    canvas.drawRect(const Rect.fromLTWH(20, 20, 180, 120), outline);
    canvas.drawRect(const Rect.fromLTWH(220, 20, 80, 60), outline);
    canvas.drawRect(const Rect.fromLTWH(220, 100, 80, 40), outline);
    canvas.drawLine(const Offset(20, 80), const Offset(200, 80), outline);
    canvas.drawLine(const Offset(100, 20), const Offset(100, 140), outline);
    final fill = Paint()..color = const Color(0xFFD0E87A);
    canvas.drawRect(const Rect.fromLTWH(20, 20, 80, 60), fill);
    canvas.drawRect(const Rect.fromLTWH(220, 100, 80, 40), fill);
    canvas.restore();
  }
  @override
  bool shouldRepaint(covariant _BlueprintPainter oldDelegate) => false;
}
