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

  Expr expr(String key, String label) {
    if (_raw(key).isEmpty) throw MathError('Fill in $label.');
    try {
      return parseExpr(_raw(key));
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
      if (e.usesX) throw MathError('$label must be a number, without x.');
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

class Solution {
  Solution({required this.answer, required this.value, required this.steps,
      required this.headers, required this.rows, this.plot, this.warning});
  final String answer;
  final double value;
  final List<String> steps;
  final List<String> headers;
  final List<List<String>> rows;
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

String fmt(double v) {
  if (v == 0) return '0';
  if (v.abs() >= 1e9 || v.abs() < 1e-5) return v.toStringAsExponential(4);
  return v.toStringAsFixed(6).replaceFirst(RegExp(r'\.?0+$'), '');
}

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
  if (rule == 2 && n % 2 != 0) throw MathError('Simpson 1/3 needs an even n.');
  if (rule == 3 && n % 3 != 0) throw MathError('Simpson 3/8 needs n divisible by 3.');

  final h = (b - a) / n;
  final xs = [for (var i = 0; i <= n; i++) i == n ? b : a + i * h];
  final ys = [for (final x in xs) _f(f, x)];
  int weight(int i) {
    final end = i == 0 || i == n;
    if (rule == 1) return end ? 1 : 2;
    if (rule == 2) return end ? 1 : (i.isOdd ? 4 : 2);
    return end ? 1 : (i % 3 == 0 ? 2 : 3);
  }

  var sum = 0.0;
  for (var i = 0; i <= n; i++) {
    sum += weight(i) * ys[i];
  }
  final factor = rule == 1 ? h / 2 : (rule == 2 ? h / 3 : 3 * h / 8);
  final factorText = rule == 1 ? 'h/2' : (rule == 2 ? 'h/3' : '3h/8');
  final value = factor * sum;

  final terms = [
    for (var i = 0; i <= n; i++) '${weight(i) == 1 ? '' : '${weight(i)}·'}(${fmt(ys[i])})'
  ];
  final shown = terms.length <= 13 ? terms : [...terms.take(6), '…', ...terms.skip(terms.length - 3)];

  return Solution(
    answer: 'I ≈ ${fmt(value)}',
    value: value,
    steps: [
      'h = (b − a) / n = (${fmt(b)} − ${fmt(a)}) / $n = ${fmt(h)}',
      'xᵢ = a + i·h, then yᵢ = f(xᵢ) (see the table)',
      'I ≈ $factorText × Σ wᵢ·yᵢ',
      'I ≈ ${fmt(factor)} × [${shown.join(' + ')}]',
      'I ≈ ${fmt(factor)} × ${fmt(sum)} = ${fmt(value)}',
    ],
    headers: ['i', 'xᵢ', 'yᵢ', 'wᵢ', 'wᵢ·yᵢ'],
    rows: [
      for (var i = 0; i <= n; i++)
        ['$i', fmt(xs[i]), fmt(ys[i]), '${weight(i)}', fmt(weight(i) * ys[i])]
    ],
    plot: Plot(f.eval, math.min(a, b), math.max(a, b),
        points: [for (var i = 0; i <= n && n <= 60; i++) (xs[i], ys[i])], shade: true),
  );
}

// ---------- Interpolation ----------

List<(double, double)> _distinct(Inputs input) {
  final p = input.data(2, 12);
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

Solution _lagrange(Inputs input) {
  final p = _distinct(input);
  final at = input.number('x', 'x');
  double basis(int i, double x) {
    var l = 1.0;
    for (var j = 0; j < p.length; j++) {
      if (j != i) l *= (x - p[j].$1) / (p[i].$1 - p[j].$1);
    }
    return l;
  }

  double poly(double x) {
    var s = 0.0;
    for (var i = 0; i < p.length; i++) {
      s += p[i].$2 * basis(i, x);
    }
    return s;
  }

  final value = poly(at);
  final r = _range(p, at);
  return Solution(
    answer: 'P(${fmt(at)}) ≈ ${fmt(value)}',
    value: value,
    steps: [
      'P(x) = Σ yᵢ·Lᵢ(x),  Lᵢ(x) = Π (x − xⱼ) / (xᵢ − xⱼ), j ≠ i',
      for (var i = 0; i < p.length; i++)
        'L$i(${fmt(at)}) = ${[
          for (var j = 0; j < p.length; j++)
            if (j != i) '(${fmt(at)} − ${fmt(p[j].$1)})/(${fmt(p[i].$1)} − ${fmt(p[j].$1)})'
        ].join(' · ')} = ${fmt(basis(i, at))}',
      'P(${fmt(at)}) = ${[for (var i = 0; i < p.length; i++) '(${fmt(p[i].$2)})(${fmt(basis(i, at))})'].join(' + ')} = ${fmt(value)}',
    ],
    headers: ['i', 'xᵢ', 'yᵢ', 'Lᵢ(x)', 'yᵢ·Lᵢ(x)'],
    rows: [
      for (var i = 0; i < p.length; i++)
        ['$i', fmt(p[i].$1), fmt(p[i].$2), fmt(basis(i, at)), fmt(p[i].$2 * basis(i, at))]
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

  String factors(int k, String x) => [for (var j = 0; j < k; j++) '($x − ${fmt(p[j].$1)})'].join();
  final value = poly(at);
  final r = _range(p, at);
  return Solution(
    answer: 'P(${fmt(at)}) ≈ ${fmt(value)}',
    value: value,
    steps: [
      'f[xᵢ…xᵢ₊ₖ] = (f[xᵢ₊₁…xᵢ₊ₖ] − f[xᵢ…xᵢ₊ₖ₋₁]) / (xᵢ₊ₖ − xᵢ)',
      'P(x) = ${[for (var k = 0; k < n; k++) '(${fmt(table[k][0])})${factors(k, 'x')}'].join(' + ')}',
      'P(${fmt(at)}) = ${[for (var k = 0; k < n; k++) '(${fmt(table[k][0])})${factors(k, fmt(at))}'].join(' + ')}',
      'P(${fmt(at)}) = ${fmt(value)}',
    ],
    headers: ['xᵢ', 'f[xᵢ]', for (var k = 1; k < n; k++) 'Δ$k'],
    rows: [
      for (var i = 0; i < n; i++)
        [fmt(p[i].$1), for (var k = 0; k < n; k++) i < n - k ? fmt(table[k][i]) : '']
    ],
    plot: Plot(poly, r.$1, r.$2, points: [...p, (at, value)]),
    warning: _outside(p, at),
  );
}

// ---------- Nonlinear equations ----------

(double, int) _stopping(Inputs input) {
  final tol = input.number('tol', 'tolerance');
  if (tol <= 0) throw MathError('Tolerance must be greater than 0.');
  return (tol, input.integer('max', 'max iterations', 1, 1000));
}

Solution _root(Expr f, double root, bool converged, List<String> steps,
    List<String> headers, List<List<String>> rows, double lo, double hi) {
  final pad = math.max((hi - lo).abs() * 0.25, 0.5);
  return Solution(
    answer: 'x ≈ ${fmt(root)}',
    value: root,
    steps: [...steps, 'After ${rows.length} iteration(s): x ≈ ${fmt(root)}'],
    headers: headers,
    rows: rows,
    plot: Plot(f.eval, math.min(lo, root) - pad, math.max(hi, root) + pad,
        points: [(root, f.eval(root))]),
    warning: converged ? null : 'Maximum iterations reached before the tolerance was met.',
  );
}

Solution _bisection(Inputs input) {
  final f = input.expr('f', 'f(x)');
  var a = input.number('a', 'a'), b = input.number('b', 'b');
  final (tol, max) = _stopping(input);
  if (a >= b) throw MathError('a must be less than b.');
  final start = (a, b);
  var fa = _f(f, a);
  final fb = _f(f, b);
  if (fa == 0 || fb == 0) {
    final root = fa == 0 ? a : b;
    return _root(f, root, true, ['An endpoint is already a root.'], ['x', 'f(x)'], [[fmt(root), '0']], a, b);
  }
  if (fa.sign == fb.sign) {
    throw MathError('f(a) and f(b) must have opposite signs. Here f(a) = ${fmt(fa)}, f(b) = ${fmt(fb)}.');
  }
  final rows = <List<String>>[];
  var c = a, done = false;
  for (var k = 1; k <= max && !done; k++) {
    c = (a + b) / 2;
    final fc = _f(f, c), error = (b - a) / 2;
    rows.add(['$k', fmt(a), fmt(b), fmt(c), fmt(fc), fmt(error)]);
    done = fc == 0 || error < tol;
    if (fa.sign == fc.sign) {
      a = c;
      fa = fc;
    } else {
      b = c;
    }
  }
  return _root(f, c, done, [
    'f(a)·f(b) < 0, so a root lies in [${fmt(start.$1)}, ${fmt(start.$2)}]',
    'c = (a + b)/2; keep the half where the sign changes',
    'Stop when (b − a)/2 < ${fmt(tol)}',
  ], ['k', 'a', 'b', 'c', 'f(c)', 'error'], rows, start.$1, start.$2);
}

/// Shared loop for fixed-point, Newton-Raphson and secant.
(double, bool, List<List<String>>) _iterate(double x0, double tol, int max,
    double Function(double x) next, List<String> Function(double x) columns) {
  var x = x0, done = false;
  final rows = <List<String>>[];
  for (var k = 1; k <= max && !done; k++) {
    final cols = columns(x);
    final y = next(x);
    if (!y.isFinite || y.abs() > 1e12) throw MathError('The method diverged at iteration $k. Try another initial guess.');
    final error = (y - x).abs();
    rows.add(['$k', ...cols, fmt(y), fmt(error)]);
    x = y;
    done = error < tol;
  }
  return (x, done, rows);
}

Solution _fixedPoint(Inputs input) {
  final g = input.expr('g', 'g(x)');
  final x0 = input.number('x0', 'x₀');
  final (tol, max) = _stopping(input);
  final slope = (_f(g, x0 + 1e-6) - _f(g, x0 - 1e-6)) / 2e-6;
  final (x, done, rows) = _iterate(x0, tol, max, (x) => _f(g, x), (x) => [fmt(x)]);
  final gap = Bin('-', g, VarX()); // plot g(x) − x, zero at the fixed point
  return _root(gap, x, done, [
    'xₖ₊₁ = g(xₖ), starting at x₀ = ${fmt(x0)}',
    '|g′(x₀)| ≈ ${fmt(slope.abs())} ${slope.abs() < 1 ? '< 1, convergence is likely' : '≥ 1, convergence is not guaranteed'}',
    'Stop when |xₖ₊₁ − xₖ| < ${fmt(tol)} (the graph shows g(x) − x)',
  ], ['k', 'xₖ', 'xₖ₊₁', 'error'], rows, math.min(x0, x), math.max(x0, x));
}

Solution _newton(Inputs input) {
  final f = input.expr('f', 'f(x)');
  final x0 = input.number('x0', 'x₀');
  final (tol, max) = _stopping(input);
  final typed = (input.values['df'] ?? '').trim().isEmpty ? null : input.expr('df', 'f′(x)');
  double df(double x) => typed != null ? _f(typed, x) : (_f(f, x + 1e-6) - _f(f, x - 1e-6)) / 2e-6;
  double next(double x) {
    final y = _f(f, x);
    if (y == 0) return x;
    final d = df(x);
    if (d.abs() < 1e-12) throw MathError('f′(x) is zero at x = ${fmt(x)}. Try another initial guess.');
    return x - y / d;
  }

  final (x, done, rows) = _iterate(x0, tol, max, next, (x) => [fmt(x), fmt(_f(f, x)), fmt(df(x))]);
  return _root(f, x, done, [
    'xₖ₊₁ = xₖ − f(xₖ) / f′(xₖ), starting at x₀ = ${fmt(x0)}',
    typed == null ? 'f′(x) left empty: estimated numerically' : 'f′(x) as you entered it',
    'Stop when |xₖ₊₁ − xₖ| < ${fmt(tol)}',
  ], ['k', 'xₖ', 'f(xₖ)', 'f′(xₖ)', 'xₖ₊₁', 'error'], rows, math.min(x0, x), math.max(x0, x));
}

Solution _secant(Inputs input) {
  final f = input.expr('f', 'f(x)');
  final x0 = input.number('x0', 'x₀');
  var previous = input.number('x0', 'x₀');
  final x1 = input.number('x1', 'x₁');
  final (tol, max) = _stopping(input);
  if (x0 == x1) throw MathError('x₀ and x₁ must be different.');
  double next(double x) {
    final y = _f(f, x);
    if (y == 0) return x;
    final d = y - _f(f, previous);
    if (d == 0) throw MathError('f(xₖ) = f(xₖ₋₁), so the secant line is flat. Change the guesses.');
    final result = x - y * (x - previous) / d;
    previous = x;
    return result;
  }

  final (x, done, rows) = _iterate(x1, tol, max, next, (x) => [fmt(previous), fmt(x), fmt(_f(f, x))]);
  return _root(f, x, done, [
    'xₖ₊₁ = xₖ − f(xₖ)(xₖ − xₖ₋₁) / (f(xₖ) − f(xₖ₋₁))',
    'Start: x₀ = ${fmt(x0)}, x₁ = ${fmt(x1)}',
    'Stop when |xₖ₊₁ − xₖ| < ${fmt(tol)}',
  ], ['k', 'xₖ₋₁', 'xₖ', 'f(xₖ)', 'xₖ₊₁', 'error'], rows, math.min(x0, x1), math.max(x0, x1));
}

// ---------- Curve fitting (least squares) ----------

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

Solution _fit(Inputs input, {required bool exponential}) {
  final data = input.data(2, 50);
  final degree = exponential ? 1 : input.integer('m', 'degree m', 1, 5);
  if (data.map((e) => e.$1).toSet().length <= degree) {
    throw MathError('A degree $degree fit needs at least ${degree + 1} different x values.');
  }
  if (exponential && data.any((e) => e.$2 <= 0)) throw MathError('An exponential fit needs every y > 0.');
  final ys = [for (final e in data) exponential ? math.log(e.$2) : e.$2];
  double powerSum(int k) => data.fold(0.0, (s, e) => s + math.pow(e.$1, k));
  double momentSum(int k) {
    var s = 0.0;
    for (var i = 0; i < data.length; i++) {
      s += math.pow(data[i].$1, k) * ys[i];
    }
    return s;
  }

  final system = [
    for (var r = 0; r <= degree; r++)
      [for (var c = 0; c <= degree; c++) powerSum(r + c), momentSum(r)]
  ];
  final equations = [
    for (var r = 0; r <= degree; r++)
      '${[for (var c = 0; c <= degree; c++) '${fmt(system[r][c])}·a$c'].join(' + ')} = ${fmt(system[r][degree + 1])}'
  ];
  final c = _solveLinear(system);
  double model(double x) {
    var s = 0.0;
    for (var k = 0; k < c.length; k++) {
      s += c[k] * math.pow(x, k);
    }
    return exponential ? math.exp(s) : s;
  }

  final mean = data.fold(0.0, (s, e) => s + e.$2) / data.length;
  final total = data.fold(0.0, (s, e) => s + math.pow(e.$2 - mean, 2));
  final residual = data.fold(0.0, (s, e) => s + math.pow(e.$2 - model(e.$1), 2));
  final r2 = total == 0 ? 1.0 : 1 - residual / total;
  final equation = exponential
      ? 'y = ${fmt(math.exp(c[0]))} · e^(${fmt(c[1])}x)'
      : 'y = ${[for (var k = 0; k < c.length; k++) '(${fmt(c[k])})${k == 0 ? '' : k == 1 ? 'x' : 'x^$k'}'].join(' + ')}';
  final r = _range(data);
  return Solution(
    answer: equation,
    value: model(data.first.$1),
    steps: [
      exponential ? 'Take Y = ln y, then fit Y = a0 + a1·x  (a = e^a0, b = a1)' : 'Fit y = a0 + a1·x + … + aₘ·xᵐ',
      'Normal equations:',
      ...equations,
      'Solution: ${[for (var k = 0; k < c.length; k++) 'a$k = ${fmt(c[k])}'].join(', ')}',
      equation,
      'R² = ${fmt(r2)}',
    ],
    headers: ['x', 'y', 'fitted y', 'residual'],
    rows: [for (final e in data) [fmt(e.$1), fmt(e.$2), fmt(model(e.$1)), fmt(e.$2 - model(e.$1))]],
    plot: Plot(model, r.$1, r.$2, points: data),
  );
}

// ---------- Registry: add a method here and it appears in the app ----------

const _integral = <TNode>[
  TIntegral(),
  TRow([TText('n ='), TSlot('n', 'number')]),
];
const _points = <TNode>[TPoints()];
const _interpolation = <TNode>[TPoints(), TRow([TText('P('), TSlot('x', 'x', math: true), TText(') = ?')])];
const _stop = TRow([TText('tol ='), TSlot('tol', 'tolerance'), TText('max ='), TSlot('max', 'iterations')]);
const _fx = TRow([TSlot('f', 'f(x)', math: true), TText('= 0')]);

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
      template: const [_fx, TRow([TText('x ∈ ['), TSlot('a', 'a', math: true), TText(','), TSlot('b', 'b', math: true), TText(']')]), _stop],
      defaults: const {'f': 'x^3-x-2', 'a': '1', 'b': '2', 'tol': '0.0001', 'max': '50'}),
  Method(category: 'Nonlinear', name: 'Fixed point', solve: _fixedPoint,
      template: const [TRow([TText('x ='), TSlot('g', 'g(x)', math: true)]), TRow([TText('x₀ ='), TSlot('x0', 'x₀', math: true)]), _stop],
      defaults: const {'g': 'cos(x)', 'x0': '0.5', 'tol': '0.0001', 'max': '50'}),
  Method(category: 'Nonlinear', name: 'Newton-Raphson', solve: _newton,
      template: const [_fx, TRow([TText('f′(x) ='), TSlot('df', 'optional', math: true)]), TRow([TText('x₀ ='), TSlot('x0', 'x₀', math: true)]), _stop],
      defaults: const {'f': 'x^3-x-2', 'df': '3x^2-1', 'x0': '1.5', 'tol': '0.0001', 'max': '50'}),
  Method(category: 'Nonlinear', name: 'Secant', solve: _secant,
      template: const [_fx, TRow([TText('x₀ ='), TSlot('x0', 'x₀', math: true), TText('x₁ ='), TSlot('x1', 'x₁', math: true)]), _stop],
      defaults: const {'f': 'x^3-x-2', 'x0': '1', 'x1': '2', 'tol': '0.0001', 'max': '50'}),
  Method(category: 'Curve fitting', name: 'Polynomial', solve: (i) => _fit(i, exponential: false),
      template: const [TPoints(), TRow([TText('degree m ='), TSlot('m', '1')])],
      defaults: const {'m': '2'}, points: _fitSample),
  Method(category: 'Curve fitting', name: 'Exponential', solve: (i) => _fit(i, exponential: true),
      template: _points, points: _fitSample),
];
