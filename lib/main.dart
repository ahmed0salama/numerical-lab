import 'package:flutter/material.dart';
import 'math_block.dart';
import 'methods.dart';
import 'results.dart';
import 'theme.dart';

void main() => runApp(const NumericalApp());

class NumericalApp extends StatelessWidget {
  const NumericalApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Numerical Lab',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        home: const HomePage(),
      );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  Method method = methods.first;
  final Map<Method, (Map<String, String>, List<List<String>>)> saved = {};
  Solution? solution;
  String? error;
  int generation = 0; // bumped to rebuild the slots after a reset

  (Map<String, String>, List<List<String>>) get inputs => saved.putIfAbsent(
      method, () => (Map.of(method.defaults), [for (final p in method.points) List.of(p)]));

  void clearResult() {
    solution = null;
    error = null;
  }

  void select(Method m) => setState(() {
        method = m;
        clearResult();
      });

  void solve() {
    FocusScope.of(context).unfocus();
    setState(() {
      clearResult();
      try {
        solution = method.solve(Inputs(inputs.$1, inputs.$2));
      } on MathError catch (e) {
        error = e.message;
      }
    });
  }

  Widget pills<T>(List<T> items, T selected, String Function(T) label, ValueChanged<T> onTap) => Wrap(
        spacing: 8,
        runSpacing: 8,
        alignment: WrapAlignment.center,
        children: [
          for (final item in items)
            item == selected
                ? FilledButton(onPressed: () => onTap(item), child: Text(label(item)))
                : OutlinedButton(onPressed: () => onTap(item), child: Text(label(item))),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final phone = MediaQuery.sizeOf(context).width <= 734;
    final categories = methods.map((m) => m.category).toSet().toList();
    final values = inputs;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 44,
        backgroundColor: t.card,
        scrolledUnderElevation: 0,
        title: Text('Numerical Lab', style: body(t.ink, size: 14, weight: FontWeight.w600)),
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: phone ? 32 : 48),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 980),
            child: Column(children: [
              Text('Solve it the way you write it.',
                  textAlign: TextAlign.center,
                  style: body(t.ink, size: phone ? 28 : 40, weight: FontWeight.w600).copyWith(height: 1.1)),
              const SizedBox(height: 24),
              pills<String>(categories, method.category, (c) => c,
                  (c) => select(methods.firstWhere((m) => m.category == c))),
              const SizedBox(height: 16),
              pills<Method>(methods.where((m) => m.category == method.category).toList(), method,
                  (m) => m.name, select),
              const SizedBox(height: 24),
              Card18(
                child: Column(children: [
                  MathBlock(
                    key: ValueKey('${method.name}-$generation'),
                    method: method,
                    values: values.$1,
                    points: values.$2,
                    onChanged: ({bool rebuild = false}) {
                      if (rebuild || solution != null || error != null) setState(clearResult);
                    },
                  ),
                  const SizedBox(height: 16),
                  const Keypad(),
                  const SizedBox(height: 24),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Semantics(
                        liveRegion: true,
                        child: Text('⚠ $error', textAlign: TextAlign.center, style: body(t.error)),
                      ),
                    ),
                  Wrap(spacing: 12, runSpacing: 12, children: [
                    FilledButton(onPressed: solve, child: const Text('Solve')),
                    OutlinedButton(
                      onPressed: () => setState(() {
                        saved.remove(method);
                        generation++;
                        clearResult();
                      }),
                      child: const Text('Reset example'),
                    ),
                  ]),
                ]),
              ),
              if (solution != null) Results(solution!),
            ]),
          ),
        ),
      ),
    );
  }
}
