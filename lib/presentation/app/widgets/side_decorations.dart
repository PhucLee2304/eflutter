import 'package:eflutter/generated/assets.gen.dart';
import 'package:flutter/material.dart';

/// Linh vật trang trí ở hai khoảng trắng bên cạnh nội dung (web rộng).
///
/// Nằm đè lên trên trang nhưng bỏ qua thao tác chuột. Chỉ hiện khi khoảng trắng
/// mỗi bên đủ rộng so với trang có nội dung rộng nhất (Users/Statistics: 1368px),
/// nên không bao giờ che nội dung ở bất kỳ trang nào.
class SideDecorations extends StatelessWidget {
  const SideDecorations({super.key});

  static const _maxContentWidth = 1368.0;
  static const _minGutter = 160.0;
  static const _size = 150.0;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final gutter = (constraints.maxWidth - _maxContentWidth) / 2;
          if (gutter < _minGutter) return const SizedBox.shrink();
          const inset = 8.0;
          final height = constraints.maxHeight;
          // Cá voi nằm giữa phần thứ 2/5 theo chiều cao (tính cả bong bóng).
          final whaleTop = height / 5 + (height / 5 - _size * 0.9 - 44) / 2;
          return Stack(
            children: [
              Positioned(
                left: inset,
                bottom: 4,
                width: _size,
                child: _Mascot(
                  text: "Let's learn! 📚",
                  child: Assets.images.decoElephant.svg(width: _size),
                ),
              ),
              Positioned(
                right: inset,
                top: whaleTop,
                width: _size,
                child: _Mascot(
                  text: 'Dive deeper! 🌊',
                  child: Assets.images.decoWhale.svg(width: _size),
                ),
              ),
              Positioned(
                right: inset,
                bottom: 4,
                width: _size,
                child: _Mascot(
                  text: 'Keep going! 💪',
                  child: Assets.images.logoSvg.svg(width: _size),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Mascot extends StatelessWidget {
  const _Mascot({required this.text, required this.child});

  final String text;
  final Widget child;

  static const _ink = Color(0xFF0F2A3D);

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: _ink, width: 2),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: _ink,
            ),
          ),
        ),
        CustomPaint(size: const Size(14, 8), painter: _TailPainter()),
        const SizedBox(height: 2),
        child,
      ],
    );
  }
}

class _TailPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, -2)
      ..lineTo(size.width / 2, size.height)
      ..lineTo(size.width, -2);
    canvas
      ..drawPath(path..close(), Paint()..color = Colors.white)
      ..drawPath(
        Path()
          ..moveTo(0, 0)
          ..lineTo(size.width / 2, size.height)
          ..lineTo(size.width, 0),
        Paint()
          ..color = _Mascot._ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round,
      );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
