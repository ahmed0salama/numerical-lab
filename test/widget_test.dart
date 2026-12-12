import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:numerical_lab/expression.dart';
import 'package:numerical_lab/main.dart';
import 'package:numerical_lab/math_block.dart';
import 'package:numerical_lab/methods.dart';
import 'package:numerical_lab/results.dart';

double solve(String name) {
  final m = methods.firstWhere((m) => m.name == name);
  return m.solve(Inputs(Map.of(m.defaults), m.points)).value;
}

double run(String name, Map<String, String> values, [List<List<String>>? points]) {
  final m = methods.firstWhere((m) => m.name == name);
  return m.solve(Inputs(values, points ?? m.points)).value;
}

void main() {
  test('integration', () {
    expect(solve('Trapezoidal'), closeTo(0.7842407666, 1e-8));
    expect(solve('Simpson 1/3'), closeTo(0.7853979452, 1e-8));
    expect(solve('Simpson 3/8'), closeTo(0.7853958624, 1e-8));
  });
  test('course model answers', () {
    expect(run('Trapezoidal', {'f': 'sqrt(sin(x))', 'a': '0', 'b': 'pi', 'n': '6'}), closeTo(2.238608, 1e-5));
    expect(solve('Bisection'), closeTo(0.56875, 1e-9));
    expect(run('Fixed point', {'g': 'cos(x)', 'x0': '1', 'count': '8'}), closeTo(0.750418, 1e-6));
    expect(solve('Newton-Raphson'), closeTo(0.547809, 1e-4));
    expect(solve('Secant'), closeTo(1.557146, 1e-5));
    expect(run('Divided difference', {'x': '0.75'}, [['-1', '3'], ['0', '-2'], ['0.5', '-0.375'], ['1', '3']]),
        closeTo(1.140625, 1e-6)); // matches the Lagrange polynomial through the same 4 points
    expect(run('Lagrange', {'x': '0'}, [['0', '2'], ['1', '3'], ['2', '12'], ['5', '147']]), closeTo(2, 1e-9));
  });
  test('differential equations (lecture example y\' = x^2 - y, y(0) = 1, h = 0.2)', () {
    expect(solve('Euler 1st order'), closeTo(0.5504, 1e-9)); // y(0.6), as on the board
    expect(run('Euler 2nd order', {'f': 'x^2-y', 'x0': '0', 'y0': '1', 'h': '0.2', 'xt': '0.2'}),
        closeTo(0.82, 1e-9)); // the board shows 0.78, but 1 - 0.2 + 0.02 = 0.82
    expect(solve('Euler 2nd order'), closeTo(0.608632, 1e-6));
    expect(run('Runge-Kutta 4', {'f': 'x^2-y', 'x0': '0', 'y0': '1', 'h': '0.2', 'xt': '0.2'}),
        closeTo(0.821273, 1e-6));
    expect(solve('Runge-Kutta 4'), closeTo(0.689688, 1e-6)); // y(0.4)
  });
  test('f prime of x^2 - y is 2x - x^2 + y', () {
    final d = totalDerivative(parseExpr('x^2-y')).total;
    expect(d.eval(0.2, 0.8), closeTo(2 * 0.2 - 0.04 + 0.8, 1e-12));
    expect(toTex(d), '2\\,x - {x}^{2} + y');
  });
  test('curve fitting starts at order 1', () {
    expect(methods.firstWhere((m) => m.name == 'Polynomial').defaults['order'], '1');
  });
  test('every example solves', () {
    for (final m in methods) {
      expect(solve(m.name).isFinite, isTrue, reason: m.name);
    }
  });
  testWidgets('one tap starts editing a field', (tester) async {
    await tester.pumpWidget(const NumericalApp());
    await tester.tap(find.byType(Slot).first);
    await tester.pump();
    await tester.pump();
    expect(find.byType(TextField), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus, isTrue);
  });
  for (final size in const [Size(360, 800), Size(1280, 800)]) {
    testWidgets('every method renders at ${size.width}', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      for (final m in methods) {
        final solution = m.solve(Inputs(Map.of(m.defaults), m.points));
        await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: Results(solution)))));
        expect(tester.takeException(), isNull, reason: m.name);
      }
      await tester.pumpWidget(const NumericalApp());
      await tester.ensureVisible(find.text('Solve'));
      await tester.tap(find.text('Solve'));
      await tester.pump();
      expect(find.text('Graph'), findsOneWidget);
    });
  }
}
