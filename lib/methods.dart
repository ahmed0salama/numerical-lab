import 'dart:math' as math;
import 'expression.dart';

// ---------- Template layout: what the math block looks like ----------

sealed class TNode {
  const TNode();
}

class TText extends TNode {
  const TText(this.text);
  final String text;
}

class TSlot extends TNode {
  const TSlot(this.key, this.hint, {this.math = false});
  final String key, hint;
  final bool math; // typeset as an expression when not being edited
}

class TRow extends TNode {
  const TRow(this.children);
  final List<TNode> children;
}

class TIntegral extends TNode {
  const TIntegral();
}

class TPoints extends TNode {
  const TPoints();
}

// ---------- Input and output ----------

class MathError implements Exception {
  MathError(this.message);
  final String message;
  @override
  String toString() => message;
}

class Inputs {
  Inputs(this.values, this.points);
  final Map<String, String> values;
  final List<List<String>> points; // [x, y] as typed

  String _raw(String key) => (values[key] ?? '').trim();

  Expr expr(String key, String label, {bool y = false}) {
    if (_raw(key).isEmpty) throw MathError('Fill in $label.');
    try {
      final parsed = parseExpr(_raw(key));
      if (parsed.usesY && !y) throw MathError('$label can only use x.');
      return parsed;
    } on FormatException catch (e) {
      throw MathError('$label: ${e.message}.');
    }
  }

  double number(String key, String label) => parseNumber(_raw(key), label);

  int integer(String key, String label, int min, int max) {
    final v = number(key, label);
    if (v != v.roundToDouble() || v < min || v > max) {
      throw MathError('$label must be a whole number from $min to $max.');
    }
    return v.toInt();
  }

  List<(double, double)> data(int min, int max) {
    if (points.length < min || points.length > max) {
      throw MathError('Enter from $min to $max data points.');
    }
    return [
      for (var i = 0; i < points.length; i++)
        (parseNumber(points[i][0], 'x${i + 1}'), parseNumber(points[i][1], 'y${i + 1}')),
    ];
  }
}

double parseNumber(String raw, String label) {
  final s = raw.trim();
  if (s.isEmpty) throw MathError('Fill in $label.');
  var v = double.tryParse(s);
  if (v == null) {
    try {
      final e = parseExpr(s);
      if (e.usesX || e.usesY) throw MathError('$label must be a number, without x or y.');
      v = e.eval(0);
    } on FormatException catch (e) {
      throw MathError('$label: ${e.message}.');
    }
  }
  if (!v.isFinite) throw MathError('$label is not a finite number.');
  return v;
}

class Plot {
  Plot(this.f, this.xMin, this.xMax, {this.points = const [], this.shade = false});
  final double Function(double) f;
  final double xMin, xMax;
  final List<(double, double)> points;
  final bool shade; // fill under the curve between xMin and xMax
}

/// One piece of the written solution.
sealed class Block {}

class Heading extends Block {
  Heading(this.text);
  final String text;
}

class Note extends Block {
  Note(this.text);
  final String text;
}

class Eq extends Block {
  Eq(this.tex, {this.boxed = false, this.mark = false});
  final String tex;
  final bool boxed, mark;
}

class Cell {
  const Cell(this.tex, [this.sign = 0]);
  final String tex;
  final int sign; // bisection: -1 negative, 1 positive
}

class Tbl extends Block {
  Tbl(this.headers, this.rows);
  final List<String> headers; // TeX
  final List<List<Cell>> rows;
}

class Solution {
  Solution({required this.answer, required this.value, required this.blocks, this.plot, this.warning});
  final String answer; // TeX
  final double value;
  final List<Block> blocks;
  final Plot? plot;
  final String? warning;
}

class Method {
  const Method({required this.category, required this.name, required this.template,
      required this.solve, this.defaults = const {}, this.points = const []});
  final String category, name;
  final List<TNode> template;
  final Solution Function(Inputs) solve;
  final Map<String, String> defaults;
  final List<List<String>> points;
}

// ---------- Helpers ----------

/// Short form for given values.
String fmt(double v) {
  if (v == 0) return '0';
  if (v.abs() >= 1e9 || v.abs() < 1e-5) return v.toStringAsExponential(4);
  return v.toStringAsFixed(6).replaceFirst(RegExp(r'\.?0+$'), '');
}

/// Six decimals, as in the course model answers.
String d6(double v) {
  if (v != 0 && (v.abs() >= 1e9 || v.abs() < 5e-7)) return v.toStringAsExponential(4);
  return v.toStringAsFixed(6);
}

/// Wraps negative numbers in parentheses.
String par(double v, [String Function(double) f = d6]) => v < 0 ? '(${f(v)})' : f(v);

List<Cell> _cells(List<String> tex) => [for (final t in tex) Cell(t)];

double _f(Expr e, double x) {
  final y = e.eval(x);
  if (!y.isFinite) {
    throw MathError('The function is undefined at x = ${fmt(x)} (division by zero or outside its domain).');
  }
  return y;
}

// ---------- Numerical integration ----------

