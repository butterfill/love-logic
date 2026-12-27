# Blood engine for awfol

The supported integration is synchronous JavaScript with embedded WebAssembly. The package
ships the Wasm inside its ESM and browser bundles. Consumers need WebAssembly, TextEncoder
and TextDecoder. The modern API also uses structuredClone. Browser deployments must permit
Wasm compilation in their content security policy.

## Build and test locally

Install [Blood 0.0.25](https://github.com/anomalyco/blood/releases/tag/v0.0.25), Clang 16 or
newer and LLD. Keep the release's standard library store next to the executable. Put
`blood`, `clang` and `wasm-ld` on PATH. Blood is pre-alpha and the build checks its version.
From the directory containing package.json, run

```sh
npm ci
npm run test:all
```

- `npm test` exercises the original CoffeeScript as a reference.
- `npm run test:blood` builds the replacement, copies the same Mocha tests beside its
  modules in .build/cjs and runs them there. It also tests packaged imports and the browser global.
- `npm run test:all` includes both, the documentation examples and the standalone examples.
- For native checks, run `blood check`, `blood test` and `blood lint` in each of the six package
  directories below. These checks do not exercise the Wasm boundary.
- `npm run clean` removes the local bundle and compiler input cache.

## Review guide

| Directory | Responsibility | Main files |
| --- | --- | --- |
| syntax | Lexing, LR parsing, AST construction, diagnostics for five grammars | parser.blood, json.blood |
| semantics | World evaluation, variable stacks, identity and extensions | main.blood |
| patterns | Metavariable matching, optional substitutions, rewrite rules | patterns.blood, tree.blood |
| forms | Prenex conversion, simplification, sorting, comparison | normal_form.blood, ast.blood |
| blocks | Proof indentation, line classification and block structure | blocks.blood, lines.blood |
| deduction | Inference matching, subproofs, side conditions and tick checks | rule.blood, ast.blood |
| runtime | WebAssembly invocation and module wiring | runtime.cjs, install.cjs |

Each package exposes `dispatch(str) -> str` over JSON. The build adds an export in an isolated
copy of the package. The JavaScript caller owns both buffers and retries pure calls when the
output does not fit. The bridges handle callbacks, references and cyclic proof objects.

Some implementation is still shared with the original library. The JS host uses compiled
CoffeeScript for dialect registration, printing, walking and decorating expressions, proof
objects, line numbering, status messages, rule declarations, citation checks, rule selection
and branch orchestration. Justification syntax still uses the existing generated Jison parser.
The new engine replaces the formula parsers, evaluator, match, substitute, normal_form and
rule modules. The Block class retains its existing object model.

### Maintaining the tables

From the package root, regenerate parser tables with `node blood/syntax/tools/generate.cjs`.
The script reads the checked-in Jison parsers. Inspect grammar changes before updating
fixtures with `node blood/syntax/tools/goldens.cjs`. Generate the normalizer tables with
`node blood/forms/scripts/gen-rules.cjs`. The separate pattern rule definitions in
patterns/rules.blood use prefix notation.

To compare raw parser outputs and rejection messages with the original grammars, run
the following in blood/syntax. The final arguments select random cases per dialect and seed.

```sh
blood build syntax.cli.main -o /tmp/awfol-parser
node tools/compare.cjs /tmp/awfol-parser 6000 1
```

## Correctness and compatibility

The regression tests cover behavior that deliberately changed.

- Quantifier renaming now restores the enclosing binding after shadowing and reserves
  free names. Evaluation rejects an unbound variable after its quantifier has ended.
- Normalization handles NAND and NOR, and recognizes identity as atomic.
- Replacement rules compare arguments and truth values. Double negation cannot turn
  `¬¬Fa` into `Fb`.

The finite-model tests cover small domains and selected formulas. They cannot establish
general equivalence. The normal-form comparator remains a heuristic.

The root and /compat exports preserve the documented decorated API. The /modern entry
uses plain data, synchronous scoped dialect selection and structured proof results.
Copi has a formula grammar but no proof rules, so it remains outside the modern dialect list.
Use JSON-compatible worlds and expressions. Very deep trees can exceed JSON or Wasm stack
limits. Matcher results may be copies. Parse errors retain messages but omit Jison's internal
hash. Proof checks serialize a snapshot per rule application, which can be expensive on long
proofs. See [deduction](deduction/README.md) for custom-rule limitations and
[blocks](blocks/README.md) for error type differences.
