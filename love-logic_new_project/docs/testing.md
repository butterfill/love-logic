# Testing

Run `npm run test:all` from `love-logic_new_project` to run the Mocha suite, doctests, examples and package tests, as GitHub Actions does.

## Doctests

We validate runnable examples embedded in Markdown using fenced code blocks labeled `coffee doctest`.

How it works
- The validator scans all `docs/**/*.md` for blocks like:

```coffee doctest
fol = require './fol'
expr = fol.parse 'A and B'
console.log expr.toString()  #=> A ∧ B
```

- Each block is executed as a CoffeeScript file with `node -r coffeescript/register`.
- Lines ending with `#=> ...` are treated as expected substrings in stdout. The validator checks that stdout contains those substrings.
- Relative imports to `./fol` are automatically adjusted by the validator to resolve from the repository root during execution.

Guidelines
- Keep doctests minimal and deterministic. Prefer small, self-contained examples.
- Use `#=>` to assert important output. You can include multiple `#=>` lines to check several outputs.
- If an example depends on a specific dialect (e.g., logicbook, teller, forallx), set it explicitly within the block:

```coffee doctest
fol = require './fol'
fol.setDialect 'logicbook'
# ...
```

Run locally
- Validate docs: `npm run docs:test`
- Run examples: `npm run examples`

Extending assertions
- Currently, assertions check for expected substrings. If needed, we can upgrade to structured assertions by printing JSON and matching exact objects.

Coverage + quality snapshot
- Doctests are great at preventing drift in walkthrough-style documentation, but they only cover the scenarios we showcase. They do not exercise error paths or the full API surface.

## Mocha unit tests

We have a conventional Mocha + Chai suite in `test/*.coffee`. It is wired to the default `npm test` script and can be run in watch mode.

Run locally
- Mocha suite: `npm test`
- Watch mode: `npm run test:watch`

The most important tests
- `proofs/test/test.rules_semantics.coffee` checks every natural deduction rule in every dialect: each rule must accept at least one instance of its pattern. For each accepted sample, the test searches for a countermodel with one or two objects. It generates steps from the rule patterns using a fixed set of substitutions and candidate conclusions. This bounded check does not establish soundness or textbook agreement. Tree rules have separate tests.
- `test/test.normal_form.coffee` checks normal forms and equivalence against every small model.
- `test-package/public-api.test.mjs` checks that the package provides what applications rely on.
- `test-package/usage.test.mjs` uses the package as an application would. It is also checked against the TypeScript declarations, so it fails if a declaration is wrong about something it uses.

Extending the suite
- Add a test only if it is informative or protects against a plausible mistake which the tests above would miss. Good candidates are bugs which have been fixed, and choices which validity does not settle (e.g. which valid steps a textbook’s rule does not allow).
- Follow the existing pattern of requiring the CoffeeScript sources and using `chai.assert`/`expect`.
- Every test should have a body: Mocha reports a title on its own as pending.
