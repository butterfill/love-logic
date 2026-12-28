// Uses the package as an application would.
//
// This file is both run and checked against the type declarations (by `npm run test:package`),
// so it fails if a declaration does not describe what a function really returns.
import assert from 'node:assert/strict';
import test from 'node:test';
import { fol, proof, setDialect, symbols, tree } from '@butterfill/awfol';
import * as browser from '@butterfill/awfol/browser';
import * as proofs from '@butterfill/awfol/proofs';

test.beforeEach(() => setDialect('lpl'));

test('all entry points share the current dialect', () => {
  const text = '1. not not Fa\n2. Fa // DN 1'; // correct in forallx only
  const verify = () => {
    const theProof = proofs.parseProof(text);
    return typeof theProof !== 'string' && theProof.verify();
  };
  assert.equal(verify(), false);
  setDialect('forallx');
  assert.equal(verify(), true);
  assert.equal(browser.getCurrentDialectNameAndVersion().name, 'forallx');
});

test('a dialect given explicitly is used whatever the current dialect is', () => {
  const inForallx = proof.parse('1. not not Fa\n2. Fb // DN 1', { dialect: 'forallx' });
  const inTeller = fol.parseUsingSystemParser('all x (F(x) and A)', { dialect: 'teller' });
  const inLogicbook = tree.makeTreeProof('A or B   SM\n~A   SM\n~B   SM', { dialect: 'logicbook' });
  inLogicbook.addChild('A   ∨D 1\nX').addSib('B   ∨D 1\nX');
  assert(typeof inForallx !== 'string');
  const results = fol.getAllDialectNamesAndDescriptions().map(({ name }) => {
    setDialect(name);
    inForallx.verify();
    const copy = inForallx.clone();
    const converted = inLogicbook.convertToSymbols();
    assert(typeof copy !== 'string' && typeof converted !== 'string');
    const removedBranch = converted.children[0];
    removedBranch.remove();
    return [
      inForallx.listErrorMessages(),
      copy.toString(),
      copy.verify(),
      inTeller.negate().toString(),
      inTeller.clone().toString({ replaceSymbols: false }),
      inLogicbook.verify(),
      converted.toSequent(),
      removedBranch.verify()
    ];
  });
  assert.match(inForallx.listErrorMessages(), /double-negation/);
  assert.equal(inTeller.toString(), '(∀x)(Fx & A)');
  assert.equal(inLogicbook.verify().isCorrect, true);
  for (const result of results) assert.deepEqual(result, results[0]);
  assert.throws(() => proof.parse('A', { dialect: 'nonesuch' }), /unknown dialect/);
});

test('describing and evaluating a sentence', () => {
  const sentence = fol.parse('all x (R(x,a) arrow R(x,b))');
  assert.equal(sentence.type, 'universal_quantifier');
  assert.equal(sentence.boundVariable?.name, 'x');
  assert.equal(sentence.left?.left?.termlist?.[1].toString(), 'a');
  assert.deepEqual(sentence.getNames().sort(), ['a', 'b']);
  assert.deepEqual(sentence.getPredicates().map((p) => p.name + p.arity), ['R2']);
  assert.deepEqual(sentence.left?.getFreeVariableNames(), ['x']);

  const world = { domain: [1, 2], names: { a: 1, b: 2 }, predicates: { R: [[1, 1]] } };
  assert.equal(sentence.evaluate(world), false);
  assert.equal(sentence.negate().evaluate(world), true);
  assert.equal(fol.parse('A and not B').evaluate({ A: true, B: false }), true);
  assert.equal(sentence.toString({ symbols: symbols.default }), '∀x(R(x,a) → R(x,b))');
});

test('identity and predicate tuples agree on distinct domain objects', () => {
  const a = new Map([[1, 2]]);
  const b = new Map([[2, 1]]);
  const world = { domain: [a, b], names: { a, b }, predicates: { F: [[a]] } };
  assert.equal(fol.parse('a=b').evaluate(world), false);
  assert.equal(fol.parse('F(b)').evaluate(world), false);
  assert.equal(fol.parse('F(a)').evaluate(world), true);
});

test('matching and substituting', () => {
  const pattern = fol.parse('φ and F(α)');
  assert.deepEqual(pattern.listMetaVariableNames().inExpression, ['φ', 'α']);
  const matches = fol.parse('A and F(b)').findMatches(pattern);
  assert(matches);
  assert.equal(matches['φ'].letter, 'A');
  const prior = Object.freeze({ φ: fol.parse('A') });
  const repeated = fol.parse('A').findMatches(fol.parse('φ'), prior);
  assert(repeated);
  assert.notEqual(repeated.φ, prior.φ);
  assert.equal(prior.φ.clone().toString(), 'A');
  assert.equal(pattern.applyMatches(matches).toString(), 'A ∧ F(b)');
  assert.equal(fol.parse('A').findMatches(pattern), false);
  assert.equal(fol.parse('F(a)[a-->b]').applySubstitutions()?.toString(), 'F(b)');
  assert.equal(fol.parse('F(a)[a-->null]').applySubstitutions(), null);
});

// Applications store answers this way so that they can recognise them later.
test('normal forms can be stored as text and read again, in every dialect', () => {
  const dialects = fol.getAllDialectNamesAndDescriptions();
  assert.equal(dialects.length, 4);
  for (const { name } of dialects) {
    setDialect(name);
    for (const text of [
      'A and (B or not C)',
      'all x exists y (R(x,y) and not x=y)',
      '(exists x F(x)) and (all x G(x))',
      'exists x (F(x) and all y (F(y) arrow x=y))'
    ]) {
      const normalForm = fol.parseUsingSystemParser(text).convertToPNFsimplifyAndSort();
      const stored = normalForm.toString({ replaceSymbols: true });
      assert.equal(fol.parse(stored).isPNFExpressionEquivalent(normalForm), true, `${name}: ${stored}`);
    }
  }
});

test('checking a proof and explaining mistakes', () => {
  const theProof = proof.parse('A and B\n---\nA   and elim 1\nC   and elim 1\nB and');
  assert(typeof theProof !== 'string');
  assert.equal(theProof.verify(), false);
  assert.deepEqual(theProof.getPremises().map(String), ['A ∧ B']);
  assert.equal(theProof.getConclusion(), false);

  const [correct, incorrect, unparseable] = [3, 4, 5].map((n) => theProof.getLine(n));
  assert.equal(correct.verify(), true);
  assert.equal(correct.sentence?.toString(), 'A');
  assert.equal(correct.getRuleName?.(), '∧ Elim');
  assert.equal(incorrect.status.verified, false);
  assert.match(incorrect.getErrorMessage(), /not correct/);
  assert.equal(unparseable.sentence, undefined);
  assert.match(theProof.listErrorMessages(), /^4: .*\n5: /);

  assert.equal(typeof proof.parse('1. A\n1. B'), 'string');
});
