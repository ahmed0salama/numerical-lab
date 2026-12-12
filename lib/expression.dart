import 'dart:math' as math;

/// A parsed math expression in x (and y, for differential equations).
sealed class Expr {
  double eval(double x, [double y = 0]);
  bool get usesX;
  bool get usesY;
}

class Num extends Expr {
  Num(this.value, this.label);
  final double value;
  final String label;
  @override
  double eval(double x, [double y = 0]) => value;
  @override
  bool get usesX => false;
  @override
  bool get usesY => false;
}

class VarX extends Expr {
  @override
  double eval(double x, [double y = 0]) => x;
  @override
  bool get usesX => true;
  @override
  bool get usesY => false;
}

class VarY extends Expr {
  @override
  double eval(double x, [double y = 0]) => y;
  @override
  bool get usesX => false;
  @override
  bool get usesY => true;
}

class Neg extends Expr {
  Neg(this.child);
  final Expr child;
  @override
  double eval(double x, [double y = 0]) => -child.eval(x, y);
  @override
  bool get usesX => child.usesX;
  @override
  bool get usesY => child.usesY;
}

/// Parentheses typed by the user, kept so the display matches the input.
class Group extends Expr {
  Group(this.child);
  final Expr child;
  @override
  double eval(double x, [double y = 0]) => child.eval(x, y);
  @override
  bool get usesX => child.usesX;
  @override
  bool get usesY => child.usesY;
}

class Bin extends Expr {
  Bin(this.op, this.left, this.right);
  final String op; // + - * / ^
  final Expr left, right;
  @override
  double eval(double x, [double y = 0]) {
    final l = left.eval(x, y), r = right.eval(x, y);
    return switch (op) {
      '+' => l + r,
      '-' => l - r,
      '*' => l * r,
      '/' => l / r,
      _ => math.pow(l, r).toDouble(),
    };
  }

  @override
  bool get usesX => left.usesX || right.usesX;
  @override
  bool get usesY => left.usesY || right.usesY;
}

final Map<String, double Function(double)> _functions = {
  'sin': math.sin,
  'cos': math.cos,
  'tan': math.tan,
  'asin': math.asin,
  'acos': math.acos,
  'atan': math.atan,
  'sinh': (v) => (math.exp(v) - math.exp(-v)) / 2,
  'cosh': (v) => (math.exp(v) + math.exp(-v)) / 2,
  'tanh': (v) => (math.exp(2 * v) - 1) / (math.exp(2 * v) + 1),
  'cot': (v) => math.cos(v) / math.sin(v),
  'exp': math.exp,
  'ln': math.log,
  'log': (v) => math.log(v) / math.ln10,
  'sqrt': math.sqrt,
  'abs': (v) => v.abs(),
};

class Call extends Expr {
  Call(this.name, this.arg);
  final String name;
  final Expr arg;
  @override
  double eval(double x, [double y = 0]) => _functions[name]!(arg.eval(x, y));
  @override
  bool get usesX => arg.usesX;
  @override
  bool get usesY => arg.usesY;
}

Expr parseExpr(String source) => _Parser(source).parse();

class _Parser {
  _Parser(String source) : tokens = _tokenize(source);
  final List<String> tokens;
  int i = 0;

  static const _names = [
    'asin', 'acos', 'atan', 'sinh', 'cosh', 'tanh', 'sqrt', 'sin', 'cos',
    'tan', 'cot', 'exp', 'abs', 'log', 'ln', 'pi', 'x', 'y', 'e',
  ];

  static List<String> _tokenize(String s) {
    final text = s.toLowerCase().replaceAll('π', 'pi').replaceAll('√', 'sqrt').replaceAll('−', '-');
    final number = RegExp(r'\d+(\.\d*)?|\.\d+');
    final out = <String>[];
    var p = 0;
    while (p < text.length) {
      final c = text[p];
      if (c == ' ') {
        p++;
        continue;
      }
      final n = number.matchAsPrefix(text, p);
      if (n != null) {
        out.add(n.group(0)!);
        p = n.end;
        continue;
      }
      if ('+-*/^()'.contains(c)) {
        out.add(c);
        p++;
        continue;
      }
      final name = _names.where((w) => text.startsWith(w, p)).firstOrNull;
      if (name == null) throw FormatException('Unknown symbol "$c"');
      out.add(name);
      p += name.length;
    }
    return out;
  }

  String? get peek => i < tokens.length ? tokens[i] : null;

  Expr parse() {
    if (tokens.isEmpty) throw const FormatException('Empty expression');
    final e = _sum();
    if (peek != null) throw FormatException('Unexpected "$peek"');
    return e;
  }