Solution _integrate(Inputs input, int rule) {
  final f = input.expr('f', 'f(x)');
  final a = input.number('a', 'a'), b = input.number('b', 'b');
  final n = input.integer('n', 'n', 1, 1000);
  if (a == b) throw MathError('a and b must be different.');
  if (rule == 2 && n % 2 != 0) throw MathError("Simpson's 1/3 rule needs an even n.");
  if (rule == 3 && n % 3 != 0) throw MathError("Simpson's 3/8 rule needs n divisible by 3.");

  final h = (b - a) / n;
  final xs = [for (var i = 0; i <= n; i++) i == n ? b : a + i * h];
  final ys = [for (final x in xs) _f(f, x)];
  int weight(int i) {
    final end = i == 0 || i == n;
    if (rule == 1) return end ? 1 : 2;
    if (rule == 2) return end ? 1 : (i.isOdd ? 4 : 2);
    return end ? 1 : (i % 3 == 0 ? 2 : 3);
  }

  final weighted = [for (var i = 0; i <= n; i++) weight(i) * ys[i]];
  final sum = weighted.fold(0.0, (s, v) => s + v);
  final factor = rule == 1 ? h / 2 : (rule == 2 ? h / 3 : 3 * h / 8);
  final factorTex = rule == 1 ? r'\frac{h}{2}' : (rule == 2 ? r'\frac{h}{3}' : r'\frac{3h}{8}');
  final value = factor * sum;
  final shown = n <= 12 ? weighted.map(d6).toList() : [...weighted.take(4).map(d6), r'\dots', d6(weighted.last)];
  final exact = (input.values['exact'] ?? '').trim().isEmpty ? null : input.number('exact', 'exact value');

  return Solution(
    answer: 'I \\approx ${d6(value)}',
    value: value,
    blocks: [
      Heading('Given data'),
      Eq('f(x) = ${toTex(f)}, \\quad a = ${fmt(a)}, \\quad b = ${fmt(b)}, \\quad n = $n'),
      Heading('Step size'),
      Eq('h = \\frac{b-a}{n} = \\frac{${fmt(b)} - ${par(a, fmt)}}{$n} = ${d6(h)}'),
      Heading('Rule'),
      Eq('I = $factorTex \\left[\\sum_{i=0}^{$n} w \\cdot f(x_i)\\right]'),
      Tbl(['i', 'x_i', 'f(x_i)', 'w', r'w \cdot f(x_i)'], [
        for (var i = 0; i <= n; i++)
          _cells(['$i', d6(xs[i]), d6(ys[i]), '${weight(i)}', d6(weighted[i])])
      ]),
      for (var i = 0; i < shown.length; i += 4)
        Eq('${i == 0 ? r'\sum w \cdot f(x_i) =' : r'\quad +'} ${shown.skip(i).take(4).join(' + ')}'),
      Eq('\\sum w \\cdot f(x_i) = ${d6(sum)}'),
      Eq('I = \\frac{${rule == 3 ? '3 \\times ' : ''}${d6(h)}}{${rule == 1 ? 2 : (rule == 2 ? 3 : 8)}} \\left[${d6(sum)}\\right]'),
      Eq('I \\approx ${d6(value)}', boxed: true),
      if (exact != null) ...[
        Heading('True error'),
        Eq('E_t = \\left|${d6(exact)} - ${par(value)}\\right| = ${d6((exact - value).abs())}', boxed: true),
      ],
    ],
    plot: Plot(f.eval, math.min(a, b), math.max(a, b),
        points: [for (var i = 0; i <= n && n <= 60; i++) (xs[i], ys[i])], shade: true),
  );
}

// ---------- Interpolation ----------

List<(double, double)> _distinct(Inputs input) {
  final p = input.data(2, 8);
  if (p.map((e) => e.$1).toSet().length != p.length) {
    throw MathError('Every x value must be different.');
  }
  return p;
}

(double, double) _range(List<(double, double)> p, [double? extra]) {
  final xs = [for (final e in p) e.$1, if (extra != null) extra];
  return (xs.reduce(math.min), xs.reduce(math.max));
}

String? _outside(List<(double, double)> p, double x) {
  final r = _range(p);
  return x < r.$1 || x > r.$2 ? 'x is outside the data range, so this is extrapolation and may be inaccurate.' : null;
}

/// The factor (v - root) written the way it is by hand.
String _factor(String v, double root) =>
    root == 0 ? '($v)' : (root > 0 ? '($v - ${fmt(root)})' : '($v + ${fmt(-root)})');

Solution _lagrange(Inputs input) {
  final p = _distinct(input);
  final at = input.number('x', 'x');
  final order = p.length - 1;
  double denominator(int i) {
    var d = 1.0;
    for (var j = 0; j < p.length; j++) {
      if (j != i) d *= p[i].$1 - p[j].$1;
    }
    return d;
  }

  double basis(int i, double x) {
    var l = 1.0;
    for (var j = 0; j < p.length; j++) {
      if (j != i) l *= x - p[j].$1;
    }
    return l / denominator(i);
  }

  double poly(double x) {
    var s = 0.0;
    for (var i = 0; i < p.length; i++) {
      s += p[i].$2 * basis(i, x);
    }
    return s;
  }

  String top(int i, String v) => [for (var j = 0; j < p.length; j++) if (j != i) _factor(v, p[j].$1)].join();
  String bottom(int i) =>
      [for (var j = 0; j < p.length; j++) if (j != i) '(${fmt(p[i].$1)} - ${par(p[j].$1, fmt)})'].join();
  String plus(int i) => i == 0 ? '' : r'\quad + ';
  final value = poly(at);
  final r = _range(p, at);
  return Solution(
    answer: 'f(${fmt(at)}) \\approx ${d6(value)}',
    value: value,
    blocks: [
      Heading('Given data'),
      Tbl(['x', for (final e in p) fmt(e.$1)], [_cells(['f(x)', for (final e in p) fmt(e.$2)])]),
      Heading('Lagrange basis polynomials'),
      Eq('P_{$order}(x) = \\sum_{i=0}^{$order} f(x_i)\\,L_i(x), \\quad L_i(x) = \\prod_{j \\ne i} \\frac{x - x_j}{x_i - x_j}'),
      for (var i = 0; i < p.length; i++)
        Eq('${i == 0 ? 'P_{$order}(x) = ' : plus(i)}\\frac{${top(i, 'x')}}{${bottom(i)}} (${fmt(p[i].$2)})'),
      Heading('Then, the polynomial is'),
      for (var i = 0; i < p.length; i++)
        Eq('${i == 0 ? 'P_{$order}(x) = ' : plus(i)}\\frac{${top(i, 'x')}}{(${fmt(denominator(i))})} (${fmt(p[i].$2)})'),
      Heading('At x = ${fmt(at)}'),
      for (var i = 0; i < p.length; i++)
        Eq('${i == 0 ? 'P_{$order}(${fmt(at)}) = ' : plus(i)}\\frac{${top(i, fmt(at))}}{(${fmt(denominator(i))})} (${fmt(p[i].$2)})'),
      Eq('P_{$order}(${fmt(at)}) = ${[for (var i = 0; i < p.length; i++) par(p[i].$2 * basis(i, at))].join(' + ')}'),
      Eq('f(${fmt(at)}) \\approx ${d6(value)}', boxed: true),
    ],
    plot: Plot(poly, r.$1, r.$2, points: [...p, (at, value)]),
    warning: _outside(p, at),
  );
}

