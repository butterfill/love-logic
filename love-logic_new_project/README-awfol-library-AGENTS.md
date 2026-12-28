# Using `@butterfill/awfol`

This guide is for anyone, and any coding agent, using the package in an application. (To change the library itself, read `AGENTS.md` at the top of the repository.)

The package parses sentences of first-order logic, evaluates them, puts them in normal form and matches them against patterns. It also checks natural deduction (Fitch-style) proofs and tree proofs. The supported API is described in `types/index.d.ts` in the repository and `dist/index.d.ts` in the package. Other fields and methods on the returned objects are implementation details.

## What counts as a correct answer?

| Question | Check | What you still need to check |
| --- | --- | --- |
| Does a sentence parse? | `fol.parse(text, options)` returns an expression | The grammar also admits free variables and patterns for writing rules. Check any restrictions of the exercise. |
| Is a deduction correct? | After parsing, `theProof.verify()` returns `true` | Compare `getPremises()` and `getConclusion()` with the assigned problem. An empty proof has no failing steps. |
| Is a tree correct so far? | `root.verify().isCorrect` | Check the premises and whether the exercise requires closure or completion. |
| Are two expressions structurally identical? | `a.isIdenticalTo(b)` | Different structures may still be logically equivalent. |

A line can verify even if a cited step is wrong. Always check the whole proof. Use the returned verdict for decisions and the error text for display. A failed check can have an empty message.

## Before you start

