# Prenex Normal Form

Convert parsed expressions to Prenex Normal Form (PNF), simplify, and sort.

The example below should run without errors (doctested). It prints a string representation of the PNF.

```coffee doctest
fol = require './fol'
# Default dialect is 'lpl' (already set).
expr = fol.parse 'not (exists x P(x)) or (all x Q(x))'
pnf = expr.convertToPNFsimplifyAndSort()
console.log pnf.toString()
```

Notes:
- All connectives other than `not`, `and` and `or` are replaced, including `↑` (nand) and `↓` (nor).
- Each quantifier is given its own variable. Free variables keep their names.
- If you work directly with ASTs, ensure you convert to PNF before applying PNF-only operations.
- Use `expression.toString()` to view expressions with symbols for the current dialect.