Solution _dividedDifference(Inputs input) {
  final p = _distinct(input);
  final at = input.number('x', 'x');
  final n = p.length;
  final table = <List<double>>[[for (final e in p) e.$2]];
  for (var k = 1; k < n; k++) {
    table.add([
      for (var i = 0; i < n - k; i++) (table[k - 1][i + 1] - table[k - 1][i]) / (p[i + k].$1 - p[i].$1)
    ]);
  }
  double poly(double x) {
    var s = 0.0, product = 1.0;
    for (var k = 0; k < n; k++) {
      s += table[k][0] * product;
      product *= x - p[k].$1;
    }
    return s;
  }

  String term(int k, String v) =>
      '(${fmt(table[k][0])})${[for (var j = 0; j < k; j++) _factor(v, p[j].$1)].join()}';
  List<Eq> lines(String left, String v) => [
        for (var k = 0; k < n; k += 2)
          Eq('${k == 0 ? '$left = ' : r'\quad + '}${[for (var j = k; j < n && j < k + 2; j++) term(j, v)].join(' + ')}')
      ];
  final value = poly(at);
  final r = _range(p, at);
  return Solution(
    answer: 'f(${fmt(at)}) \\approx ${d6(value)}',
    value: value,
    blocks: [
      Heading('Newton divided difference table'),
      Tbl(['x', 'f(x)', for (var k = 1; k < n; k++) '\\Delta^{$k}'], [
        for (var i = 0; i < n; i++)
          _cells([fmt(p[i].$1), for (var k = 0; k < n; k++) i < n - k ? fmt(table[k][i]) : ''])
      ]),
      Heading('The polynomial'),
      ...lines('P_{${n - 1}}(x)', 'x'),
      Heading('At x = ${fmt(at)}'),
      ...lines('P_{${n - 1}}(${fmt(at)})', fmt(at)),
      Eq('f(${fmt(at)}) \\approx ${d6(value)}', boxed: true),
    ],
    plot: Plot(poly, r.$1, r.$2, points: [...p, (at, value)]),
    warning: _outside(p, at),
  );
}

// ---------- Nonlinear equations ----------

/// Accuracy ε, or a fixed number of iterations when that blank is filled.
({double? eps, int? count}) _stopping(Inputs input) {
  if ((input.values['count'] ?? '').trim().isNotEmpty) {
    return (eps: null, count: input.integer('count', 'number of iterations', 1, 100));
  }
  final eps = input.number('eps', 'ε');
  if (eps <= 0) throw MathError('ε must be greater than 0.');
  return (eps: eps, count: null);
}

String _epsTex(double eps) {
  final k = (math.log(eps) / math.ln10).round();
  return (math.pow(10, k) - eps).abs() < eps * 1e-9 ? '10^{$k}' : fmt(eps);
}

String _fAt(Expr f, String name, double x) => '$name(${d6(x)}) = ${toTex(f, fmt(x))} = ${d6(_f(f, x))}';

Plot _rootPlot(Expr f, double root, double lo, double hi) {
  final pad = math.max((hi - lo).abs() * 0.25, 0.5);
  return Plot(f.eval, math.min(lo, root) - pad, math.max(hi, root) + pad, points: [(root, f.eval(root))]);
}

const _notConverged = 'Stopped after 100 iterations without reaching the accuracy ε.';

