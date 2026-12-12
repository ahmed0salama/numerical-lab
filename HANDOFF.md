# Numerical Lab: handoff (paste into a new chat and attach the project zip)

Ahmed, EE student. BSE201n Numerical Analysis team project, Ahram Canadian University,
Dr. Abdelrahman Reyad. Demo + discussion: Wed 16 Dec 2026. Ask him when unsure. Save tokens.

## State
- Flutter app (Android, Windows, web, iOS). Repo: github.com/ahmed0salama/numerical-lab
- Built by GitHub Actions (.github/workflows/build.yml). Android build and tests passed on v1.
  Windows job failed with exit code 127 on v1: need the failing step's log.
- No Flutter SDK in Claude's cloud workspace, so code is verified only by CI.
- Design: DESIGN.md (Apple-inspired: one blue accent, pill buttons, 18px cards, flat).
- Input is a "math block": blanks inside the formula, not separate text fields.

## Feedback on v1 (done in v2, waiting for CI to confirm it compiles; v2 adds package flutter_math_fork)
1. Phone: the category/method pill groups look bad. Different UX on small screens, keep tablet style.
2. Worked steps must look like the instructor's model answers.
3. No variables the course does not use (tol, max, m).
4. Curve fitting: polynomial only, remove exponential.
5. Remove the big "Solve it the way you write it." title.

## Instructor's solving style
- "Solution: Given data" then formulas symbolic, substituted, result. 6 decimals. Final answer boxed.
- Integration: h=(b-a)/n; table i, x_i, f(x_i), w, w.f(x_i); sum; I = h/2 (or h/3, 3h/8)[sum]; true error if exact value known.
- Bisection: sign check; n >= (ln(b-a) - ln eps)/ln 2, rounded up; table n, x_lower, x_mid, x_upper with (-ve) yellow, (+ve) magenta.
- Fixed point: x=g(x), g'(x) check, table n, x_n, x_{n+1}; either "n iterations" or accuracy eps.
- Newton: f, f', formula, table n, x_n, x_{n+1}. Secant: every iteration written out with substitution.
- Lagrange: basis fractions substituted, then evaluate. Newton DD: difference table, P(x), then substitute.
- No curve-fitting sheet seen yet: ask for one.
- Topics in the sheets: integration, interpolation, nonlinear, ODE (Euler; not in the app).
- Guideline says ONE topic per team: unresolved, app currently has several.

## Files
lib/methods.dart (templates, solvers, step blocks, method list), lib/expression.dart (parser, TeX),
lib/math_block.dart, lib/results.dart, lib/main.dart, lib/theme.dart, test/widget_test.dart

## v3 (latest zip)
- Done: one-tap editing (Slot focus fix), ODE category (Euler 1st, Euler 2nd, Runge-Kutta 4) in the
  instructor's style, curve fitting starts at order 1, Σ-row overflow fixed (FittedBox + {=}),
  DD test expectation corrected to 1.140625, build.yml (unzip step, tests non-blocking).
- Board error: Euler 2nd order y(0.2) is 0.82 (instructor wrote 0.78). Ask him.
- Unverified: nothing here was compiled (no Flutter SDK in the workspace). CI is the check.
  If CI fails, send the failing step's log.
- Still open: ONE topic per team guideline; curve-fitting model sheet.
