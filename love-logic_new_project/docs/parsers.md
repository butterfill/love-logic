# Parsers and Dialects

Multiple FOL dialects are supported through grammar files in `parser/` and selected via the dialect manager.

- Dialects (examples): `lpl`, `forallx`, `teller`, `logicbook`
- Symbols for each dialect are in `symbols.coffee`.
- Generated parser JS files are checked in (e.g., `parser/awFOL.js`).

Regenerate the parsers after changing a grammar:

```bash
npm run build:parsers
```

`npm run test:parsers` (part of `npm run test:all`) fails if a parser does not match its grammar. This compares the files exactly, so the version of `jison` is fixed in `package.json`.

Quick parse doctest (system parser `awFOL` via `fol`):

```coffee doctest
fol = require './fol'
expr = fol.parse 'A and B'
console.log expr.toString()  #=> A ∧ B
```
