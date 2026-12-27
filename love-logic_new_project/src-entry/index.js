// The public API.  Adding or removing an export?  Then also update `types/index.d.ts`,
// `browser.js`, `browser-global.js` and `test-package/public-api.test.mjs`.
import folModule from '../.build/cjs/fol.js';
import proofModule from '../.build/cjs/proofs/proof.js';
import treeModule from '../.build/cjs/proofs/tree_proof.js';
import symbolsModule from '../.build/cjs/symbols.js';

const fol = folModule;
const proof = proofModule;
// Not used by anything else in this library, but `love-logic-server` needs it.
const tree = treeModule;
const symbols = symbolsModule;

if (!fol.getSymbols) {
  fol.getSymbols = (name) => fol._dialectManager.getSymbols(name);
}

const parse = (...args) => fol.parse(...args);
const parseUsingSystemParser = (...args) => fol.parseUsingSystemParser(...args);
const setDialect = (...args) => fol.setDialect(...args);
const getCurrentDialectNameAndVersion = (...args) =>
  fol.getCurrentDialectNameAndVersion(...args);
const getAllDialectNamesAndDescriptions = (...args) =>
  fol.getAllDialectNamesAndDescriptions(...args);
const getTextbookForDialect = (...args) => fol.getTextbookForDialect(...args);
const getLanguageNames = (...args) => fol.getLanguageNames(...args);
const getPredLanguageName = (...args) => fol.getPredLanguageName(...args);
const parseProof = (...args) => proof.parse(...args);

export {
  fol,
  proof,
  tree,
  symbols,
  parse,
  parseUsingSystemParser,
  setDialect,
  getCurrentDialectNameAndVersion,
  getAllDialectNamesAndDescriptions,
  getTextbookForDialect,
  getLanguageNames,
  getPredLanguageName,
  parseProof
};
