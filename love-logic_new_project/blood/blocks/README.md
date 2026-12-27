# blocks

Blood port of the parsing logic in `proofs/block_parser.coffee`. The `Block` class stays in
JavaScript, because it is cyclic, has methods, and is extended by later proof stages.

- `lines.blood`: splits a line into indentation and content, and classifies it
- `blocks.blood`: works out the block structure
- `json.blood`: JSON, with strings as UTF-16 units
- `main.blood`: `pub fn dispatch(input: str) -> str`
- `index.cjs`: JavaScript bridge

## Integration

```js
const { Block } = require('<compiled proofs/block_parser>')
const blockParser = require('./blood/blocks/index.cjs')(call, { Block })

blockParser.parse('1. A\n2. | B')   // a Block
```

`call(request)` must be synchronous. It passes `JSON.stringify(request)` to `dispatch` and
returns the parsed response, or throws an `Error` if that is `{"error": message}`.
`createCall(wasmBytes)` in `blood/runtime/runtime.cjs` does this.

The bridge has the exports of `proofs/block_parser`: `parse`, `split`,
`areLinesFormattedIndentationFirst`, `_isDivider`, `_isBlank` and `Block`. So it can replace
that module where `proofs/proof.coffee` requires it.

`parse(source, options)` takes a string or an array of lines. `options.Block`, if given, is
used instead of `deps.Block`. Other options, such as those `proof.parse` passes, are ignored.

## Requests

| Request | Response |
|---|---|
| `{method: "parse", text}` or `{method: "parse", lines}` | `{indentation, steps}` |
| `{method: "split", text, indentationFirst}` | `{indentation, content}` |
| `{method: "areLinesFormattedIndentationFirst", lines}` (or `text`) | `{value}` |
| `{method: "isDivider", text}`, `{method: "isBlank", text}` | `{value}` |

`indentation` is that of the top block. The bridge replays `steps` on a `Block`:

- `["line", {indentation, content, idx, type, originalText}]`: `block.newLine(line)`
- `["open", indentation]`: `block = block.newBlock(indentation)`
- `["close"]`: `block = block.close()`

## Differences from the original

- Errors have the original messages, but are always `Error`. The original throws a
  `TypeError` when blank lines end a proof inside a space-indented block.
- A source that is not a string or an array of strings gives a different message.

## Checks

Run `blood test`, `blood check` and `blood lint` in this directory.
