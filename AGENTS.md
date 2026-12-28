# Working on this repository

The active code is in `love-logic_new_project/`, published as `@butterfill/awfol`. `ui_components/` is the old editor for tree proofs, kept for reference until there is a new one: it is not used, so do not copy from it or be misled by it in searches. (Other old code was deleted, but is in the git history.)

If you want to use the package rather than change it, read `love-logic_new_project/README-awfol-library-AGENTS.md` instead.

Run commands from `love-logic_new_project/`. `npm test` takes a few seconds; `npm run test:all` is what GitHub Actions runs. See `docs/testing.md` there before adding tests, and for how to compare two builds on the same inputs before a refactor.

## Do not change which proofs are accepted

Whether a proof is accepted, and which sentences can be parsed, may only change with the maintainer's agreement. This holds even where the code differs from a textbook: differences may be deliberate, or may need discussing with lecturers. If you find one, report it with an example proof.

Do not remove anything from the public API because it looks unused here: applications use it. (`tree` was once left out of the package for this reason.) Use `types/index.d.ts` for the supported API and the package guide for what each verdict establishes. Preserve the bare tree format, stored sentence syntax, verification results and diagnostic text. The export checks in `test-package/public-api.test.mjs` cover names, not all behavior. If you change what a function accepts or returns, update `types/index.d.ts` and `test-package/usage.test.mjs`.

## Expressions

A sentence is a tree of plain objects. `ExpressionParts` in `types/index.d.ts` describes every part. Terms, boxes and substitutions are nodes too.

- **Three kinds of variable.** `variable` is a variable of the logic (`x`). `expression_variable` (`φ`) and `term_metavariable` (`α`, `τ`) are metavariables, which occur in patterns.
- **Methods are added by `fol._decorate`**, to every node. The functions in `util`, `match`, `substitute`, `normal_form` and `op` take and return plain nodes, so decorate a result before calling methods on it. The methods themselves return decorated expressions, except that the values in what `findMatches` returns are plain.
- **Identity ignores how a sentence was written.** `areIdenticalExpressions` does not compare `symbol` or `location`, and `cloneExpression` drops them.
- **Adding an attribute to nodes** means adding it to `PARTS` or `VALUES` in `util.coffee`. Otherwise it is silently ignored when walking, comparing and cloning.

### Mutation

The methods on expressions do not modify them, except `delExtraneousProperties` (and `walk`, if its callback does). Keep it that way: rules are parsed once and their patterns reused for every proof.

Internally, `util.walkMutate` and anything built on it modifies its argument. Clone first, as `match.apply` does. Expressions can share parts: `negate` does not clone, so changing one in place may change another.

`walkMutate` tells its callback where it is (in a box, in a substitution, ...) with a second argument, `position`.

### Matching and substitution

`match.find(expression, pattern, matches)` returns a new map from metavariables to nodes, or `false`. It does not modify `matches`. An empty map is a successful match, so compare with `false`.

- **A substitution in a pattern is optional at each place.** `φ[α-->β]` is matched by the result of replacing any, all or none of the occurrences of `α`. Rules like identity elimination need this.
- **`[α-->null]` means that `α` must not occur.** Applying it where `α` does occur gives `null`.
- **A substitution for a variable stops at a quantifier binding that variable.** Nothing in `match` prevents a variable being captured when it is substituted into the scope of a quantifier; `proofs/rule.coffee` checks for this (`isCapturedBySubstitution`).
- **Order matters.** `C` is an instance of `A[A-->B,B-->C]` but not of `A[B-->C,A-->B]`.

## Proofs

`proof.parse` builds a tree of blocks (a proof and its subproofs) and lines, then each of these adds something to it, in this order:

1. `block_parser`: blocks, lines, dividers, blank lines; `prev`, `next`, `parent`
2. `add_line_numbers`: `number`
3. `add_justification`: `justification`, and methods for finding cited lines
4. `add_sentences`: `sentence` or `sentenceErrors`
5. `add_status`: `status`, which holds messages for the user
6. `add_verification`: `verify`

If the layout or numbering is wrong, `proof.parse` returns a message instead of a proof. If a sentence or justification cannot be parsed, it returns a proof in which that line will not verify.

`line.verify()` starts afresh each time. It checks, stopping at the first failure:

1. the sentence and justification were parsed;
2. the rule set's `generalRequirements`, such as no free variables;
3. each cited line or subproof exists and can be cited from here;
4. at least one form of the rule named accepts the line (`rule.match`).

`rule.match` relies on the earlier steps. It does not look at which rule was named, nor whether lines can be cited. It returns the matches, and any messages for the user, without changing the line: keep it that way. (`rule.check` calls `rule.match` and records the results.) When a rule is used successfully, it is added with the matches to `line.rulesChecked`, which the rules for trees use.

`{treeProof:true}` only allows duplicate labels. `proof.verify()` always defaults to natural deduction. For trees, `proofs/tree_proof.coffee` converts nodes to numbered text and calls the parsed root’s `verifyTree()` in `add_verification`. That checks lines with tree rules, then branch structure, splits and ticks. A correct partial tree can still have unfinished branches.

### Rules

Rules are declared in `proofs/*_rules.coffee`, one file per textbook. Write the patterns with the parser named in that file's call to `rule.setParser`, whatever the dialect.

`rule.from(A).and(B).to(C)` requires each of A and B to be met by a different citation, in any order. (One line can meet both if it is cited twice.) What one requirement matches constrains the others, so a metavariable stands for the same thing throughout. A rule can have alternative forms, given as a list or as `left` and `right`.

## Dialects

A sentence, proof or tree proof can be given a dialect when it is parsed (`{dialect: 'teller'}`). That dialect is then used for everything done with it, including anything derived from it (`clone`, `negate`, ...). Without one, the current dialect is consulted each time: when parsing, when writing and when verifying. So changing the current dialect changes how such proofs are checked and displayed.

The current dialect is global. In code which works with a sentence or proof, do not use it directly: use `line.getDialect()` or `block.getDialect()`, and pass `dialect` on to `fol._decorate`. Tests which set the current dialect must restore it.

## Dependencies

The package has none: the build fails if anything from `node_modules` is bundled. Tests and scripts may use development dependencies such as lodash. The browser bundle is not given polyfills, so avoid recent additions to JavaScript’s built-in methods (such as `.at`).

## CoffeeScript

Assigning to a variable in a function overwrites a variable of the same name at the top of the file, including imported modules. This caused a serious bug: a local `rule = ...` replaced the module `rule`. Check the names at the top of the file before naming a variable.

Parsers (`parser/*.js`, `proofs/justification_parser.js`) are generated from grammars. Edit the grammar, not the parser, then run `npm run build:parsers`.
