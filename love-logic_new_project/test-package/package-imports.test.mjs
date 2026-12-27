import assert from 'node:assert/strict';
import test from 'node:test';

test('root package self-reference exposes the ESM API', async () => {
  const pkg = await import('@butterfill/awfol');
  assert.equal(typeof pkg.fol.parse, 'function');
  assert.equal(typeof pkg.proof.parse, 'function');
  assert.equal(typeof pkg.parse, 'function');
  assert.equal(typeof pkg.parseProof, 'function');
  assert.equal(typeof pkg.symbols.default.and, 'string');
});

test('proof and browser subpath self-references resolve', async () => {
  const proofsPkg = await import('@butterfill/awfol/proofs');
  const browserPkg = await import('@butterfill/awfol/browser');
  assert.equal(typeof proofsPkg.proof.parse, 'function');
  assert.equal(typeof proofsPkg.parseProof, 'function');
  assert.equal(typeof browserPkg.fol.parse, 'function');
});

test('built package keeps the main fol and proof behavior', async () => {
  const pkg = await import('@butterfill/awfol');
  pkg.setDialect('lpl');

  const expr = pkg.parse('A and B');
  assert.equal(expr.toString({ replaceSymbols: false }), 'A and B');
  assert.deepEqual(expr.getSentenceLetters(), ['A', 'B']);
  assert.equal(pkg.fol.getSymbols().and, '∧');

  const parsedProof = pkg.parseProof('1. A\n2. A and A');
  assert.equal(typeof parsedProof, 'object');
  assert.equal(typeof parsedProof.verify, 'function');
});

test('compat shares root dialect state and preserves decorated proof behavior', async () => {
  const original = await import('@butterfill/awfol');
  const compat = await import('@butterfill/awfol/compat');
  const modern = await import('@butterfill/awfol/modern');
  assert.equal(compat.fol, original.fol);
  const previous = original.getCurrentDialectNameAndVersion();
  try {
    compat.setDialect('forallx');
    const expr = compat.parse('Fa');
    assert.equal(expr.clone().evaluate({domain: [1], names: {a: 1}, predicates: {F: [[1]]}}), true);
    assert.equal(modern.createLogic().format('F(a)'), 'F(a)');
    assert.equal(original.getCurrentDialectNameAndVersion().name, 'forallx');
    assert.equal(compat.parseProof('1. not not Fa\n2. Fa // DN 1').verify(), true);
    const invalid = compat.parseProof('1. not not Fa\n2. Fb // DN 1');
    assert.equal(invalid.verify(), false);
    assert.match(invalid.listErrorMessages(), /not correct/);
  } finally {
    original.setDialect(previous);
  }
});
