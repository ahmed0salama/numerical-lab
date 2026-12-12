import 'dart:math' as math;
import 'package:flutter/material.dart';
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
      padding: const EdgeInsets.all(24),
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

class Results extends StatelessWidget {
  const Results(this.solution, {super.key});
  final Solution solution;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final s = solution;
    return Column(children: [
      Card18(
        child: Column(children: [
          SelectableText(s.answer, textAlign: TextAlign.center, style: body(t.ink, size: 28, weight: FontWeight.w600)),
          if (s.warning != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('⚠ ${s.warning}', textAlign: TextAlign.center, style: body(t.error, size: 14)),
            ),
        ]),
      ),
      if (s.plot != null)
        Card18(
          title: 'Graph',
          child: SizedBox(height: 260, child: CustomPaint(painter: _PlotPainter(s.plot!, t))),
        ),
      Card18(
        title: 'Worked steps',
        child: SelectionArea(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final step in s.steps)
              Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(step, style: body(t.ink))),
          ]),
        ),
      ),
      Card18(
        title: 'Table',
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            columns: [for (final h in s.headers) DataColumn(label: Text(h, style: body(t.secondary, size: 14)))],
            rows: [
              for (final r in s.rows) DataRow(cells: [for (final c in r) DataCell(Text(c, style: body(t.ink, size: 14)))])
            ],
          ),
        ),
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
