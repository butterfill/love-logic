# deduction

A Blood port of `proofs/rule.coffee`: applying rules of proof and verifying lines against them,
with the matching and substitution it needs from `match.coffee` and `substitute.coffee`.

| File | What it is |
|---|---|
| `main.blood` | `pub fn dispatch(input: str) -> str`, JSON in and out |
| `rule.blood` | rules, requirements, `.where` clauses, branch closing/opening, tick checks |
| `ast.blood` | expressions, matching, substitution |
| `index.cjs` | the JS bridge |
| `cli.blood`, `test/parity.cjs` | test harness only |

## Using it from JavaScript

```js
const rule = require('./blood/deduction/index.cjs')(call, { fol })
rule.setParser(dialectManager.getParser('awFOL'))
rule.from('φ arrow ψ').and('φ').to('ψ').check(line) // true or false
```

`call(plainObject)` is the WASM glue. It must synchronously JSON-encode its argument, run
`deduction.dispatch`, and return the decoded response, throwing if that is `{"error":"message"}`.

The second argument supplies the parser: `{ fol }` (the `fol.coffee` module) or `{ parse }`
(`(text, parser) => ast`). Without it, patterns must be ASTs. Tree rules need `{ fol }`, because
they use the helper methods it puts on expressions.

The object returned has the same exports as `proofs/rule.coffee`, and works on the same proof
objects. To switch over, export it in place of that module. The rule sets and
`add_verification.coffee` need no changes. `check` still sets `line.rulesChecked` and adds to
`line.status`.

## Requests

Every request has `op`, `line` (an item id) and `items`, the whole proof in document order. Ids are
positions in `items`, counting from 1. Expressions have the original AST shapes.

An item has `type`, `parent`, `prev`, `hasNext`, `number`, `sentence`, `premise`, `decomposable`,
`cites`, `blocks`, `citedBy`, `rulesChecked: [{rule, matches}]` and `tried`; a block has `content`
and `closed`.

| `op` | Also takes | Does |
|---|---|---|
| `check` | `rule: {id, name, from, to, where}`, `ticks` | `rule.check(line)` |
| `requirement` | `requirement`, `matches`, `ticks` | one requirement |
| `where` | `where`, `matches`, `ruleId` | one `.where` clause |
| `tickEverywhere`, `tickInLines` | `ticks`, `lines` | the two tick checks |
| `linesContain` | `lines`, `patterns`, `matches` | `linesContainPatterns` |
| `nameAbove` | `name` | `doesALineAboveContainThisName` |

The response is `{ok, matches?, messages: [{line, text, ifNone}]}`. It is `{need: id}` when a tick
check depends on a line that has not been verified: the bridge calls that line's `verifyTree()`
and asks again.

## Differences from rule.coffee

- **Replacement rules are stricter.** `rule.coffee` ignores predicate arguments and truth constants
  when comparing (it accepts `F(b)` from `F(a)` by any replacement rule). Here they must agree.
- `rulesChecked[].matches` always holds the matches. The original records `true` after
  `rule.replace` and `previousLineCitesSameLines`.
- "(you cited 1 line )" has lost its stray space.
- `rule.branch` works; the original calls a method that does not exist.
- The universal tick check skips a citing line that is not an instance of the rule, where the
  original throws. It no longer logs to the console.

Kept as it was: a line whose sentence could not be parsed matches any pattern in `contains` and in
the contradiction checks, and a single rule given to `allRulesAppliedInEveryBranch` outside a list
requires nothing.

## Limitations

- Custom JS checks work in `.where`, but not in `.from` or `.to`; custom tick checkers cannot be
  used with `openBranch`. Both throw.
- Not ported: parsing, `add_verification.coffee` (choosing the rule, checking citations, branching)
  and the rule set definitions. They stay in JavaScript.
- Each check sends the whole proof, so cost grows with proof length.
- Requests may nest at most 256 deep, which bounds how deeply a sentence can nest.

## Testing

```sh
blood test
blood build deduction.cli.main -o .blood/deduction-cli
node test/parity.cjs                    # existing proof tests, on Blood
node test/parity.cjs --original         # the same tests, on rule.coffee
```

Add `--dump=FILE` to either to record every line's verdict, messages and matches for `diff`.
