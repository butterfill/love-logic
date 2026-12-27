'use strict'

// Bridge from the `match` and `substitute` modules to the Blood port.
//
//   const {match, substitute} = require('./index.cjs')(call)
//
// `call` is synchronous: it takes a plain `{method, args}` object, hands it to Blood's `dispatch`
// as JSON, and returns the decoded result, or throws an Error whose message is `error` if the
// result has that property.

// Copy to plain JSON data. Functions, `undefined` and `parent` (which may be circular) go;
// other extraneous properties, such as `symbol` and `location`, stay.
const plain = (x) => {
  if (Array.isArray(x)) return x.map(plain)
  if (x === null || typeof x !== 'object') return x
  const out = {}
  for (const key of Object.keys(x)) {
    const value = x[key]
    if (key === 'parent' || value === undefined || typeof value === 'function') continue
    out[key] = plain(value)
  }
  return out
}

module.exports = (call) => {
  const run = (method, ...args) => call({ method, args: args.map((a) => (a === undefined ? null : plain(a))) })

  // The callback stays in JavaScript, so Blood hands over one apply-or-skip choice at a time.
  const applyOrSkip = (e, process) => {
    const { applied, appliedDone, skipped, skippedDone, differ } = run('match.branch', e)
    let result
    if (appliedDone && (result = process(applied))) return result
    if (skippedDone && differ && (result = process(skipped))) return result
    if (!appliedDone && (result = applyOrSkip(applied, process))) return result
    if (!skippedDone && differ && (result = applyOrSkip(skipped, process))) return result
    return undefined
  }

  const match = {
    find: (expression, pattern, matches) => run('match.find', expression, pattern, matches),
    findWithoutApplyingSubs: (expression, pattern, matches) =>
      run('match.findWithoutApplyingSubs', expression, pattern, matches),
    doAfterApplyingSubstitutions: (expression, process) => {
      const start = run('match.start', expression)
      return start === null ? process(expression) : applyOrSkip(start, process)
    },
    apply: (pattern, matches, o) => run('match.apply', pattern, matches, o),
    _moveAllSubsInwards: (expression) => run('match._moveAllSubsInwards', expression),
    _addSubToEveryTerm: (expression, sub) => run('match._addSubToEveryTerm', expression, sub),
    _addSubToEverySentence: (expression, sub) => run('match._addSubToEverySentence', expression, sub),
  }

  const doSub = (expression, sub) => run('substitute.doSub', expression, sub)

  const substitute = {
    subsForPNF: run('substitute.subsForPNF'),
    subs_eliminate_redundancy: run('substitute.subs_eliminate_redundancy'),
    doSub,
    doSubRecursive: (expression, sub) => run('substitute.doSubRecursive', expression, sub),
    replace: (expression, whatToReplace, o) => run('substitute.replace', expression, whatToReplace, o),
    applySubstitutions: (expression) => run('substitute.applySubstitutions', expression),
    isOneASubstitutionInstanceOfTheOther: (first, second, sub) =>
      run('substitute.isOneASubstitutionInstanceOfTheOther', first, second, sub),
    // As in the original, only applying the substitution at the root is tried.
    isThereAWayOfApplyingTheSubstitutionToMakeTheFunctionReturnTrue: (sentence, sub, test) =>
      test(doSub(sentence, sub)) ? true : undefined,
  }

  return { match, substitute }
}
