'use strict'

/**
 * Bridge to the Blood `syntax` package.
 *
 * `call` is supplied by the WASM glue: it takes a plain object, runs
 * `syntax.dispatch` on its JSON, and synchronously returns the decoded result
 * or throws an Error if the result is {"error": message}.
 */
module.exports = call => ({
  /**
   * Parse `text`, returning the same raw AST as parser/<dialect>.js.
   * `dialect` is awFOL (default), copiFOL, forallxFOL, logicbookFOL or
   * tellerFOL, or a dialect_manager name such as lpl or teller.
   */
  parse: (text, dialect = 'awFOL') => call({ method: 'parse', text, dialect })
})
