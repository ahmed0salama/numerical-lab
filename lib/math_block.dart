import 'package:flutter/material.dart';
import 'expression.dart';
import 'methods.dart';
import 'theme.dart';

/// The slot that currently has focus, so the math keypad can type into it.
class ActiveSlot {
  static TextEditingController? controller;
  static ValueChanged<String>? onChanged;

  static void insert(String text) {
    final c = controller;
    if (c == null) return;
    final s = c.selection.isValid ? c.selection : TextSelection.collapsed(offset: c.text.length);
    final next = c.text.replaceRange(s.start, s.end, text);
    final caret = s.start + text.length - (text.endsWith('()') ? 1 : 0);
    c.value = TextEditingValue(text: next, selection: TextSelection.collapsed(offset: caret));
    onChanged?.call(next);
  }
}

/// An editable blank inside a formula. Shows typeset math until tapped.
class Slot extends StatefulWidget {
  const Slot({super.key, required this.value, required this.hint, required this.onChanged,
      this.math = false, this.small = false});
  final String value, hint;
  final ValueChanged<String> onChanged;
  final bool math, small;

  @override
  State<Slot> createState() => _SlotState();
}

class _SlotState extends State<Slot> {
  late final controller = TextEditingController(text: widget.value);
  final focus = FocusNode();
  bool editing = false;
  bool _hadFocus = false;

  @override
  void initState() {
    super.initState();
    // Leave edit mode only when focus is really lost. FocusNode also notifies
    // when it is merely attached, which used to cancel the first tap.
    focus.addListener(() {
      if (focus.hasFocus) {
        _hadFocus = true;
        ActiveSlot.controller = controller;
        ActiveSlot.onChanged = widget.onChanged;
      } else if (_hadFocus) {
        _hadFocus = false;
        if (mounted) setState(() => editing = false);
      }
    });
  }

  /// One tap: show the text field and give it focus once it is built.
  void _startEditing() {
    controller.selection = TextSelection.collapsed(offset: controller.text.length);
    setState(() => editing = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && editing) focus.requestFocus();
    });
  }

  @override
  void dispose() {
    if (ActiveSlot.controller == controller) ActiveSlot.controller = null;
    focus.dispose();
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final style = body(t.ink, size: widget.small ? 17 : 21);
    final box = BoxDecoration(
      color: Tokens.accent.withAlpha(20),
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: editing ? Tokens.accent : Colors.transparent, width: 2),
    );
    final constraints = BoxConstraints(minWidth: widget.small ? 56 : 72, minHeight: 44);

    if (editing) {
      return Container(
        decoration: box,
        constraints: constraints,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: IntrinsicWidth(
          child: TextField(
            controller: controller,
            focusNode: focus,
            autocorrect: false,
            enableSuggestions: false,
            textAlign: TextAlign.center,
            style: style,
            decoration: InputDecoration(border: InputBorder.none, isDense: true, hintText: widget.hint),
            // Tapping another blank must not shift the layout under the finger.
            onTapOutside: (_) {},
            onChanged: widget.onChanged,
          ),
        ),
      );
    }

    final text = controller.text.trim();
    Widget content = Text(text.isEmpty ? widget.hint : text,
        style: text.isEmpty ? style.copyWith(color: t.secondary) : style);
    if (widget.math && text.isNotEmpty) {
      try {
        content = MathView(parseExpr(text), style);
      } on FormatException {
        content = Text(text, style: style.copyWith(color: t.error));
      }
    }
    return Semantics(
      label: widget.hint,
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: _startEditing,
        child: Container(
          decoration: box,
          constraints: constraints,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Center(widthFactor: 1, heightFactor: 1, child: content),
        ),
      ),
    );
  }
}

/// Draws an expression like handwriting: stacked fractions, powers, roots.
class MathView extends StatelessWidget {
  const MathView(this.expr, this.style, {super.key});
  final Expr expr;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => _build(expr, style);

  static Expr _bare(Expr e) => e is Group ? e.child : e;

  Widget _build(Expr e, TextStyle s) {
    Widget text(String v) => Text(v, style: s);
    Widget row(List<Widget> c) => Row(mainAxisSize: MainAxisSize.min, children: c);
    Widget parens(Widget c) => row([text('('), c, text(')')]);
    switch (e) {
      case Num():
        return text(e.label);
      case VarX():
        return Text('x', style: s.copyWith(fontStyle: FontStyle.italic));
      case VarY():
        return Text('y', style: s.copyWith(fontStyle: FontStyle.italic));
      case Neg():
        return row([text('−'), _build(e.child, s)]);
      case Group():
        return parens(_build(e.child, s));
      case Call():
        if (e.name == 'sqrt') {
          return row([
            text('√'),
            Container(
              decoration: BoxDecoration(border: Border(top: BorderSide(color: s.color!, width: 1.2))),
              child: _build(e.arg, s),
            ),
          ]);
        }
        if (e.name == 'abs') return row([text('|'), _build(e.arg, s), text('|')]);
        return row([text(e.name), parens(_build(e.arg, s))]);
      case Bin():
        if (e.op == '/') {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: IntrinsicWidth(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Center(child: _build(_bare(e.left), s)),
                Container(height: 1.2, color: s.color),
                Center(child: _build(_bare(e.right), s)),
              ]),
            ),
          );
        }
        if (e.op == '^') {
          return Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            _build(e.left, s),
            Transform.translate(
              offset: const Offset(0, -4),
              child: _build(_bare(e.right), s.copyWith(fontSize: s.fontSize! * 0.7)),
            ),
          ]);
        }
        final sign = switch (e.op) { '+' => ' + ', '-' => ' − ', _ => e.right is Num ? ' · ' : ' ' };
        return row([_build(e.left, s), text(sign), _build(e.right, s)]);
    }
  }
}