Solution _bisection(Inputs input) {
  final f = input.expr('f', 'f(x)');
  var a = input.number('a', 'a'), b = input.number('b', 'b');
  final stop = _stopping(input);
  if (a >= b) throw MathError('a must be less than b.');
  final a0 = a, b0 = b;
  var fa = _f(f, a);
  final fb = _f(f, b);
  if (fa == 0 || fb == 0) throw MathError('An endpoint is already a root: x = ${fmt(fa == 0 ? a : b)}.');
  if (fa.sign == fb.sign) {
    throw MathError('f(a) and f(b) must have opposite signs. Here f(a) = ${fmt(fa)}, f(b) = ${fmt(fb)}.');
  }
  final eps = stop.eps;
  final bound = eps == null ? null : (math.log(b - a) - math.log(eps)) / math.ln2;
  final steps = stop.count ?? math.max(1, math.min(100, (bound! - 1e-9).ceil()));
  Cell signed(double x, double y) => Cell(d6(x), y < 0 ? -1 : (y > 0 ? 1 : 0));
  final rows = <List<Cell>>[];
  var c = a;
  for (var k = 1; k <= steps; k++) {
    c = (a + b) / 2;
    final fc = _f(f, c);
    rows.add([Cell('$k'), signed(a, fa), signed(c, fc), signed(b, _f(f, b))]);
    if (fc == 0) break;
    if (fa.sign == fc.sign) {
      a = c;
      fa = fc;
    } else {
      b = c;
    }
  }
  return Solution(
    answer: 'x \\approx ${d6(c)}',
    value: c,
    blocks: [
      Heading('Given data'),
      Eq('f(x) = ${toTex(f)}, \\quad [a, b] = [${fmt(a0)}, ${fmt(b0)}]${eps == null ? '' : ', \\quad \\varepsilon = ${_epsTex(eps)}'}'),
      Heading('Check sign change'),
      Eq('${_fAt(f, 'f', a0)} ${_f(f, a0) < 0 ? '<' : '>'} 0'),
      Eq('${_fAt(f, 'f', b0)} ${fb < 0 ? '<' : '>'} 0'),
      Note('The sign changes, so a root exists in the interval.'),
      if (eps != null) ...[
        Heading('Number of iterations needed'),
        Eq('n \\ge \\frac{\\ln(b-a) - \\ln(\\varepsilon)}{\\ln 2} = \\frac{\\ln(${fmt(b0 - a0)}) - \\ln(${_epsTex(eps)})}{\\ln 2} = ${d6(bound!)}'),
        Eq('n = $steps \\text{ iterations}'),
      ],
      Heading('Bisection table'),
      Eq(r'x_{mid} = \frac{a+b}{2}'),
      Tbl(['n', 'x_{lower}', 'x_{mid}', 'x_{upper}'], rows),
      Eq('\\text{Root} \\approx ${d6(c)}', boxed: true),
    ],
    plot: _rootPlot(f, c, a0, b0),
  );
}

/// Shared loop for fixed-point, Newton-Raphson and secant.
(List<double>, bool) _iterate(List<double> start, ({double? eps, int? count}) stop,
    double Function(List<double> xs) next) {
  final xs = [...start];
  final limit = stop.count ?? 100;
  final eps = stop.eps;
  for (var k = 1; k <= limit; k++) {
    final y = next(xs);
    if (!y.isFinite || y.abs() > 1e12) throw MathError('The method diverged at iteration $k. Try another initial guess.');
    final error = (y - xs.last).abs();
    xs.add(y);
    if (eps != null && error < eps) return (xs, true);
  }
  return (xs, eps == null);
}

List<Block> _stopBlocks(({double? eps, int? count}) stop) => [
      if (stop.eps != null)
        Eq('\\text{Stop when } \\left|x_{n+1} - x_n\\right| < ${_epsTex(stop.eps!)}')
      else
        Note('Compute ${stop.count} iterations.'),
    ];

Tbl _nextTable(List<double> xs) => Tbl(['n', 'x_n', 'x_{n+1}'], [
      for (var i = 0; i + 1 < xs.length; i++) _cells(['$i', d6(xs[i]), d6(xs[i + 1])])
    ]);

Solution _fixedPoint(Inputs input) {
  final g = input.expr('g', 'g(x)');
  final x0 = input.number('x0', 'x₀');
  final stop = _stopping(input);
  final slope = (_f(g, x0 + 1e-6) - _f(g, x0 - 1e-6)) / 2e-6;
  final (xs, done) = _iterate([x0], stop, (v) => _f(g, v.last));
  final x = xs.last;
  return Solution(
    answer: 'x \\approx ${d6(x)}',
    value: x,
    blocks: [
      Heading('Given data'),
      Eq('x = g(x) = ${toTex(g)}, \\quad x_0 = ${fmt(x0)}'),
      Heading('Convergence check'),
      Eq('\\left|g\'(x_0)\\right| \\approx ${d6(slope.abs())} ${slope.abs() < 1 ? '< 1' : r'\ge 1'}'),
      Note(slope.abs() < 1 ? 'Convergence is expected.' : 'Convergence is not guaranteed.'),
      Heading('Iteration formula'),
      Eq('x_{n+1} = ${toTex(g).replaceAll('x', 'x_n')}'),
      ..._stopBlocks(stop),
      _nextTable(xs),
      Eq('x \\approx ${d6(x)}', boxed: true),
    ],
    plot: _rootPlot(Bin('-', g, VarX()), x, math.min(x0, x), math.max(x0, x)),
    warning: done ? null : _notConverged,
  );
}

Solution _newton(Inputs input) {
  final f = input.expr('f', 'f(x)');
  final x0 = input.number('x0', 'x₀');
  final stop = _stopping(input);
  final typed = (input.values['df'] ?? '').trim().isEmpty ? null : input.expr('df', 'f′(x)');
  double df(double x) => typed != null ? _f(typed, x) : (_f(f, x + 1e-6) - _f(f, x - 1e-6)) / 2e-6;
  final (xs, done) = _iterate([x0], stop, (v) {
    final x = v.last;
    final y = _f(f, x);
    if (y == 0) return x;
    final d = df(x);
    if (d.abs() < 1e-12) throw MathError('f′(x) is zero at x = ${fmt(x)}. Try another initial guess.');
    return x - y / d;
  });
  final x = xs.last;
  return Solution(
    answer: 'x \\approx ${d6(x)}',
    value: x,
    blocks: [
      Heading('Given data'),
      Eq('f(x) = ${toTex(f)}, \\quad x_0 = ${fmt(x0)}'),
      if (typed != null) Eq('f\'(x) = ${toTex(typed)}') else Note('f′(x) was left empty, so it is estimated numerically.'),
      Heading('Newton iteration formula'),
      Eq(r"x_{n+1} = x_n - \frac{f(x_n)}{f'(x_n)}"),
      ..._stopBlocks(stop),
      _nextTable(xs),
      Eq('x \\approx ${d6(x)}', boxed: true),
    ],
    plot: _rootPlot(f, x, math.min(x0, x), math.max(x0, x)),
    warning: done ? null : _notConverged,
  );
}