1. **Specify the dialect.** It determines how sentences are read and written, and which rules of proof apply.
2. **`fol.parse` throws if it fails; `proof.parse` returns a string.** So do `tree.fromSequent`, `clone` on a proof and other functions which parse whole proofs.
3. **Call `verify()` before `listErrorMessages()`.** Until then, most mistakes are not listed.
4. **Having different normal forms does not show that sentences are not equivalent.** See [Normal forms](#normal-forms).
5. **Import from the package, not from its source files.** Avoid `fol._dialectManager` too, which is internal.

## Importing

```js
import { fol, proof, tree, symbols } from '@butterfill/awfol';
```

The package is ESM only and has no dependencies. `@butterfill/awfol/proofs` provides `proof`, `parseProof` and `tree`. `@butterfill/awfol/browser` provides the same as the main entry point. These ESM entry points share the current dialect within one loaded copy of the package. (In 1.2.0 and earlier, each had its own.)

For a web page without a bundler, `dist/browser/love-logic.global.min.js` sets `window.fol`, `proof`, `tree`, `symbols` and `loveLogic`. This standalone bundle has its own dialect setting.

## Dialects

| Dialect | Textbook | Examples of its notation | Tree proofs |
| --- | --- | --- | --- |
| `lpl` (default) | Language, Proof and Logic | `F(a) ∧ G(b)`, `A → B` | yes |
| `forallx` | forall x | `Fa & Gb`, `A → B` | no |
| `teller` | A Modern Formal Logic Primer | `Fa & Gb`, `A ⊃ B` | no |
| `logicbook` | The Logic Book | `Fa & Gb`, `A ⊃ B` | yes |

`fol.getAllDialectNamesAndDescriptions()` lists these four. The additional `copi` dialect supports sentences only. Its proof checks return false. All of them accept words and several symbols for connectives, such as `A and B`, `A & B` or `A ∧ B`.

You can specify a dialect when parsing:

```js
const expr = fol.parse('Fa & Gb', { dialect: 'teller' });
const theProof = proof.parse(proofText, { dialect: 'forallx' });
const treeProof = tree.decorateTreeProof(stored, { dialect: 'logicbook' });
```

What you get always uses that dialect, for writing, for checking and for anything derived from it, such as `theProof.clone()`. The dialect is not stored by `.toString()` or `.toBareTreeProof()`, so store it separately. An unknown dialect throws an error, even from `proof.parse`.

Otherwise, the current dialect is used. It is global. Changing it with `fol.setDialect('forallx')` also changes how existing sentences and proofs are written and checked, unless their dialect was specified. So in a server, or wherever several dialects are in use, specify the dialect.

To show a stored sentence in another dialect, use `fol.parseUsingSystemParser(text, { dialect })`. This reads the notation of `lpl` and writes in the dialect given. Treat the result as display text. Dialects that use single-letter predicates can print both `Cube(a)` and `Cylinder(a)` as `Ca`. Keep the original text and dialect for storage.

## Sentences

```js
try {
  const expr = fol.parse('exists x (Cube(x) and Large(x))', { dialect: 'lpl' });
  expr.toString();                          // ∃x(Cube(x) ∧ Large(x))
  expr.toString({ replaceSymbols: false }); // with the connectives as they were typed
  expr.getPredicates();                     // [{ name: 'Cube', arity: 1 }, { name: 'Large', arity: 1 }]
} catch (error) {
  // error.message describes the syntax error
}
```

`fol.parse` returns a tree of objects, each with methods. The most useful are `toString`, `clone`, `negate`, `getNames`, `getPredicates`, `getSentenceLetters`, `getFreeVariableNames`, `isIdenticalTo`, `evaluate` and `convertToPNFsimplifyAndSort`, and those for [patterns](#patterns). They do not change the sentence. `getNames` and `getSentenceLetters` may return duplicates.

`toString` also accepts `symbols`, such as `symbols.default`, to use other symbols.

### Evaluating

```js
const world = {
  domain: [1, 2, 3],
  names: { a: 1, b: 2 },
  predicates: { Cube: [[1]], Larger: [[1, 2]] }
};
fol.parse('Cube(a) and Larger(a,b)').evaluate(world); // true
```

Each predicate's extension is a list of tuples, even if it has one place. Evaluation short-circuits. It throws only if it reaches an undefined name or free variable. Missing sentence letters and predicate extensions count as false. Supply a nonempty domain for ordinary first-order semantics. The normal form simplifications assume one.

### Normal forms

`expr.convertToPNFsimplifyAndSort()` returns the sentence in prenex normal form, simplified and in a standard order. If two sentences have the same normal form, they are equivalent. The converse does not hold: `A` and `A or (A and B)` are equivalent but have different normal forms. `isPNFExpressionEquivalent` compares two sentences already in normal form, allowing for differences in their bound variables; it has the same limitation.

### Patterns

`φ`, `ψ` and `χ` stand for any sentence; `α`, `β` and `τ` stand for terms.

```js
const pattern = fol.parse('not not φ');
const matches = fol.parse('not not (A and B)').findMatches(pattern);
if (matches !== false) {
  fol.parse('φ').applyMatches(matches).toString(); // A ∧ B
}
```

`findMatches` returns `false` if there is no match. `{}` is a match, for a pattern without metavariables. The values in `matches` have no expression methods. You can pass earlier bindings as a second argument to `findMatches`. A success returns a fresh map, even when all bindings were already known.

## Proofs

```js
const theProof = proof.parse(`| A and B     // premise
|---
| A           // and elim 1
| B           // and elim 1
| B and A     // and intro 4,3`, { dialect: 'lpl' });

if (typeof theProof === 'string') {
  // The layout or numbering is wrong: this is a message for the user.
} else if (!theProof.verify()) {
  theProof.listErrorMessages();
}
```

- A justification follows `//` or at least three spaces.
- Subproofs are shown with `|` or by indentation. A line like `---` divides premises from what follows.
- Lines may be numbered (`1. A and B`). If not, they are numbered by position, counting dividers and blank lines: here, the lines after the divider are 3, 4 and 5. (So starting the text with a blank line would change the numbers.)
- A sentence or justification which cannot be parsed does not stop `proof.parse`. It is reported by `verify` and `listErrorMessages`.

`getPremises()` and `getConclusion()` return sentences (`getConclusion` may return `false`). `getLine(n)` returns the line at position `n` in the text, counting from 1, whatever number is written there; it has `verify()`, `getErrorMessage()` and `sentence`.

## Tree proofs

`tree.makeTreeProof(text, options)` creates a tree proof. Its `verify()` returns `{ isCorrect, errorMessages }`. For a closed tableau require both `isCorrect` and `areAllBranchesClosed()`. For a finished tableau that may have open branches require both `isCorrect` and `areAllBranchesClosedOrOpen()`. The branch queries inspect markers without validating their use. To store one, use `toBareTreeProof()`, and `tree.decorateTreeProof(stored, options)` to restore it. See [`docs/tree_proofs.md`](docs/tree_proofs.md). The package does not display tree proofs.

## Installing

The package is on GitHub Packages, which needs a token. In `.npmrc`:

```ini
@butterfill:registry=https://npm.pkg.github.com
//npm.pkg.github.com/:_authToken=YOUR_GITHUB_PAT
```

Then run `npm install @butterfill/awfol`.
