# Numerical Lab

Flutter app: numerical methods, entered as math blocks.

## Run (Flutter installed)
    flutter create --platforms=android,windows,web,ios --project-name numerical_lab .
    flutter pub get
    flutter test
    flutter run -d windows          # or an Android phone with USB debugging
    flutter build apk --release     # APK for the phone
    flutter build windows --release # needs Visual Studio "Desktop development with C++"

iOS builds need a Mac with Xcode.

## No Flutter installed
Upload this folder to a GitHub repository. The Actions tab builds the APK and the
Windows app and offers both as downloads.

## Files
- lib/methods.dart: templates, solvers and the method list
- lib/expression.dart: reads f(x)
- lib/math_block.dart: the math block, slots and keypad
- lib/results.dart: answer, graph, steps, table
- lib/theme.dart: DESIGN.md tokens

## Add a method
Write a solve function, then add one `Method(...)` entry with its template to the list
at the bottom of lib/methods.dart.
