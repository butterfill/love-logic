# Substitutions and matching

A pattern contains metavariables: `φ`, `ψ` and `χ` match any sentence; `α`, `β` and `τ` match terms.

```coffee doctest
fol = require './fol'
fol.setDialect 'lpl'
pattern = fol.parse 'φ arrow ψ'
matches = fol.parse('(A and B) arrow C').findMatches pattern
console.log Object.keys(matches).sort().join()   #=> φ,ψ
console.log fol.parse('ψ arrow φ').applyMatches(matches).toString()   #=> C → (A ∧ B)
console.log fol.parse('A or B').findMatches pattern   #=> false
```

`[α-->β]` replaces `α` with `β`:

```coffee doctest
fol = require './fol'
fol.setDialect 'lpl'
console.log fol.parse('(F(a) and G(a))[a-->b]').applySubstitutions().toString()   #=> F(b) ∧ G(b)
```

An empty set of matches is a success, so compare with `false`. `AGENTS.md` explains more about how matching and substitution behave.
