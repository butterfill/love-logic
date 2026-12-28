# Testing

Run `npm run test:all` from `love-logic_new_project` to run the Mocha suite, doctests and package tests, and to check that the parsers match their grammars, as GitHub Actions does.

## Doctests

Code blocks marked `coffee doctest` in `docs/**/*.md` are run as CoffeeScript, with `./` referring to `love-logic_new_project`. They must not throw, and must print the text following each `#=>`:

```coffee doctest
fol = require './fol'
fol.setDialect 'lpl'
expr = fol.parse 'A and B'
console.log expr.toString()  #=> A ∧ B
```

Set the dialect in each block which depends on it.

## Mocha unit tests

These are in `test/`, `parser/test/` and `proofs/test/`. Run them with `npm test`, or `npm run test:watch` to run them whenever a file changes.

The most important tests
- `proofs/test/test.rules_semantics.coffee` checks every natural deduction rule in every dialect: each rule must accept at least one instance of its pattern. For each accepted sample, the test searches for a countermodel with one or two objects. It generates steps from the rule patterns using a fixed set of substitutions and candidate conclusions. This bounded check does not establish soundness or textbook agreement. Tree rules have separate tests.
- `test/test.normal_form.coffee` checks normal forms and equivalence against every small model.
- `test-package/public-api.test.mjs` checks that the package provides what applications rely on.
- `test-package/usage.test.mjs` uses the package as an application would. It is also checked against the TypeScript declarations, so it fails if a declaration is wrong about something it uses.

Extending the suite
- Add a test only if it is informative or protects against a plausible mistake which the tests above would miss. Good candidates are bugs which have been fixed, and choices which validity does not settle (e.g. which valid steps a textbook’s rule does not allow).
- Follow the existing pattern of requiring the CoffeeScript sources and using `chai.assert`/`expect`.
- Every test should have a body: Mocha reports a title on its own as pending.

## Compare two builds locally

Before a refactor, save the self-contained ESM bundle from the baseline. Build each revision with its own lockfile.

```sh
npm ci
npm run build
baseline=$(mktemp -d)/index.mjs
cp dist/index.mjs "$baseline"
```

After the change, in the same shell, run the following from the package directory.

```sh
npm run build
AWFOL_BASELINE="$baseline" npm test -- --require ./scripts/compare.cjs
```

This optional Mocha hook collects distinct input strings from the current tests. It tries each in every proof dialect from the baseline and compares the two built packages. It checks parsing, printed output, free variables, evaluation in one example world, natural deduction verdicts and messages, and tree verification in LPL and Logic Book. Inputs include malformed proofs and examples written for other dialects.

A difference fails the run and prints one JSON object on stderr with the input and both outcomes. Inspect these before deciding whether a change is intentional. Equal results say nothing about untried inputs, calling sequences or whether both builds make the same mistake. Keep the countermodel checks and package tests.