Solution _secant(Inputs input) {
  final f = input.expr('f', 'f(x)');
  final x0 = input.number('x0', 'x₀'), x1 = input.number('x1', 'x₁');
  final stop = _stopping(input);
  if (x0 == x1) throw MathError('x₀ and x₁ must be different.');
  final (xs, done) = _iterate([x0, x1], stop, (v) {
    final x = v.last, previous = v[v.length - 2];
    final y = _f(f, x);
    if (y == 0) return x;
    final d = y - _f(f, previous);
    if (d == 0) throw MathError('f(xₙ) = f(xₙ₋₁), so the secant line is flat. Change the guesses.');
    return x - y * (x - previous) / d;
  });
  final x = xs.last;
  final blocks = <Block>[
    Heading('Given data'),
    Eq('f(x) = ${toTex(f)}, \\quad x_0 = ${fmt(x0)}, \\quad x_1 = ${fmt(x1)}'),
    Heading('Secant iteration formula'),
    Eq(r'x_{n+1} = x_n - f(x_n)\,\frac{x_n - x_{n-1}}{f(x_n) - f(x_{n-1})}'),
    ..._stopBlocks(stop),
    Heading('Initials'),
    Eq(_fAt(f, 'f', x0)),
    Eq(_fAt(f, 'f', x1)),
  ];
  for (var n = 1; n + 1 < xs.length; n++) {
    final a = xs[n - 1], b = xs[n], c = xs[n + 1];
    final fa = _f(f, a), fb = _f(f, b);
    blocks.add(Heading('Iteration $n'));
    if (fb != 0) {
      blocks.add(Eq('x_{${n + 1}} = ${d6(b)} - ${par(fb)} \\cdot \\frac{${d6(b)} - ${par(a)}}{${d6(fb)} - ${par(fa)}}'));
    }
    blocks.add(Eq('x_{${n + 1}} = ${d6(c)}', mark: true));
    blocks.add(Eq('f(x_{${n + 1}}) = ${d6(_f(f, c))}', mark: true));
  }
  blocks.add(Eq('x \\approx ${d6(x)}', boxed: true));
  return Solution(
    answer: 'x \\approx ${d6(x)}',
    value: x,
    blocks: blocks,
    plot: _rootPlot(f, x, math.min(x0, x1), math.max(x0, x1)),
    warning: done ? null : _notConverged,
  );
}

// ---------- Differential equations (initial value problems) ----------

typedef _Ode = ({Expr f, double x0, double y0, double h, int n});

double _f2(Expr e, double x, double y) {
  final v = e.eval(x, y);
  if (!v.isFinite) throw MathError('f(x, y) is undefined at x = ${fmt(x)}, y = ${fmt(y)}.');
  return v;
}

void _checkGrowth(double y) {
  if (y.abs() > 1e12) throw MathError('The solution grows without bound. Try a smaller h.');
}

_Ode _odeInputs(Inputs input) {
  final f = input.expr('f', 'f(x, y)', y: true);
  final x0 = input.number('x0', 'x₀'), y0 = input.number('y0', 'y₀');
  final h = input.number('h', 'h'), target = input.number('xt', 'x');
  if (h <= 0) throw MathError('h must be greater than 0.');
  if (target <= x0) throw MathError('x must be greater than x₀.');
  final steps = (target - x0) / h;
  final n = steps.round();
  if ((steps - n).abs() > 1e-9) {
    throw MathError('x − x₀ must be a whole number of steps of h. Here it is ${fmt(steps)} steps.');
  }
  if (n > 40) throw MathError('Use at most 40 steps. Increase h.');
  return (f: f, x0: x0, y0: y0, h: h, n: n);
}

List<Block> _odeGiven(_Ode p) => [
      Heading('Given data'),
      Eq("y' = f(x, y) = ${toTex(p.f)}"),
      Eq('x_0 = ${fmt(p.x0)}, \\quad y_0 = ${fmt(p.y0)}, \\quad h = ${fmt(p.h)}'),
    ];

Plot _odePlot(List<double> xs, List<double> ys) {
  double line(double x) {
    for (var i = 0; i + 1 < xs.length; i++) {
      if (x <= xs[i + 1] || i + 2 == xs.length) {
        final t = (x - xs[i]) / (xs[i + 1] - xs[i]);
        return ys[i] + t * (ys[i + 1] - ys[i]);
      }
    }
    return ys.last;
  }

  return Plot(line, xs.first, xs.last, points: [for (var i = 0; i < xs.length; i++) (xs[i], ys[i])]);
}

Solution _euler1(Inputs input) {
  final p = _odeInputs(input);
  final xs = [for (var i = 0; i <= p.n; i++) p.x0 + i * p.h];
  final ys = <double>[p.y0];
  for (var i = 0; i < p.n; i++) {
    final next = ys[i] + p.h * _f2(p.f, xs[i], ys[i]);
    _checkGrowth(next);
    ys.add(next);
  }
  final h = fmt(p.h);
  final blocks = <Block>[
    ..._odeGiven(p),
    Heading('Rule'),
    Eq(r'y_{n+1} = y_n + h\,f(x_n, y_n)'),
    Tbl(['n', 'x_n', 'y_n', 'y_{n+1}'], [
      for (var i = 0; i < p.n; i++) _cells(['$i', fmt(xs[i]), d6(ys[i]), d6(ys[i + 1])])
    ]),
  ];
  for (var i = 0; i < p.n; i++) {
    blocks.addAll([
      Heading('Step ${i + 1}: x = ${fmt(xs[i + 1])}'),
      Eq('y_{${i + 1}} = y_{$i} + ($h)\\left[${toTex(p.f, 'x_{$i}', 'y_{$i}', false)}\\right]'),
      Eq('\\quad = ${par(ys[i], fmt)} + ($h)\\left[${toTex(p.f, fmt(xs[i]), fmt(ys[i]))}\\right]'),
      Eq('y_{${i + 1}}^{(${fmt(xs[i + 1])})} = ${d6(ys[i + 1])}', mark: true),
    ]);
  }
  blocks.add(Eq('y(${fmt(xs.last)}) \\approx ${d6(ys.last)}', boxed: true));
  return Solution(
    answer: 'y(${fmt(xs.last)}) \\approx ${d6(ys.last)}',
    value: ys.last,
    blocks: blocks,
    plot: _odePlot(xs, ys),
  );
}

