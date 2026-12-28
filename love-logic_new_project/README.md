# awfol

Parsers for first-order languages and for Fitch-style proofs. Includes:

- evaluation of FOL sentences against possible worlds
- conversion to prenex normal form
- pattern matching and substitution on logical forms
- creating, checking and storing tree proofs
- declarative specification of Fitch rules

```coffee
universal :
    elim : rule.from('all τ φ').to('φ[τ-->α]')
    intro : rule.from( rule.subproof('[α]', 'φ') ).to('all τ φ[α-->τ]')
```

This code has been used for more than 10 years by thousands of students in over a million exercises.

- **To use the package**, read the [guide](README-awfol-library-AGENTS.md).
- **To change the library**, read `AGENTS.md` at the top of the repository, then [docs](docs/README.md).

## Setup

Requires Node.js 22. Run `npm ci`.

## Build outputs

Build the package and browser artifacts:

- `npm run build`

This produces:

- `dist/index.mjs`
- `dist/proofs.mjs`
- `dist/browser.mjs`
- `dist/browser/love-logic.global.js`
- `dist/browser/love-logic.global.min.js`
- bundled `.d.ts` files in `dist/`

To try it without publishing, import from `./dist/index.mjs`.

## Publishing to GitHub Packages

The package is published as `@butterfill/awfol`. Increase the version in `package.json` first.

### Authentication

GitHub’s npm registry currently requires a personal access token (classic) for CLI authentication, and private package access requires package permissions appropriate to the operation.

For local CLI use, add this to `~/.npmrc`:

```ini
//npm.pkg.github.com/:_authToken=YOUR_GITHUB_PAT
@butterfill:registry=https://npm.pkg.github.com
```

Or log in with npm:

```bash
npm login --scope=@butterfill --auth-type=legacy --registry=https://npm.pkg.github.com
```

### Publish

From `love-logic_new_project/`:

```bash
npm publish
```

This first runs `npm run test:all` (via `prepublishOnly`) and stops if anything fails. That includes `test-package/public-api.test.mjs`, which checks that the package still provides everything applications rely on, `tree` included. If it fails because something is missing, restore it rather than editing the list.

`prepack` runs `npm run build`, so publishing will include fresh `dist/` artifacts.

## Public API

Applications depend on `fol`, `proof`, `tree`, `symbols` and their methods, so do not remove anything because it looks unused in this repository (as `tree` does). The complete list is in `test-package/public-api.test.mjs`.

## Tests

- `npm test`: tests of the source
- `npm run docs:test`: runs the code in the docs
- `npm run test:parsers`: checks that the parsers match their grammars
- `npm run test:package`: builds the package and tests the result, including the TypeScript declarations
- `npm run test:all`: all of these

## Parser regeneration

- Parser grammars live in `parser/*.jison`.
- Generated parsers are checked in.
- If you edit a grammar, run `npm run build:parsers`. The tests fail if a parser does not match its grammar.

## The old server

The original (Meteor) version of `love-logic-server` stays on its own copy of an old browser bundle, because it needs the functions for displaying and editing tree proofs. The package does not provide these: it is for the server's replacement.

## Project status and license

- (c) Stephen A. Butterfill 2015.
- License headers exist in various files. If you plan to publish or redistribute, confirm the intended licensing terms first.
