// What the package promises to the applications which use it.
//
// If a test here fails because something is missing, do not just update the list: 
// `love-logic-server` may need it.  (`tree` was once left out of the package because 
// nothing else in this library uses it.)
import assert from 'node:assert/strict';
import fs from 'node:fs';
import test from 'node:test';
import vm from 'node:vm';

const ROOT_EXPORTS = [
  'fol',
  'getAllDialectNamesAndDescriptions',
  'getCurrentDialectNameAndVersion',
  'getLanguageNames',
  'getPredLanguageName',
  'getTextbookForDialect',
  'parse',
  'parseProof',
  'parseUsingSystemParser',
  'proof',
  'setDialect',
  'symbols',
  'tree'
];
const PROOFS_EXPORTS = ['parseProof', 'proof', 'tree'];

const TREE_FUNCTIONS = [
  'areDistinctProofs',
  'convertProofToTreeProof',
  'decorateTreeProof',
  'fromSequent',
  'makeTreeProof'
];

function loadBrowserGlobals() {
  const sandbox = {};
  sandbox.window = sandbox;
  vm.runInNewContext(
    fs.readFileSync('dist/browser/love-logic.global.min.js', 'utf8'),
    sandbox
  );
  return sandbox;
}

// The names declared as values (not types) in one of the `.d.ts` files.
function declaredExports(filename) {
  const source = fs.readFileSync(`dist/${filename}`, 'utf8');
  return [...source.matchAll(/^export declare (?:const|function) (\w+)/gm)]
    .map((match) => match[1])
    .sort();
}

test('the package exports everything in the public API', async () => {
  const root = await import('@butterfill/awfol');
  const browser = await import('@butterfill/awfol/browser');
  const proofs = await import('@butterfill/awfol/proofs');
  assert.deepEqual(Object.keys(root).sort(), ROOT_EXPORTS);
  assert.deepEqual(Object.keys(browser).sort(), ROOT_EXPORTS);
  assert.deepEqual(Object.keys(proofs).sort(), PROOFS_EXPORTS);
});

test('the type declarations list the same exports', () => {
  assert.deepEqual(declaredExports('index.d.ts'), ROOT_EXPORTS);
  assert.deepEqual(declaredExports('proofs.d.ts'), PROOFS_EXPORTS);
});

test('the browser bundle provides the same API as globals', () => {
  const { window } = loadBrowserGlobals();
  assert.deepEqual(Object.keys(window.loveLogic).sort(), ROOT_EXPORTS);
  for (const name of ['fol', 'proof', 'symbols', 'tree']) {
    assert.equal(window[name], window.loveLogic[name], name);
  }
});

test('tree proofs can be created, checked, stored and read', async () => {
  const pkg = await import('@butterfill/awfol');
  for (const { fol, tree } of [pkg, loadBrowserGlobals()]) {
    assert.deepEqual(Object.keys(tree).sort(), TREE_FUNCTIONS);
    const previous = fol.getCurrentDialectNameAndVersion();
    fol.setDialect('logicbook');
    try {
      const treeProof = tree.makeTreeProof('A or B   SM\n~A   SM\n~B   SM');
      treeProof.addChild('A   ∨D 1\nX').addSib('B   ∨D 1\nX');
      assert.equal(treeProof.verify().isCorrect, true);

      const stored = JSON.stringify(treeProof.toBareTreeProof());
      const restored = tree.decorateTreeProof(JSON.parse(stored));
      assert.equal(restored.verify().isCorrect, true);
      assert.equal(restored.areAllBranchesClosed(), true);

      restored.children[0].setProofText('C   ∨D 1\nX');
      assert.equal(restored.verify().isCorrect, false);
    } finally {
      fol.setDialect(previous);
    }
  }
});
