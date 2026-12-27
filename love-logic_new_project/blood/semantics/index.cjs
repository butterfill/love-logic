'use strict'

// Bridge between JavaScript and the Blood port of evaluate.coffee.
//
// `call(request)` must be synchronous: it passes JSON.stringify(request) to the Blood
// function `semantics.dispatch`, and returns the JSON.parsed response, or throws
// an Error if the response has an `error` property.
module.exports = call => ({
  // `ast` is a parsed sentence, as produced by the original parsers.
  evaluate(ast, world) {
    // The response is `{value}`, or `{}` when the result is `undefined`
    // (e.g. a sentence letter which the world does not mention).
    return call({ method: 'evaluate', ast, world }).value
  },
})