({Expr fx, Expr fy, Expr total}) _derive(Expr f) {
  try {
    return totalDerivative(f);
  } on FormatException catch (e) {
    throw MathError('Euler 2nd order needs f′(x, y): ${e.message}. Use powers, sin, cos, tan, exp, ln, sqrt.');
  }
}

/// f' written the way the instructor does: 2x − y' before y' is replaced by f.
String _yPrimeTex(Expr fx, Expr fy) {
  var tex = _isZero(fx) ? '' : toTex(fx);
  if (!_isZero(fy)) {
    final one = fy is Num && fy.value == 1, minusOne = fy is Num && fy.value == -1;
    final coefficient = one || minusOne ? '' : '${toTex(fy)}\\,';
    final sign = minusOne ? '-' : (tex.isEmpty ? '' : '+');
    tex = tex.isEmpty ? "$sign$coefficient y'" : "$tex $sign $coefficient y'";
  }
  return tex.isEmpty ? '0' : tex;
}

bool _isZero(Expr e) => e is Num && e.value == 0;

Solution _euler2(Inputs input) {
  final p = _odeInputs(input);
  final d = _derive(p.f);
  final xs = [for (var i = 0; i <= p.n; i++) p.x0 + i * p.h];
  final ys = <double>[p.y0];
  for (var i = 0; i < p.n; i++) {
    final f = _f2(p.f, xs[i], ys[i]);
    final fp = _f2(d.total, xs[i], ys[i]);
    final next = ys[i] + p.h * f + p.h * p.h / 2 * fp;
    _checkGrowth(next);
    ys.add(next);
  }
  final h = fmt(p.h);
  final primeSteps = _yPrimeTex(d.fx, d.fy);
  final primeFinal = toTex(d.total);
  final blocks = <Block>[
    ..._odeGiven(p),
    Heading('Rule'),
    Eq(r"y_{n+1} = y_n + h\,f(x_n, y_n) + \frac{h^2}{2}\,f'(x_n, y_n)"),
    Heading("Derivative f'(x, y)"),
    Eq("f'(x, y) = $primeSteps"),
    if (primeSteps != primeFinal) Eq("f'(x, y) = $primeFinal", boxed: true),
    Tbl(['n', 'x_n', 'y_n', 'y_{n+1}'], [
      for (var i = 0; i < p.n; i++) _cells(['$i', fmt(xs[i]), d6(ys[i]), d6(ys[i + 1])])
    ]),
  ];
  for (var i = 0; i < p.n; i++) {
    final symbolic = '${toTex(p.f, 'x_{$i}', 'y_{$i}', false)}';
    final symbolicPrime = toTex(d.total, 'x_{$i}', 'y_{$i}', false);
    blocks.addAll([
      Heading('Step ${i + 1}: x = ${fmt(xs[i + 1])}'),
      Eq('y_{${i + 1}} = y_{$i} + h\\left[$symbolic\\right] + \\frac{h^{2}}{2}\\left[$symbolicPrime\\right]'),
      Eq('\\quad = ${par(ys[i], fmt)} + ($h)\\left[${toTex(p.f, fmt(xs[i]), fmt(ys[i]))}\\right]'
          ' + \\frac{($h)^{2}}{2}\\left[${toTex(d.total, fmt(xs[i]), fmt(ys[i]))}\\right]'),
      Eq('y_{${i + 1}}^{(${fmt(xs[i + 1])})} = ${d6(ys[i + 1])}', mark: true),
    ]);
  }
  blocks.add(Eq('y(${fmt(xs.last)}) \\approx ${d6(ys.last)}', boxed: true));
  return Solution(
    answer: 'y(${fmt(xs.last)}) \\approx ${d6(ys.last)}',
    value: ys.last,
    blocks: blocks,
    plot: _odePlot(xs, ys),
  );
}

