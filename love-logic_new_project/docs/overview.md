# Overview

- `fol.coffee`: parses sentences and adds methods to them. Also sets the current dialect.
- `dialect_manager/`: which symbols, parser and rules each dialect uses.
- `symbols.coffee`: the symbols each dialect is written with.
- `parser/`: a grammar for each language, and the parser generated from it.
- `util.coffee`: walking, comparing, cloning and writing expressions.
- `match.coffee`, `substitute.coffee`, `op.coffee`: matching patterns, substitution and negation.
- `normal_form.coffee`: prenex normal form and equivalence.
- `evaluate.coffee`: whether a sentence is true in a world.
- `proofs/`: parsing and checking proofs. The rules are in `*_rules.coffee`, one file for each textbook.
- `src-entry/` and `types/`: what the package exports, and its TypeScript declarations.

`AGENTS.md` at the top of the repository explains how these work together.
