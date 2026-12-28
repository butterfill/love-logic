# Proofs (Fitch-style)

Parse and verify Fitch-style natural deduction proofs.

```coffee doctest
fol = require './fol'
fol.setDialect 'lpl'
proof = require './proofs/proof'
text = '''
  | A            premise
  |---
  | A            reit 1
'''
pr = proof.parse text
console.log pr.verify()  #=> true
```

Notes:
- `proof.parse` returns a string if the text cannot be parsed, so check for this first.
- A justification follows `//` or at least three spaces.
- Subproofs are shown with `|` or by indentation. A line like `---` divides premises from what follows.
- Lines may be numbered. If not, they are numbered by position, counting dividers and blank lines.
- The rules which apply depend on the dialect; the default is `lpl`.

Subproof example (implication introduction):

```coffee doctest
fol = require './fol'
fol.setDialect 'lpl'
proof = require './proofs/proof'
text = '''
  B
   | A
   | B         reit 1
  A arrow B    arrow intro 2-3
'''
pr = proof.parse text
console.log pr.verify()  #=> true
```

Different dialects (logicbook):

```coffee doctest
fol = require './fol'
fol.setDialect 'logicbook'
proof = require './proofs/proof'
text = '''
  B
   | A
   | B         reit 1
  A arrow B    arrow intro 2-3
'''
pr = proof.parse text
console.log pr.verify()  #=> true
```

Quantified examples (lpl dialect by default):

Universal introduction (correct):

```coffee doctest
fol = require './fol'
fol.setDialect 'lpl'
proof = require './proofs/proof'
text = '''
  |          
  |---       
  || [a]     premise 
  ||---      
  || a=a     = intro 
  | ∀x x=x   ∀ intro 3-5
'''
pr = proof.parse text
console.log pr.verify()  #=> true
```

Existential introduction:

```coffee doctest
fol = require './fol'
fol.setDialect 'lpl'
proof = require './proofs/proof'
text = '''
  | F(a)      premise
  |---
  | ∃x F(x)   exists intro 1
'''
pr = proof.parse text
console.log pr.verify()  #=> true
```