Solution _rungeKutta(Inputs input) {
  final p = _odeInputs(input);
  final h = p.h;
  final xs = [for (var i = 0; i <= p.n; i++) p.x0 + i * h];
  final ys = <double>[p.y0];
  final ks = <List<double>>[];
  for (var i = 0; i < p.n; i++) {
    final x = xs[i], y = ys[i];
    final k1 = h * _f2(p.f, x, y);
    final k2 = h * _f2(p.f, x + h / 2, y + k1 / 2);
    final k3 = h * _f2(p.f, x + h / 2, y + k2 / 2);
    final k4 = h * _f2(p.f, x + h, y + k3);
    final next = y + (k1 + 2 * k2 + 2 * k3 + k4) / 6;
    _checkGrowth(next);
    ks.add([k1, k2, k3, k4]);
    ys.add(next);
  }
  final hs = fmt(h);
  final blocks = <Block>[
    ..._odeGiven(p),
    Heading('Rule'),
    Eq(r'y_{n+1} = y_n + \frac{1}{6}\left(k_1 + 2k_2 + 2k_3 + k_4\right)'),
    Eq(r'k_1 = h\,f(x_n, y_n)'),
    Eq(r'k_2 = h\,f\left(x_n + \frac{h}{2},\ y_n + \frac{k_1}{2}\right)'),
    Eq(r'k_3 = h\,f\left(x_n + \frac{h}{2},\ y_n + \frac{k_2}{2}\right)'),
    Eq(r'k_4 = h\,f\left(x_n + h,\ y_n + k_3\right)'),
    Tbl(['n', 'x_n', 'y_n', 'k_1', 'k_2', 'k_3', 'k_4', 'y_{n+1}'], [
      for (var i = 0; i < p.n; i++)
        _cells(['$i', fmt(xs[i]), d6(ys[i]), ...ks[i].map(d6), d6(ys[i + 1])])
    ]),
  ];
  for (var i = 0; i < p.n; i++) {
    final x = fmt(xs[i]), y = fmt(ys[i]);
    final k = ks[i];
    String line(String name, String symbols, String xArg, String yArg, double value) =>
        '$name = h\\,f($symbols) = ($hs)\\left[${toTex(p.f, xArg, yArg)}\\right] = ${d6(value)}';
    blocks.addAll([
      Heading('Step ${i + 1}: x = $x, y = $y'),
      Eq(line('k_1', 'x_{$i}, y_{$i}', x, y, k[0])),
      Eq(line('k_2', 'x_{$i} + \\frac{h}{2},\\ y_{$i} + \\frac{k_1}{2}', '$x + \\frac{$hs}{2}',
          '$y + \\frac{${par(k[0], fmt)}}{2}', k[1])),
      Eq(line('k_3', 'x_{$i} + \\frac{h}{2},\\ y_{$i} + \\frac{k_2}{2}', '$x + \\frac{$hs}{2}',
          '$y + \\frac{${par(k[1], fmt)}}{2}', k[2])),
      Eq(line('k_4', 'x_{$i} + h,\\ y_{$i} + k_3', '$x + $hs', '$y + ${par(k[2], fmt)}', k[3])),
      Eq('y_{${i + 1}} = y_{$i} + \\frac{1}{6}\\left[k_1 + 2k_2 + 2k_3 + k_4\\right]'
          ' = ${par(ys[i], fmt)} + \\frac{1}{6}\\left[${par(k[0], fmt)} + 2${par(k[1], fmt)} + 2${par(k[2], fmt)} + ${par(k[3], fmt)}\\right]'),
      Eq('y_{${i + 1}}^{(${fmt(xs[i + 1])})} = ${d6(ys[i + 1])}', mark: true),
    ]);
  }
  blocks.add(Eq('y(${fmt(xs.last)}) \\approx ${d6(ys.last)}', boxed: true));
  return Solution(
    answer: 'y(${fmt(xs.last)}) \\approx ${d6(ys.last)}',
    value: ys.last,
    blocks: blocks,
    plot: _odePlot(xs, ys),
  );
}

// ---------- Curve fitting (least squares, polynomial) ----------

List<double> _solveLinear(List<List<double>> m) {
  final n = m.length;
  for (var c = 0; c < n; c++) {
    var p = c;
    for (var r = c + 1; r < n; r++) {
      if (m[r][c].abs() > m[p][c].abs()) p = r;
    }
    if (m[p][c].abs() < 1e-10) throw MathError('These points cannot determine the curve. Add more distinct x values.');
    final swap = m[c];
    m[c] = m[p];
    m[p] = swap;
    for (var r = 0; r < n; r++) {
      if (r == c) continue;
      final k = m[r][c] / m[c][c];
      for (var j = c; j <= n; j++) {
        m[r][j] -= k * m[c][j];
      }
    }
  }
  return [for (var i = 0; i < n; i++) m[i][n] / m[i][i]];
}

Solution _fit(Inputs input) {
  final data = input.data(2, 50);
  final order = input.integer('order', 'polynomial order', 1, 4);
  if (data.map((e) => e.$1).toSet().length <= order) {
    throw MathError('Order $order needs at least ${order + 1} different x values.');
  }
  double xSum(int k) => data.fold(0.0, (s, e) => s + math.pow(e.$1, k));
  double xySum(int k) => data.fold(0.0, (s, e) => s + math.pow(e.$1, k) * e.$2);
  final system = [
    for (var r = 0; r <= order; r++) [for (var c = 0; c <= order; c++) xSum(r + c), xySum(r)]
  ];
  final equations = [
    for (var r = 0; r <= order; r++)
      Eq('${[for (var c = 0; c <= order; c++) '${fmt(system[r][c])}\\,a_$c'].join(' + ')} = ${fmt(system[r][order + 1])}')
  ];
  final c = _solveLinear(system);
  double model(double x) {
    var s = 0.0;
    for (var k = 0; k < c.length; k++) {
      s += c[k] * math.pow(x, k);
    }
    return s;
  }

  String power(int k) => k == 0 ? '' : (k == 1 ? 'x' : 'x^{$k}');
  final equation = 'y = ${[for (var k = 0; k <= order; k++) '${par(c[k])}${power(k)}'].join(' + ')}';
  final xPowers = [for (var k = 2; k <= 2 * order; k++) k];
  final yPowers = [for (var k = 1; k <= order; k++) k];
  String sumName(int k) => k == 1 ? 'x' : 'x^{$k}';
  final r = _range(data);
  return Solution(
    answer: equation,
    value: model(data.first.$1),
    blocks: [
      Heading('Required form'),
      Eq('y = ${[for (var k = 0; k <= order; k++) 'a_$k${power(k)}'].join(' + ')}'),
      Heading('Table of sums'),
      Tbl(['x', 'y', for (final k in xPowers) sumName(k), for (final k in yPowers) '${sumName(k)}y'], [
        for (final e in data)
          _cells([
            fmt(e.$1),
            fmt(e.$2),
            for (final k in xPowers) fmt(math.pow(e.$1, k).toDouble()),
            for (final k in yPowers) fmt(math.pow(e.$1, k).toDouble() * e.$2),
          ]),
        _cells([
          '\\Sigma\\;{=}\\;${fmt(xSum(1))}',
          '\\Sigma\\;{=}\\;${fmt(data.fold(0.0, (s, e) => s + e.$2))}',
          for (final k in xPowers) '\\Sigma\\;{=}\\;${fmt(xSum(k))}',
          for (final k in yPowers) '\\Sigma\\;{=}\\;${fmt(xySum(k))}',
        ]),
      ]),
      Heading('Normal equations'),
      ...equations,
      Heading('Solving them'),
      for (var k = 0; k <= order; k++) Eq('a_$k = ${d6(c[k])}'),
      Eq(equation, boxed: true),
    ],
    plot: Plot(model, r.$1, r.$2, points: data),
  );
}

