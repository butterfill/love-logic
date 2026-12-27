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

test('checks proofs in the current dialect and explains mistakes', async () => {
  const awfol = await import('@butterfill/awfol');
  const { parseProof } = awfol;
  const previous = awfol.getCurrentDialectNameAndVersion();
  try {
    awfol.setDialect('forallx');
    assert.equal(awfol.getCurrentDialectNameAndVersion().name, 'forallx');
    assert.equal(parseProof('1. not not Fa\n2. Fa // DN 1').verify(), true);
    const invalid = parseProof('1. not not Fa\n2. Fb // DN 1');
    assert.equal(invalid.verify(), false);
    assert.match(invalid.listErrorMessages(), /not correct/);
  } finally {
    awfol.setDialect(previous.name, previous.version);
  }
});
