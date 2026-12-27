// Compares the port with the original on random formulas: results, thrown messages, and what
// happens to the arguments. Usage: node test/parity.cjs [seconds] [seed]
const path = require('path');
const assert = require('assert');
const { root, call } = require('./native-call.cjs');

const original = require(path.join(root, 'normal_form.coffee'));
const match = require(path.join(root, 'match.coffee'));
const fol = require(path.join(root, 'parser/awFOL'));
const port = require('../index.cjs')(call, { match });

const seconds = Number(process.argv[2] || 20);
let seed = Number(process.argv[3] || 1);
const rnd = (n) => {
  seed = (Math.imul(seed, 1103515245) + 12345) & 0x7fffffff;
  return (seed >> 8) % n;
};
const pick = (xs) => xs[rnd(xs.length)];
const term = () => pick(['x', 'y', 'z', 'a', 'b']);

function atom(subs) {
  const t = rnd(subs ? 7 : 6);
  if (t < 2) return pick(['A', 'B', 'C']);
  if (t < 4) return `${pick(['F', 'G'])}(${term()})`;
  if (t === 4) return `R(${term()},${term()})`;
  if (t === 5) return `${term()}=${term()}`;
  return pick(['φ[α-->β]', 'F(a)[a-->b]', 'φ', 'F(α)', 'true']);
}
function formula(depth, subs) {
  if (depth === 0) return atom(subs);
  const sub = () => formula(depth - 1 - rnd(Math.min(depth, 2)), subs);
  const t = rnd(10);
  if (t < 3) return `(${sub()} and ${sub()})`;
  if (t < 6) return `(${sub()} or ${sub()})`;
  if (t === 6) return `(${sub()} arrow ${sub()})`;
  if (t === 7) return `(not ${sub()})`;
  return `(${pick(['all', 'exists'])} ${pick(['x', 'y', 'z'])} ${sub()})`;
}

const plain = (x) => (x === undefined ? undefined : JSON.parse(JSON.stringify(x)));
const outcome = (f) => {
  try { return { value: plain(f()) }; } catch (e) { return { error: e.message, type: e.constructor.name }; }
};
// The port deliberately differs from the original in two ways, which are skipped here:
// its isPNF accepts identities, and its renaming respects scope (free variables keep their
// names, and an inner quantifier does not capture what follows it).
const renames = new Set(['renameVariables', 'prenexNormalForm', 'convertToPNFsimplifyAndSort',
  'areExpressionsEquivalent', 'arePNFExpressionsEquivalent']);
function tame(e, bound = []) {
  if (e === null || typeof e !== 'object') return true;
  if (Array.isArray(e)) return e.every((x) => tame(x, bound));
  if (e.type === 'variable') return bound.includes(e.name);
  if (e.boundVariable) {
    const { name } = e.boundVariable;
    return !bound.includes(name) && tame(e.left, [...bound, name]);
  }
  return ['termlist', 'left', 'right', 'substitutions', 'from', 'to', 'box', 'term'].every((k) => tame(e[k] || null, bound));
}

const counts = {};
let skipped = 0;
function same(name, makeArgs, label) {
  if ((name === 'isPNF' && label.includes('=')) || (renames.has(name) && !tame(makeArgs()))) {
    skipped++;
    return;
  }
  const a = makeArgs();
  const b = makeArgs();
  const want = outcome(() => original[name](...a));
  const got = outcome(() => port[name](...b));
  const where = `${name}: ${label}`;
  // A TypeError's text is the engine's, so only require that the port refuses as well.
  if (want.type === 'TypeError') assert(got.error, where);
  else assert.deepStrictEqual(got, want, where);
  assert.deepStrictEqual(plain(b), plain(a), `arguments after ${where}`);
  counts[name] = (counts[name] || 0) + 1;
}

const unary = ['isPNF', 'renameVariables', 'prenexNormalForm', 'convertToPNFsimplifyAndSort', 'sortPNFExpression',
  'removeQuantifiers', 'getPrefixedQuantifiers', 'sortIdentityStatements', '_getVariableOrder',
  'eliminateRedundancyInPNF', 'removeQuantifiersThatBindNothing'];
const end = Date.now() + seconds * 1000;
let n = 0;
for (; Date.now() < end; n++) {
  const subs = n % 4 === 3;
  const s = formula(1 + rnd(3), subs);
  const t = rnd(2) ? formula(1 + rnd(2), subs) : s;
  const p = () => fol.parse(s);
  const q = () => fol.parse(t);
  const label = `${s}  |  ${t}`;
  for (const name of unary) same(name, () => [p()], label);
  same('renameVariables', () => [p(), 'τ'], label);
  same('areExpressionsEquivalent', () => [p(), q()], label);
  same('arePNFExpressionsEquivalent', () => [p(), q()], label);
  same('arePrefixedQuantifiersEquivalent', () => [p(), q()], label);
  same('attachExpressionToQuantifiers', () => [p(), original.getPrefixedQuantifiers(q())], label);
  same('isVariableFree', () => ['x', p()], label);
  for (const type of ['and', 'or']) {
    same('listJuncts', () => [p(), type], label);
    same('rebuildExpression', () => [original.listJuncts(p(), type), type], label);
    same('sortJuncts', () => [original.listJuncts(p(), type)], label);
    same('sortListOfJuncts', () => [[original.listJuncts(p(), type), original.listJuncts(q(), type), [q()]]], label);
  }
  same('listQuants', () => [p(), 'universal_quantifier'], label);
  same('listQuants', () => [p(), 'existential_quantifier'], label);
}
for (const bad of [{}, null]) {
  for (const name of ['isPNF', 'sortPNFExpression', 'listJuncts', 'listQuants']) same(name, () => [bad, 'and'], String(bad));
}
same('rebuildExpression', () => [[], 'and'], 'empty');
console.log(`${n} random formula pairs agree (${skipped} calls skipped as deliberate differences)`, counts);
