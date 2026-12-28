# Tree proofs

`tree` creates, checks and stores tree proofs (also called truth trees or semantic tableaux). It is part of the public API of the package:

```js
import { fol, tree } from '@butterfill/awfol';
```

All the package's entry points share the current dialect, so `fol.setDialect` also affects `tree` imported from `./proofs`. (In 1.2.0 and earlier, each entry point had its own.)

To use a dialect whatever the current one is, specify it when creating or restoring a tree proof: `tree.makeTreeProof(text, { dialect: 'logicbook' })`, and likewise for `decorateTreeProof` and `fromSequent`. It is not included in the data returned by `toBareTreeProof`.

With any dialect other than `logicbook` or `lpl`, `verify()` returns `isCorrect: false` and a message explaining that tree rules are required.

## Create and check

Each node is some lines of proof plus the branches which start where those lines end.

```coffee doctest
fol = require './fol'
fol.setDialect 'logicbook'
tree = require './proofs/tree_proof'
root = tree.makeTreeProof '''
  A or B   SM
  ~A       SM
  ~B       SM
'''
left = root.addChild 'A   ∨D 1\nX'
left.addSib 'B   ∨D 1\nX'
{isCorrect, errorMessages} = root.verify()
console.log "correct: #{isCorrect}"  #=> correct: true
console.log "closed: #{root.areAllBranchesClosed()}"  #=> closed: true
```

`X` marks a branch closed; `O` marks it open. The branch queries inspect these markers independently of verification. A lone premise can verify while the tree is unfinished. An incorrectly placed `X` can give `areAllBranchesClosed() === true` even though verification fails. Require both checks for a closed tableau.

Line numbers are added automatically: the lines of a branch are numbered from the end of the longest branch alongside its parent.

## Store and restore

`toBareTreeProof` returns plain data, `{proofText, id, depth, children}`. Use `decorateTreeProof` to get the methods back. Do not store the tree proof itself: nodes refer to their parents, so it cannot be converted to JSON.

Students' answers have been stored in this format since 2016, so it must not change.

```coffee doctest
fol = require './fol'
fol.setDialect 'logicbook'
tree = require './proofs/tree_proof'
root = tree.makeTreeProof 'A & ~A   SM\nA   &D 1\n~A   &D 1\nX'
stored = JSON.stringify root.toBareTreeProof()
restored = tree.decorateTreeProof JSON.parse(stored)
console.log "correct: #{restored.verify().isCorrect}"  #=> correct: true
```

## Convert to and from text

`toSequent` writes a tree proof as text, with branches as subproofs; `tree.fromSequent` does the reverse. `convertToSymbols` returns a new tree proof using the symbols of its dialect. Like `proof.parse`, `fromSequent` and `convertToSymbols` return a string (an error message) if the text cannot be parsed.

Once a node branches, any further lines must belong to its branches. `fromSequent` returns an error message if the text resumes at the parent level.

## Display

Displaying and editing tree proofs is up to the application. The code for this in the old `love-logic-server` is kept for reference in `ui_components/tree_proof/tree.coffee`; it is not part of the package.
