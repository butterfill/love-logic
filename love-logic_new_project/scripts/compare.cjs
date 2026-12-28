// Optional Mocha hook. Collect inputs from the source tests, then replay them
// through two independent builds. See docs/testing.md.
const { isDeepStrictEqual } = require('node:util');
const { pathToFileURL } = require('node:url');
require('coffeescript/register');

if (!process.env.AWFOL_BASELINE) throw new Error('Set AWFOL_BASELINE to another build of index.mjs');
const baseline = pathToFileURL(process.env.AWFOL_BASELINE);
const candidate = pathToFileURL(require.resolve('../dist/index.mjs'));
if (baseline.href === candidate.href) throw new Error('Use two different builds');

function collect(parser) {
  const inputs = new Set();
  const parse = parser.parse;
  parser.parse = function (text, ...args) {
    if (typeof text === 'string') inputs.add(text);
    return parse.call(this, text, ...args);
  };
  return inputs;
}

const proofs = collect(require('../proofs/block_parser'));
const sentences = collect(require('../fol'));

function outcome(fn) {
  try {
    return fn();
  } catch (error) {
    return { threw: error.message };
  }
}

function sentence(api, text) {
  const expr = api.parse(text);
  return {
    printed: String(expr),
    free: outcome(() => expr.getFreeVariableNames()),
    value: outcome(() => expr.evaluate({
      A: true, domain: [1, 2], names: { a: 1, b: 2 }, predicates: { F: [[1]], R: [[1, 2]] }
    }))
  };
}

function proof(api, text, treeProof) {
  const parsed = api.parseProof(text, { treeProof });
  if (typeof parsed === 'string') return { parseError: parsed };
  const accepted = treeProof ? parsed.verifyTree() : parsed.verify();
  return { accepted, messages: parsed.listErrorMessages(), printed: String(parsed) };
}

exports.mochaHooks = {
  async afterAll() {
    this.timeout(0);
    const before = await import(baseline.href);
    const after = await import(candidate.href);
    let comparisons = 0;
    let differences = 0;
    function compare(dialect, kind, inputs, run) {
      if (!inputs.size) throw new Error(`No ${kind} inputs collected`);
      for (const text of inputs) {
        const a = outcome(() => run(before, text));
        const b = outcome(() => run(after, text));
        comparisons++;
        if (isDeepStrictEqual(a, b)) continue;
        differences++;
        console.error(JSON.stringify({ dialect, kind, text, before: a, after: b }));
      }
    }

    for (const { name: dialect } of before.getAllDialectNamesAndDescriptions()) {
      before.setDialect(dialect);
      after.setDialect(dialect);
      compare(dialect, 'sentence', sentences, sentence);
      compare(dialect, 'proof', proofs, (api, text) => proof(api, text, false));
      if (dialect === 'logicbook' || dialect === 'lpl') {
        compare(dialect, 'tree', proofs, (api, text) => proof(api, text, true));
      }
    }
    console.log(`${comparisons} comparisons, ${differences} differences`);
    if (differences) throw new Error('Review the differences printed on stderr');
  }
};