/// One card holding the whole problem, built from the method's template.
class MathBlock extends StatelessWidget {
  const MathBlock({super.key, required this.method, required this.values, required this.points,
      required this.onChanged});
  final Method method;
  final Map<String, String> values;
  final List<List<String>> points;
  /// Called after any edit. `rebuild` is true when rows are added or removed.
  final void Function({bool rebuild}) onChanged;

  @override
  Widget build(BuildContext context) => Column(
        children: [
          for (final node in method.template)
            Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: _scroll(_node(context, node))),
        ],
      );

  Widget _scroll(Widget child) => SingleChildScrollView(scrollDirection: Axis.horizontal, child: child);

  Widget _slot(String key, String hint, {bool math = false, bool small = false}) => Slot(
        key: ValueKey(key),
        value: values[key] ?? '',
        hint: hint,
        math: math,
        small: small,
        onChanged: (v) {
          values[key] = v;
          onChanged();
        },
      );

  Widget _node(BuildContext context, TNode node) {
    final t = Tokens.of(context);
    final style = body(t.ink, size: 21);
    Widget spaced(Widget w) => Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: w);
    switch (node) {
      case TText():
        return spaced(Text(node.text, style: style));
      case TSlot():
        return spaced(_slot(node.key, node.hint, math: node.math));
      case TRow():
        return Row(mainAxisSize: MainAxisSize.min, children: [for (final c in node.children) _node(context, c)]);
      case TIntegral():
        return Row(mainAxisSize: MainAxisSize.min, children: [
          Column(mainAxisSize: MainAxisSize.min, children: [
            _slot('b', 'b', math: true, small: true),
            Text('∫', style: body(t.ink, size: 72, weight: FontWeight.w400).copyWith(height: 1.1)),
            _slot('a', 'a', math: true, small: true),
          ]),
          const SizedBox(width: 8),
          _slot('f', 'f(x)', math: true),
          spaced(Text('dx', style: style.copyWith(fontStyle: FontStyle.italic))),
        ]);
      case TPoints():
        return _pointsTable(context);
    }
  }

  Widget _pointsTable(BuildContext context) {
    final t = Tokens.of(context);
    Widget label(String s) => SizedBox(width: 44, height: 44, child: Center(child: Text(s, style: body(t.secondary))));
    Widget cell(int i, int j) => Padding(
          padding: const EdgeInsets.all(3),
          child: Slot(
            key: ValueKey('${identityHashCode(points[i])}-$j'),
            value: points[i][j],
            hint: j == 0 ? 'x' : 'y',
            small: true,
            onChanged: (v) {
              points[i][j] = v;
              onChanged();
            },
          ),
        );
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Row(mainAxisSize: MainAxisSize.min, children: [
        Column(children: [label('x'), label('y')]),
        for (var i = 0; i < points.length; i++)
          Column(key: ObjectKey(points[i]), children: [
            cell(i, 0),
            cell(i, 1),
            IconButton(
              tooltip: 'Remove point ${i + 1}',
              icon: const Icon(Icons.close, size: 18),
              onPressed: points.length <= 2
                  ? null
                  : () {
                      points.removeAt(i);
                      onChanged(rebuild: true);
                    },
            ),
          ]),
        IconButton(
          tooltip: 'Add point',
          icon: const Icon(Icons.add_circle_outline),
          onPressed: () {
            points.add(['', '']);
            onChanged(rebuild: true);
          },
        ),
      ]),
    ]);
  }
}

class Keypad extends StatelessWidget {
  const Keypad({super.key});

  static const _keys = {
    'x': 'x', 'y': 'y', 'x²': '^2', 'xⁿ': '^', 'a/b': '/', '√': 'sqrt()', 'sin': 'sin()', 'cos': 'cos()',
    'tan': 'tan()', 'cot': 'cot()', 'ln': 'ln()', 'log': 'log()', 'eˣ': 'e^', 'π': 'pi', '( )': '()',
  };

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final buttons = [
      for (final key in _keys.entries)
        TextButton(
          style: TextButton.styleFrom(
              minimumSize: const Size(48, 44),
              backgroundColor: t.canvas,
              foregroundColor: t.ink,
              shape: const StadiumBorder()),
          onPressed: () => ActiveSlot.insert(key.value),
          child: Text(key.key),
        ),
    ];
    final phone = MediaQuery.sizeOf(context).width <= 734;
    return TextFieldTapRegion(
      child: Focus(
        canRequestFocus: false,
        descendantsAreFocusable: false,
        child: phone
            ? SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  for (final b in buttons) Padding(padding: const EdgeInsets.only(right: 6), child: b),
                ]),
              )
            : Wrap(spacing: 6, runSpacing: 6, alignment: WrapAlignment.center, children: buttons),
      ),
    );
  }
}
