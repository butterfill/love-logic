# Documentation

For using the package:

- [Guide to using the package](../README-awfol-library-AGENTS.md): sentences, proofs, dialects and common mistakes
- [Tree proofs](tree_proofs.md): create, check and store them

For working on the library (see also `AGENTS.md` at the top of the repository):

- [Overview](overview.md): what each module does
- [Evaluation](evaluation.md): whether a sentence is true in a world
- [Prenex normal form](normal_form.md)
- [Substitutions and matching](substitutions.md)
- [Proofs](proofs.md): natural deduction
- [Parsers and dialects](parsers.md): editing the grammars
- [Testing](testing.md): what the tests cover and when to add one

Code blocks marked `coffee doctest` are run by `npm run docs:test`, which checks that they print what follows each `#=>`.