  Expr _sum() {
    var e = _product();
    while (peek == '+' || peek == '-') {
      final op = tokens[i++];
      e = Bin(op, e, _product());
    }
    return e;
  }

  Expr _product() {
    var e = _unary();
    while (peek != null) {
      if (peek == '*' || peek == '/') {
        final op = tokens[i++];
        e = Bin(op, e, _unary());
      } else if (!'+-^)'.contains(peek!)) {
        e = Bin('*', e, _power()); // implicit: 2x, 3sin(x)
      } else {
        break;
      }
    }
    return e;
  }

  Expr _unary() {
    if (peek == '-') {
      i++;
      return Neg(_unary());
    }
    if (peek == '+') {
      i++;
      return _unary();
    }
    return _power();
  }

  Expr _power() {
    final base = _primary();
    if (peek != '^') return base;
    i++;
    return Bin('^', base, _unary());
  }

  Expr _primary() {
    final t = peek;
    if (t == null) throw const FormatException('Expression is incomplete');
    i++;
    if (t == '(') return Group(_closeParen());
    if (t == 'x') return VarX();
    if (t == 'y') return VarY();
    if (t == 'pi') return Num(math.pi, 'π');
    if (t == 'e') return Num(math.e, 'e');
    if (_functions.containsKey(t)) {
      if (peek != '(') throw FormatException('Write $t(...) with parentheses');
      i++;
      return Call(t, _closeParen());
    }
    final v = double.tryParse(t);
    if (v == null) throw FormatException('Unexpected "$t"');
    return Num(v, t);
  }

  Expr _closeParen() {
    final e = _sum();
    if (peek != ')') throw const FormatException('Missing ")"');
    i++;
    return e;
  }
}

/// The expression as TeX. With [at] (and [atY]), x (and y) are replaced by those
/// values, in parentheses unless [wrap] is false.
String toTex(Expr e, [String? at, String? atY, bool wrap = true]) {
  Expr bare(Expr v) => v is Group ? v.child : v;
  String go(Expr v) => toTex(v, at, atY, wrap);
  String put(String v) => wrap ? '($v)' : v;
  bool plain(Expr v) => (v is VarX && at != null) || (v is VarY && atY != null);
  return switch (e) {
    Num() => e.label == 'π' ? r'\pi' : e.label,
    VarX() => at == null ? 'x' : put(at),
    VarY() => atY == null ? 'y' : put(atY),
    Neg() => '-${go(e.child)}',
    Group() => plain(e.child) ? go(e.child) : '\\left(${go(e.child)}\\right)',
    Call() => () {
        final a = bare(e.arg);
        final inner = a is VarX && at != null ? at : (a is VarY && atY != null ? atY : go(a));
        return switch (e.name) {
          'sqrt' => '\\sqrt{$inner}',
          'abs' => '\\left|$inner\\right|',
          'exp' => 'e^{$inner}',
          'asin' => '\\sin^{-1}\\left($inner\\right)',
          'acos' => '\\cos^{-1}\\left($inner\\right)',
          'atan' => '\\tan^{-1}\\left($inner\\right)',
          _ => '\\${e.name}\\left($inner\\right)',
        };
      }(),
    Bin() => switch (e.op) {
        '/' => '\\frac{${go(bare(e.left))}}{${go(bare(e.right))}}',
        '^' => '{${go(e.left)}}^{${go(bare(e.right))}}',
        '*' => '${go(e.left)}${e.right is Num || (wrap && (at != null || atY != null)) ? r' \cdot ' : r'\,'}${go(e.right)}',
        _ => '${go(e.left)} ${e.op} ${go(e.right)}',
      },
  };
}

// ---------- Symbolic derivative (for Euler 2nd order) ----------

bool _isNum(Expr e, double v) => e is Num && e.value == v;
Expr _num(double v) => Num(v, v == v.roundToDouble() ? v.toInt().toString() : v.toString());
Expr _wrap(Expr e) => ((e is Bin && (e.op == '+' || e.op == '-')) || e is Neg) ? Group(e) : e;

Expr _neg(Expr a) {
  if (a is Num) return _num(-a.value);
  if (a is Neg) return a.child;
  return Neg(_wrap(a));
}

Expr _add(Expr a, Expr b) {
  if (_isNum(a, 0)) return b;
  if (_isNum(b, 0)) return a;
  if (b is Neg) return _sub(a, b.child);
  if (b is Num && b.value < 0) return _sub(a, _num(-b.value));
  return Bin('+', a, b);
}

