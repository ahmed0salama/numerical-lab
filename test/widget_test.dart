import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:numerical_lab/main.dart';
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
        closeTo(1.263672, 1e-6));
    expect(run('Lagrange', {'x': '0'}, [['0', '2'], ['1', '3'], ['2', '12'], ['5', '147']]), closeTo(2, 1e-9));
  });
  test('every example solves', () {
    for (final m in methods) {
      expect(solve(m.name).isFinite, isTrue, reason: m.name);
    }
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
