// Equivalence of expressions with substitutions, which goes through deps.match.
// Usage: node test/substitutions.cjs
const path = require('path');
const assert = require('assert');
const { root, call } = require('./native-call.cjs');

const original = require(path.join(root, 'normal_form.coffee'));
const fol = require(path.join(root, 'parser/awFOL'));
const match = require(path.join(root, 'match.coffee'));
const forms = require('../index.cjs');
const port = forms(call, { match });

const texts = ['F(a)[a-->b]', 'F(b)', 'F(a)', 'φ[α-->β]', 'φ', 'A and F(a)[a-->b]', 'F(b) and A', 'exists x (R(x,a)[a-->b])', 'exists y R(y,b)'];
const seen = { true: 0, false: 0 };
for (const s of texts) {
  for (const t of texts) {
    const want = original.areExpressionsEquivalent(fol.parse(s), fol.parse(t));
    assert.strictEqual(port.areExpressionsEquivalent(fol.parse(s), fol.parse(t)), want, `${s} | ${t}`);
    seen[want]++;
  }
}
assert.throws(() => forms(call).areExpressionsEquivalent(fol.parse(texts[0]), fol.parse('A')), /need deps.match/);
console.log('substitution pairs agree', seen);
