'use strict'

/**
 * Bridge to the Blood `blocks` package, with the same exports as proofs/block_parser.
 *
 *   const blockParser = require('./index.cjs')(call, { Block })
 *
 * `call` is synchronous: it takes a plain object, runs `blocks.dispatch` on its JSON, and
 * returns the decoded result, or throws an Error if the result is {"error": message}.
 *
 * `deps.Block` is the class exported by proofs/block_parser. It can be given here, or as
 * the second argument of `parse`. Only `parse` needs it.
 */
module.exports = (call, deps = {}) => ({
  /** Parse a string, or an array of lines, into a `Block`. */
  parse(source, options) {
    // proofs/proof.coffee passes its own options here, which have no Block.
    const Block = options?.Block || deps.Block
    if (typeof Block !== 'function') throw new TypeError('parse needs deps.Block')
    const { indentation, steps } = call(
      Array.isArray(source) ? { method: 'parse', lines: source } : { method: 'parse', text: source }
    )
    const top = new Block(indentation)
    let block = top
    for (const [step, value] of steps) {
      if (step === 'line') block.newLine(value)
      else if (step === 'open') block = block.newBlock(value)
      else block = block.close()
    }
    return top
  },

  areLinesFormattedIndentationFirst: lines =>
    call({ method: 'areLinesFormattedIndentationFirst', lines: lines || [] }).value,
  split: (line, indentationFirst) =>
    call({ method: 'split', text: line, indentationFirst: Boolean(indentationFirst) }),
  _isDivider: line => call({ method: 'isDivider', text: line }).value,
  _isBlank: line => call({ method: 'isBlank', text: line }).value,
  Block: deps.Block
})