Expr _sub(Expr a, Expr b) {
  if (_isNum(b, 0)) return a;
  if (_isNum(a, 0)) return _neg(b);
  if (b is Num && b.value < 0) return Bin('+', a, _num(-b.value));
  return Bin('-', a, _wrap(b));
}

Expr _mul(Expr a, Expr b) {
  if (_isNum(a, 0) || _isNum(b, 0)) return _num(0);
  if (_isNum(a, 1)) return b;
  if (_isNum(b, 1)) return a;
  if (_isNum(a, -1)) return _neg(b);
  if (_isNum(b, -1)) return _neg(a);
  if (a is Num && b is Num) return _num(a.value * b.value);
  return Bin('*', _wrap(a), _wrap(b));
}

Expr _div(Expr a, Expr b) {
  if (_isNum(a, 0)) return _num(0);
  if (_isNum(b, 1)) return a;
  return Bin('/', a, b);
}

Expr _pow(Expr a, double n) {
  if (n == 0) return _num(1);
  if (n == 1) return a;
  final plainBase = a is Num || a is VarX || a is VarY || a is Group || a is Call;
  return Bin('^', plainBase ? a : Group(a), _num(n));
}

/// Partial derivative of [e] with respect to x (or y). Throws FormatException
/// for functions it cannot differentiate.
Expr diff(Expr e, bool wrtX) {
  Expr d(Expr v) => diff(v, wrtX);
  bool constant(Expr v) => !(wrtX ? v.usesX : v.usesY);
  switch (e) {
    case Num():
      return _num(0);
    case VarX():
      return _num(wrtX ? 1 : 0);
    case VarY():
      return _num(wrtX ? 0 : 1);
    case Neg():
      return _neg(d(e.child));
    case Group():
      return d(e.child);
    case Bin():
      {
        final a = e.left, b = e.right;
        switch (e.op) {
          case '+':
            return _add(d(a), d(b));
          case '-':
            return _sub(d(a), d(b));
          case '*':
            return _add(_mul(d(a), b), _mul(a, d(b)));
          case '/':
            if (constant(b)) return _div(d(a), b);
            return _div(_sub(_mul(d(a), b), _mul(a, d(b))), _pow(b, 2));
          default:
            final power = b is Group ? b.child : b;
            if (power is Num) return _mul(_mul(power, _pow(a, power.value - 1)), d(a));
            if (constant(a) && constant(b)) return _num(0);
            if (constant(a)) {
              final ln = a is Num && a.label == 'e' ? _num(1) : Call('ln', a);
              return _mul(_mul(e, ln), d(b));
            }
            throw const FormatException('A variable exponent cannot be differentiated here');
        }
      }
    case Call():
      {
        final a = e.arg;
        if (constant(a)) return _num(0);
        final Expr outer = switch (e.name) {
          'sin' => Call('cos', a),
          'cos' => _neg(Call('sin', a)),
          'exp' => Call('exp', a),
          'ln' => _div(_num(1), a),
          'sqrt' => _div(_num(1), _mul(_num(2), Call('sqrt', a))),
          'tan' => _div(_num(1), _pow(Call('cos', a), 2)),
          _ => throw FormatException('${e.name} cannot be differentiated here'),
        };
        return _mul(outer, d(a));
      }
  }
}

/// Writes a sum as a flat list of terms: a - (b - c) becomes a - b + c.
Expr _flatten(Expr e) {
  final terms = <(bool, Expr)>[];
  void walk(Expr v, bool plus) {
    if (v is Group) {
      walk(v.child, plus);
    } else if (v is Bin && v.op == '+') {
      walk(v.left, plus);
      walk(v.right, plus);
    } else if (v is Bin && v.op == '-') {
      walk(v.left, plus);
      walk(v.right, !plus);
    } else if (v is Neg) {
      walk(v.child, !plus);
    } else {
      terms.add((plus, v));
    }
  }

  walk(e, true);
  final kept = [for (final t in terms) if (!_isNum(t.$2, 0)) t];
  if (kept.isEmpty) return _num(0);
  var out = kept.first.$1 ? kept.first.$2 : _neg(kept.first.$2);
  for (final t in kept.skip(1)) {
    out = t.$1 ? Bin('+', out, t.$2) : Bin('-', out, t.$2);
  }
  return out;
}

/// For y' = f(x, y): the partials, and f' = f_x + f_y * f written as one sum.
({Expr fx, Expr fy, Expr total}) totalDerivative(Expr f) {
  final fx = diff(f, true), fy = diff(f, false);
  return (fx: fx, fy: fy, total: _flatten(_add(fx, _mul(fy, f))));
}
