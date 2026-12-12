import 'package:flutter_test/flutter_test.dart';
import 'package:numerical_lab/main.dart';
import 'package:numerical_lab/methods.dart';

double solve(String name) {
  final m = methods.firstWhere((m) => m.name == name);
  return m.solve(Inputs(Map.of(m.defaults), m.points)).value;
}

void main() {
  test('integration', () {
    expect(solve('Trapezoidal'), closeTo(0.7842407666, 1e-8));
    expect(solve('Simpson 1/3'), closeTo(0.7853979452, 1e-8));
    expect(solve('Simpson 3/8'), closeTo(0.7853958624, 1e-8));
  });
  test('interpolation', () {
    expect(solve('Lagrange'), closeTo(9, 1e-9));
    expect(solve('Divided difference'), closeTo(9, 1e-9));
  });
  test('roots', () {
    for (final name in ['Bisection', 'Newton-Raphson', 'Secant']) {
      expect(solve(name), closeTo(1.52138, 1e-3), reason: name);
    }
    expect(solve('Fixed point'), closeTo(0.739085, 1e-3));
  });
  test('every example solves', () {
    for (final m in methods) {
      expect(solve(m.name).isFinite, isTrue, reason: m.name);
    }
  });
  testWidgets('app opens and solves', (tester) async {
    await tester.pumpWidget(const NumericalApp());
    await tester.ensureVisible(find.text('Solve'));
    await tester.tap(find.text('Solve'));
    await tester.pump();
    expect(find.textContaining('I ≈'), findsWidgets);
  });
}
