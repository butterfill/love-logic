import assert from 'node:assert/strict';
import test from 'node:test';
import { createLogic, dialects } from '@butterfill/awfol/modern';

test('dialect choice stays local even after parse failures', () => {
  const lpl = createLogic();
  const teller = createLogic('teller');
  assert.equal(dialects().length, 4);
  assert.throws(() => createLogic('unknown'), RangeError);
  const ast = lpl.parse('F(a)');
  assert.equal(typeof ast.evaluate, 'undefined');
  assert.throws(() => teller.format('('));
  assert.equal(lpl.format(ast), 'F(a)');
  assert.equal(teller.format(ast), 'Fa');
  assert.deepEqual(structuredClone(ast), ast);
});

test('normalization and instantiation leave inputs intact', () => {
  const logic = createLogic();
  const ast = logic.parse('A arrow B');
  const original = structuredClone(ast);
  const pattern = 'φ arrow ψ';
  const bindings = logic.match(ast, pattern);
  assert.equal(logic.format(logic.instantiate(pattern, bindings)), logic.format(ast));
  assert.equal(logic.evaluate(logic.normalize(ast), { A: true, B: false }), false);
  assert.deepEqual(ast, original);
});

test('distinguishes invalid inferences from malformed proofs', () => {
  const logic = createLogic();
  assert.equal(logic.checkProof('1. A\n2. A // reit 1').valid, true);
  const bad = logic.checkProof('1. A\n2. B // reit 1');
  assert.equal(bad.valid, false);
  assert.match(bad.lines[1].message, /not correct/);
  assert.match(logic.checkProof('1. A\n1. B').error, /Duplicate/);
});

test('normalization respects the end of a shadowing quantifier and avoids free names', () => {
  const logic = createLogic();
  const source = 'exists x ((all x G(x)) and F(x))';
  const world = {domain: [0, 1], predicates: {G: [[0], [1]], F: [[0]]}};
  assert.equal(logic.evaluate(source, world), true);
  assert.equal(logic.evaluate(logic.normalize(source), world), true);
  const open = logic.normalize('(exists x F(x)) and G(x1)');
  assert.notEqual(open.boundVariable.name, 'x1');
  assert.match(logic.format(open), /G\(x1\)/);
});

test('normalization expands both negated binary connectives', () => {
  const logic = createLogic();
  for (const op of ['↑', '↓']) {
    const input = logic.parse('A ' + op + ' B');
    const output = logic.normalize(input);
    assert.doesNotMatch(logic.format(output), /[↑↓]/);
    for (const A of [true, false]) for (const B of [true, false]) {
      assert.equal(logic.evaluate(output, {A, B}), logic.evaluate(input, {A, B}));
    }
  }
});

test('double negation cannot change the predicate arguments', () => {
  const logic = createLogic('forallx');
  for (const conclusion of ['Fa', 'Fb', 'Fab']) {
    const proof = logic.checkProof(`1. not not Fa\n2. ${conclusion} // DN 1`);
    assert.equal(proof.valid, conclusion === 'Fa', conclusion);
  }
});

test('a completed quantifier cannot bind a later free occurrence', () => {
  const logic = createLogic();
  assert.throws(() => logic.evaluate('(exists x F(x)) and F(x)', {
    domain: [0], predicates: {F: [[0]]}
  }), /not bound/);
});

test('analyzes a plain AST without counting bound variables as free', () => {
  const logic = createLogic();
  const ast = logic.conjoin('all x F(x)', 'R(a,y)');
  const info = logic.analyze(ast);
  assert.deepEqual(info.names, ['a']);
  assert.deepEqual(info.freeVariables, ['y']);
  assert.deepEqual(info.predicates, [{name: 'F', arity: 1}, {name: 'R', arity: 2}]);
  assert.equal(info.hasSubstitutions, false);
  assert.equal(logic.identical(logic.negate('A'), 'not A'), true);
  assert.equal(logic.substitutionInstances('F(a)[a-->b]').length, 2);
});