// ---------- Registry: add a method here and it appears in the app ----------

const _integral = <TNode>[
  TIntegral(),
  TRow([TText('n ='), TSlot('n', 'number')]),
  TRow([TText('exact value ='), TSlot('exact', 'optional', math: true)]),
];
const _interpolation = <TNode>[TPoints(), TRow([TText('f('), TSlot('x', 'x', math: true), TText(') = ?')])];
const _stop = <TNode>[
  TRow([TText('accurate to ε ='), TSlot('eps', 'ε', math: true)]),
  TRow([TText('or iterations n ='), TSlot('count', 'optional')]),
];
const _fx = TRow([TSlot('f', 'f(x)', math: true), TText('= 0')]);
const _ode = <TNode>[
  TRow([TText('y′ ='), TSlot('f', 'f(x, y)', math: true)]),
  TRow([TText('y('), TSlot('x0', 'x₀', math: true), TText(') ='), TSlot('y0', 'y₀', math: true)]),
  TRow([TText('h ='), TSlot('h', 'h', math: true)]),
  TRow([TText('y('), TSlot('xt', 'x', math: true), TText(') = ?')]),
];

const _integralDefaults = {'f': '1/(1+x^2)', 'a': '0', 'b': '1', 'n': '6'};
const _sample = [['1', '1'], ['2', '4'], ['4', '16']];
const _fitSample = [['0', '1'], ['1', '2.7'], ['2', '7.4'], ['3', '20']];

final List<Method> methods = [
  Method(category: 'Integration', name: 'Trapezoidal', template: _integral,
      defaults: _integralDefaults, solve: (i) => _integrate(i, 1)),
  Method(category: 'Integration', name: 'Simpson 1/3', template: _integral,
      defaults: _integralDefaults, solve: (i) => _integrate(i, 2)),
  Method(category: 'Integration', name: 'Simpson 3/8', template: _integral,
      defaults: _integralDefaults, solve: (i) => _integrate(i, 3)),
  Method(category: 'Interpolation', name: 'Lagrange', template: _interpolation,
      defaults: const {'x': '3'}, points: _sample, solve: _lagrange),
  Method(category: 'Interpolation', name: 'Divided difference', template: _interpolation,
      defaults: const {'x': '3'}, points: _sample, solve: _dividedDifference),
  Method(category: 'Nonlinear', name: 'Bisection', solve: _bisection,
      template: const [_fx, TRow([TText('x ∈ ['), TSlot('a', 'a', math: true), TText(','), TSlot('b', 'b', math: true), TText(']')]), ..._stop],
      defaults: const {'f': 'x+ln(x)', 'a': '0.1', 'b': '0.9', 'eps': '10^-2'}),
  Method(category: 'Nonlinear', name: 'Fixed point', solve: _fixedPoint,
      template: const [TRow([TText('x ='), TSlot('g', 'g(x)', math: true)]), TRow([TText('x₀ ='), TSlot('x0', 'x₀', math: true)]), ..._stop],
      defaults: const {'g': 'cos(x)', 'x0': '1', 'eps': '10^-3'}),
  Method(category: 'Nonlinear', name: 'Newton-Raphson', solve: _newton,
      template: const [_fx, TRow([TText('f′(x) ='), TSlot('df', 'optional', math: true)]), TRow([TText('x₀ ='), TSlot('x0', 'x₀', math: true)]), ..._stop],
      defaults: const {'f': 'x-3^-x', 'df': '1+3^-x*ln(3)', 'x0': '0.5', 'eps': '10^-8'}),
  Method(category: 'Nonlinear', name: 'Secant', solve: _secant,
      template: const [_fx, TRow([TText('x₀ ='), TSlot('x0', 'x₀', math: true), TText('x₁ ='), TSlot('x1', 'x₁', math: true)]), ..._stop],
      defaults: const {'f': 'x+ln(x)-2', 'x0': '1', 'x1': '2', 'eps': '10^-3'}),
  Method(category: 'ODE', name: 'Euler 1st order', solve: _euler1, template: _ode,
      defaults: const {'f': 'x^2-y', 'x0': '0', 'y0': '1', 'h': '0.2', 'xt': '0.6'}),
  Method(category: 'ODE', name: 'Euler 2nd order', solve: _euler2, template: _ode,
      defaults: const {'f': 'x^2-y', 'x0': '0', 'y0': '1', 'h': '0.2', 'xt': '0.6'}),
  Method(category: 'ODE', name: 'Runge-Kutta 4', solve: _rungeKutta, template: _ode,
      defaults: const {'f': 'x^2-y', 'x0': '0', 'y0': '1', 'h': '0.2', 'xt': '0.4'}),
  Method(category: 'Curve fitting', name: 'Polynomial', solve: _fit,
      template: const [TPoints(), TRow([TText('polynomial order ='), TSlot('order', '1')])],
      defaults: const {'order': '1'}, points: _fitSample),
];
