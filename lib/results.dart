import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'methods.dart';
import 'theme.dart';

class Card18 extends StatelessWidget {
  const Card18({super.key, this.title, required this.child});
  final String? title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: EdgeInsets.all(MediaQuery.sizeOf(context).width <= 734 ? 16 : 24),
      decoration: BoxDecoration(color: t.card, borderRadius: BorderRadius.circular(18)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (title != null) ...[
          Text(title!, style: body(t.ink, size: 21, weight: FontWeight.w600)),
          const SizedBox(height: 12),
        ],
        child,
      ]),
    );
  }
}

/// A TeX line that scrolls sideways instead of overflowing.
class TexLine extends StatelessWidget {
  const TexLine(this.tex, {super.key, this.size = 17, this.boxed = false, this.mark = false});
  final String tex;
  final double size;
  final bool boxed, mark;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    Widget view = Math.tex(tex,
        mathStyle: MathStyle.display,
        textStyle: TextStyle(fontSize: size, color: t.ink),
        onErrorFallback: (_) => Text(tex, style: body(t.ink, size: size)));
    if (boxed || mark) {
      view = Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: mark ? Tokens.accent.withAlpha(30) : null,
          borderRadius: BorderRadius.circular(8),
          border: boxed ? Border.all(color: Tokens.accent, width: 1.5) : null,
        ),
        child: view,
      );
    }
    return SingleChildScrollView(scrollDirection: Axis.horizontal, child: view);
  }
}

class Results extends StatelessWidget {
  const Results(this.solution, {super.key});
  final Solution solution;

  Widget _block(Block block, Tokens t) {
    switch (block) {
      case Heading():
        return Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 4),
          child: Text(block.text, style: body(t.ink, weight: FontWeight.w600)),
        );
      case Note():
        return Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Text(block.text, style: body(t.ink)));
      case Eq():
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Center(child: TexLine(block.tex, boxed: block.boxed, mark: block.mark)),
        );
      case Tbl():
        return Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Center(child: _table(block, t)));
    }
  }

  Widget _table(Tbl table, Tokens t) {
    Widget cell(Cell c) {
      final color = c.sign < 0 ? const Color(0xFFFFF200) : const Color(0xFFFF4DFF);
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          // flutter_math under-reports its width (e.g. around =), so let it shrink a hair
          // instead of throwing an overflow.
          FittedBox(fit: BoxFit.scaleDown, child: Math.tex(c.tex, textStyle: TextStyle(fontSize: 14, color: t.ink))),
          if (c.sign != 0)
            Container(
              color: color,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(c.sign < 0 ? '(−ve)' : '(+ve)', style: body(Colors.black, size: 12)),
            ),
        ]),
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Table(
        defaultColumnWidth: const IntrinsicColumnWidth(),
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        border: TableBorder.all(color: t.hairline),
        children: [
          TableRow(children: [for (final h in table.headers) cell(Cell(h))]),
          for (final r in table.rows) TableRow(children: [for (final c in r) cell(c)]),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final s = solution;
    return Column(children: [
      Card18(
        child: Column(children: [
          Center(child: TexLine(s.answer, size: 22)),
          if (s.warning != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('⚠ ${s.warning}', textAlign: TextAlign.center, style: body(t.error, size: 14)),
            ),
        ]),
      ),
      Card18(
        title: 'Solution',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final block in s.blocks) _block(block, t),
        ]),
      ),
      if (s.plot != null)
        Card18(
          title: 'Graph',
          child: SizedBox(height: 260, child: CustomPaint(painter: _PlotPainter(s.plot!, t))),
        ),
    ]);
  }
}

class _PlotPainter extends CustomPainter {
  _PlotPainter(this.plot, this.t);
  final Plot plot;
  final Tokens t;

  @override
  void paint(Canvas canvas, Size size) {
    var lo = plot.xMin, hi = plot.xMax;
    if (hi - lo < 1e-9) {
      lo -= 1;
      hi += 1;
    }
    const samples = 300;
    final xs = [for (var i = 0; i <= samples; i++) lo + (hi - lo) * i / samples];
    final ys = [for (final x in xs) plot.f(x)];
    final finite = [...ys, for (final p in plot.points) p.$2].where((v) => v.isFinite && v.abs() < 1e9);
    if (finite.isEmpty) return;
    var bottom = math.min(0.0, finite.reduce(math.min)), top = math.max(0.0, finite.reduce(math.max));
    if (top - bottom < 1e-9) top = bottom + 1;
    final pad = (top - bottom) * 0.08;
    bottom -= pad;
    top += pad;

    Offset at(double x, double y) => Offset(
        (x - lo) / (hi - lo) * size.width, size.height - (y - bottom) / (top - bottom) * size.height);

    canvas.clipRect(Offset.zero & size);
    final axis = Paint()
      ..color = t.hairline
      ..strokeWidth = 1;
    canvas.drawLine(at(lo, 0), at(hi, 0), axis);
    if (lo < 0 && hi > 0) canvas.drawLine(at(0, bottom), at(0, top), axis);

    final curve = Path(), area = Path();
    var drawing = false;
    for (var i = 0; i <= samples; i++) {
      if (!ys[i].isFinite) {
        drawing = false;
        continue;
      }
      final p = at(xs[i], ys[i]);
      drawing ? curve.lineTo(p.dx, p.dy) : curve.moveTo(p.dx, p.dy);
      drawing = true;
    }
    if (plot.shade && ys.every((y) => y.isFinite)) {
      area.moveTo(at(lo, 0).dx, at(lo, 0).dy);
      for (var i = 0; i <= samples; i++) {
        area.lineTo(at(xs[i], ys[i]).dx, at(xs[i], ys[i]).dy);
      }
      area.lineTo(at(hi, 0).dx, at(hi, 0).dy);
      canvas.drawPath(area..close(), Paint()..color = Tokens.accent.withAlpha(35));
    }
    canvas.drawPath(
        curve,
        Paint()
          ..color = Tokens.accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2);
    for (final p in plot.points) {
      canvas.drawCircle(at(p.$1, p.$2), 4, Paint()..color = t.ink);
    }

    void label(String s, Alignment a) {
      final tp = TextPainter(
          text: TextSpan(text: s, style: body(t.secondary, size: 12)), textDirection: TextDirection.ltr)
        ..layout();
      tp.paint(canvas, a.inscribe(tp.size, Offset.zero & size).topLeft);
    }

    label(fmt(lo), Alignment.bottomLeft);
    label(fmt(hi), Alignment.bottomRight);
    label(fmt(top), Alignment.topLeft);
  }

  @override
  bool shouldRepaint(_PlotPainter old) => old.plot != plot || old.t != t;
}
