'use strict';
// JS bridge to the Blood port of normal_form.coffee.
//
//   const forms = require('./index.cjs')(call, { match });
//
// `call({method, args})` runs `forms.dispatch` synchronously: it answers the decoded JSON
// result, or throws on `{"error": message}`. `deps.match` is the original match.coffee module;
// only the two equivalence tests use it, and only for expressions with substitutions (`φ[α-->β]`).
//
// Objects are sent with a `$id` tag. A tagged object in the answer is the caller's own object
// again, updated in place, so results share nodes with arguments, and arguments get mutated,
// just as in the original.

const SENT = new Set([
  'type', 'name', 'letter', 'value', 'symbol', 'location', 'substitutions', 'from', 'to',
  'box', 'term', 'boundVariable', 'termlist', 'left', 'right',
]);

function encode(value, ids) {
  if (Array.isArray(value)) return value.map((x) => encode(x, ids));
  if (value === null || typeof value !== 'object') return value;
  if (!ids.has(value)) ids.set(value, ids.size);
  const out = { $id: ids.get(value) };
  // In the object's own order, which shows in error messages.
  for (const key of Object.keys(value)) {
    if (!SENT.has(key) || value[key] === undefined || typeof value[key] === 'function') continue;
    out[key] = key === 'location' ? value[key] : encode(value[key], ids);
  }
  return out;
}

const sameItems = (a, b) =>
  Array.isArray(a) && Array.isArray(b) && a.length === b.length && a.every((x, i) => x === b[i]);

function decode(value, originals) {
  if (Array.isArray(value)) return value.map((x) => decode(x, originals));
  if (value === null || typeof value !== 'object') return value;
  const original = originals[value.$id];
  const out = original || {};
  for (const key of Object.keys(value)) {
    if (key === '$id') continue;
    if (key === 'location') {
      if (!original) out[key] = value[key];
      continue;
    }
    const x = decode(value[key], originals);
    if (out[key] !== x && !sameItems(out[key], x)) out[key] = x;
  }
  return out;
}

module.exports = (call, deps = {}) => {
  const run = (method, ...args) => {
    const ids = new Map();
    const sent = args.map((x) => (x === undefined ? null : encode(x, ids)));
    return decode(call({ method, args: sent }), [...ids.keys()]);
  };

  // `_inProgress` records are not expressions, so they go as they are.
  const runWithState = (method, exprs, state) => {
    const ids = new Map();
    const args = exprs.map((x) => (x === undefined ? null : encode(x, ids)));
    return call({ method, args: [...args, state === undefined ? null : state] });
  };

  const arePrefixedQuantifiersEquivalent = (left, right, _inProgress) =>
    runWithState('arePrefixedQuantifiersEquivalent', [left, right], _inProgress);

  const equivalent = (method, left, right) => {
    const answer = run(method, left, right);
    if (typeof answer === 'boolean') return answer;
    // Blood normalised both sides, but matching has to try applying substitutions.
    if (!deps.match) throw new Error(`${method}: expressions with substitutions need deps.match`);
    const matches = deps.match.find(answer.rightCore, answer.patternCore);
    if (matches === false) return false;
    return arePrefixedQuantifiersEquivalent(deps.match.apply(answer.pattern, matches), answer.right);
  };

  const refill = (list, items) => {
    list.splice(0, list.length, ...items);
    return list;
  };

  return {
    prenexNormalForm: (expression) => run('prenexNormalForm', expression),
    isPNF: (expression) => run('isPNF', expression),
    renameVariables: (expression, newVariableBaseName) =>
      run('renameVariables', expression, newVariableBaseName),
    convertToPNFsimplifyAndSort: (expression) => run('convertToPNFsimplifyAndSort', expression),
    areExpressionsEquivalent: (left, right) => equivalent('areExpressionsEquivalent', left, right),
    arePNFExpressionsEquivalent: (left, right) =>
      equivalent('arePNFExpressionsEquivalent', left, right),
    sortPNFExpression: (expression) => run('sortPNFExpression', expression),
    removeQuantifiers: (expression) => run('removeQuantifiers', expression),
    listJuncts: (expression, type) => run('listJuncts', expression, type),
    sortJuncts: (listOfJuncts) => refill(listOfJuncts, run('sortJuncts', listOfJuncts)),
    sortListOfJuncts: (lists) => {
      // Lists carry no `$id`, so find the caller's own inner list for each sorted one.
      const unused = [...lists];
      const own = run('sortListOfJuncts', lists).map(
        (sorted) => unused.splice(unused.findIndex((x) => sameItems(x, sorted)), 1)[0]);
      return refill(lists, own);
    },
    rebuildExpression: (listOfJuncts, type) => {
      const result = run('rebuildExpression', listOfJuncts, type);
      // The original consumes the list, leaving only its last member.
      listOfJuncts.splice(0, listOfJuncts.length - 1);
      return result;
    },
    listQuants: (expression, type) => run('listQuants', expression, type),
    getPrefixedQuantifiers: (expression) => run('getPrefixedQuantifiers', expression),
    attachExpressionToQuantifiers: (expression, quantifiers) =>
      run('attachExpressionToQuantifiers', expression, quantifiers),
    arePrefixedQuantifiersEquivalent,
    sortIdentityStatements: (expression, _variableOrder) =>
      run('sortIdentityStatements', expression, _variableOrder),
    _getVariableOrder: (expression, _inProgress) =>
      runWithState('_getVariableOrder', [expression], _inProgress),
    eliminateRedundancyInPNF: (expression) => run('eliminateRedundancyInPNF', expression),
    isVariableFree: (variableName, expression) => run('isVariableFree', variableName, expression),
    removeQuantifiersThatBindNothing: (expression) =>
      run('removeQuantifiersThatBindNothing', expression),
  };
};
