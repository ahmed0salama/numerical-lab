import 'dart:math' as math;

/// A parsed math expression in one variable: x.
sealed class Expr {
  double eval(double x);
  bool get usesX;
}

class Num extends Expr {
  Num(this.value, this.label);
  final double value;
  final String label;
  @override
  double eval(double x) => value;
  @override
  bool get usesX => false;
}

class VarX extends Expr {
  @override
  double eval(double x) => x;
  @override
  bool get usesX => true;
}

class Neg extends Expr {
  Neg(this.child);
  final Expr child;
  @override
  double eval(double x) => -child.eval(x);
  @override
  bool get usesX => child.usesX;
}

/// Parentheses typed by the user, kept so the display matches the input.
class Group extends Expr {
  Group(this.child);
  final Expr child;
  @override
  double eval(double x) => child.eval(x);
  @override
  bool get usesX => child.usesX;
}

class Bin extends Expr {
  Bin(this.op, this.left, this.right);
  final String op; // + - * / ^
  final Expr left, right;
  @override
  double eval(double x) {
    final l = left.eval(x), r = right.eval(x);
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
  double eval(double x) => _functions[name]!(arg.eval(x));
  @override
  bool get usesX => arg.usesX;
}

Expr parseExpr(String source) => _Parser(source).parse();

class _Parser {
  _Parser(String source) : tokens = _tokenize(source);
  final List<String> tokens;
  int i = 0;

  static const _names = [
    'asin', 'acos', 'atan', 'sinh', 'cosh', 'tanh', 'sqrt', 'sin', 'cos',
    'tan', 'exp', 'abs', 'log', 'ln', 'pi', 'x', 'e',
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
