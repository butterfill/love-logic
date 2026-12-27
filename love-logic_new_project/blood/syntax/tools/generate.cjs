'use strict'
// Generates ../tables.blood from the checked-in Jison parsers in /parser.
// Usage: node blood/syntax/tools/generate.cjs
//
// Only data is extracted: LR tables, lexer regexes and semantic actions. Lexing,
// LR parsing and AST construction are done in Blood. Anything in a parser that
// this script does not recognise is a hard error, never a silent approximation.
const fs = require('fs')
const path = require('path')
const assert = require('assert')

const DIALECTS = ['awFOL', 'copiFOL', 'forallxFOL', 'logicbookFOL', 'tellerFOL']
const parserDir = path.join(__dirname, '..', '..', '..', 'parser')

// ---- shared string table (keys and literals used by semantic actions) ----
const strings = []
const str = s => {
  if (!strings.includes(s)) strings.push(s)
  return strings.indexOf(s)
}

// ---- lexer regexes ----
// A pattern is { items: [{ min, many, ranges }], trail, trailRanges }.
const TRAIL = { none: 0, wordBoundary: 1, lookahead: 2, end: 3 }
const SPACE = [[9, 13], [32, 32], [0xa0, 0xa0], [0x1680, 0x1680], [0x2000, 0x200a],
  [0x2028, 0x2029], [0x202f, 0x202f], [0x205f, 0x205f], [0x3000, 0x3000], [0xfeff, 0xfeff]]
const NOT_NEWLINE = [[0, 9], [11, 12], [14, 0x2027], [0x202a, 0xffff]]
const overlaps = (a, b) => a.some(([l, h]) => b.some(([m, k]) => l <= k && m <= h))

function parseRegex (re) {
  assert.strictEqual(re.flags, '')
  const m = /^\^\(\?:([^]*)\)$/.exec(re.source)
  assert(m, `unexpected rule ${re}`)
  const src = m[1]
  let i = 0
  const alternatives = []
  let cur
  const fresh = () => { cur = { items: [], trail: TRAIL.none, trailRanges: [] }; alternatives.push(cur) }
  const unit = () => {
    if (src[i] === '\\') {
      const c = src[i + 1]
      assert(/[^A-Za-z0-9]/.test(c), `unsupported escape in ${re}`)
      i += 2
      return c.charCodeAt(0)
    }
    return src.charCodeAt(i++)
  }
  const klass = () => {
    assert.strictEqual(src[i++], '[')
    assert.notStrictEqual(src[i], '^')
    const ranges = []
    while (src[i] !== ']') {
      const lo = unit()
      let hi = lo
      if (src[i] === '-' && src[i + 1] !== ']') { i++; hi = unit() }
      ranges.push([lo, hi])
    }
    i++
    return ranges
  }
  fresh()
  while (i < src.length) {
    if (src[i] === '|') { i++; fresh(); continue }
    assert.strictEqual(cur.trail, TRAIL.none, `assertion must end the alternative: ${re}`)
    if (src.startsWith('\\b', i)) { i += 2; cur.trail = TRAIL.wordBoundary; continue }
    if (src[i] === '$') { i++; cur.trail = TRAIL.end; continue }
    if (src.startsWith('(?=(', i)) {
      i += 4
      cur.trail = TRAIL.lookahead
      cur.trailRanges = src[i] === '[' ? klass() : (c => [[c, c]])(unit())
      if (src[i] === '+') i++ // one unit decides whether X+ matches
      assert.strictEqual(src.slice(i, i + 2), '))', `unsupported lookahead in ${re}`)
      i += 2
      continue
    }
    let ranges
    if (src.startsWith('\\s', i)) { i += 2; ranges = SPACE }
    else if (src[i] === '[') ranges = klass()
    else if (src[i] === '.') { i++; ranges = NOT_NEWLINE }
    else {
      assert(!'(){}*+?^'.includes(src[i]), `unsupported syntax in ${re} at ${i}`)
      const c = unit()
      ranges = [[c, c]]
    }
    let min = 1
    let many = 0
    if (src[i] === '*') { i++; min = 0; many = 1 } else if (src[i] === '+') { i++; many = 1 }
    assert(!'?{'.includes(src[i] || ' '), `unsupported quantifier in ${re}`)
    cur.items.push({ min, many, ranges })
  }
  // The Blood matcher is greedy without backtracking: prove that is equivalent.
  for (const a of alternatives) {
    a.items.forEach((it, k) => {
      if (!it.many) return
      const next = a.items[k + 1]
      if (next) assert(next.min === 1 && !overlaps(it.ranges, next.ranges), `needs backtracking: ${re}`)
      else if (a.trail === TRAIL.lookahead) assert(!overlaps(it.ranges, a.trailRanges), `needs backtracking: ${re}`)
      else assert.strictEqual(a.trail, TRAIL.none, `needs backtracking: ${re}`)
    })
  }
  return alternatives
}

// ---- switch statements in generated code ----
function cases (fn) {
  const src = fn.toString()
  const out = {}
  const re = /((?:case \d+:\s*)+)([^]*?)\nbreak;/g
  for (let m; (m = re.exec(src));) {
    for (const c of m[1].match(/\d+/g)) out[c] = m[2].trim()
  }
  return out
}

function lexToken (body, parser) {
  body = body.replace(/\/\*[^]*?\*\//g, '').trim()
  if (body === '') return 0 // skipped
  const m = /return (\d+|'invalid_character');$/.exec(body)
  assert(m, `unexpected lexer action ${body}`)
  // awFOL's expectLeftBracket state only ever sees the "(" its lookahead has
  // already seen, and yields the same token, so the state can be dropped.
  const prefix = body.slice(0, m.index).trim()
  assert(['', 'this.popState();', "this.begin('expectLeftBracket');"].includes(prefix), body)
  return m[1] === "'invalid_character'" ? parser.invalidToken : Number(m[1])
}

// ---- semantic actions ----
const OP = { accept: 1, acceptBox: 2, pass: 3, single: 4, cons: 5, substitute: 6, object: 7 }
const VAL = { null: 0, true: 1, false: 2, literal: 3, value: 4, location: 5, pair: 6 }
const REF = String.raw`\$\$\[\$0(?:-(\d+))?\]`
const off = s => Number(s || 0)

function action (body) {
  body = body.replace(/\s+/g, ' ').trim()
  let m
  if (body === 'return $$[$0-1];') return [OP.accept]
  if (body === '$$[$0-1].box = $$[$0-2]; return $$[$0-1];') return [OP.acceptBox]
  if ((m = RegExp(`^this\\.\\$ = ${REF};$`).exec(body))) return [OP.pass, off(m[1])]
  if (body === 'this.$ = [$$[$0]]') return [OP.single]
  if ((m = RegExp(`^this\\.\\$ = \\[${REF}\\]\\.concat\\(\\$\\$\\[\\$0\\]\\)$`).exec(body))) return [OP.cons, off(m[1])]
  if (body === 'if( $$[$0-3].substitutions && $$[$0-3].substitutions.length ) { ' +
    '$$[$0-3].substitutions = $$[$0-3].substitutions.concat($$[$0-1]); } else { ' +
    '$$[$0-3].substitutions = $$[$0-1]; } this.$ = $$[$0-3];') return [OP.substitute]
  m = /^this\.\$ = \{(.*)\} ?;$/.exec(body)
  assert(m, `unexpected action ${body}`)
  let rest = m[1].trim()
  const fields = []
  const value = [
    [/^null/, () => [VAL.null, 0, 0]],
    [/^true/, () => [VAL.true, 0, 0]],
    [/^false/, () => [VAL.false, 0, 0]],
    [/^(["'])(\w*)\1/, m => [VAL.literal, str(m[2]), 0]],
    [RegExp(`^${REF}`), m => [VAL.value, off(m[1]), 0]],
    [/^_\$\[\$0(?:-(\d+))?\]/, m => [VAL.location, off(m[1]), 0]],
    [RegExp(`^\\[${REF}, ${REF}\\]`), m => [VAL.pair, off(m[1]), off(m[2])]]
  ]
  while (rest) {
    const k = /^(\w+):/.exec(rest)
    assert(k, `unexpected object ${body}`)
    rest = rest.slice(k[0].length)
    const hit = value.map(([re, f]) => [re.exec(rest), f]).find(([r]) => r)
    assert(hit, `unexpected value ${rest}`)
    fields.push(str(k[1]), ...hit[1](hit[0]))
    rest = rest.slice(hit[0][0].length).replace(/^\s*,?\s*/, '')
  }
  return [OP.object, fields.length / 4, ...fields]
}

// ---- output ----
let out = `// GENERATED by tools/generate.cjs from parser/*.js. Do not edit.
namespace syntax

`
const constant = (name, xs, type = 'u32') => {
  out += `const ${name}: [${type}; ${xs.length}] = [\n`
  for (let i = 0; i < xs.length; i += 24) out += '    ' + xs.slice(i, i + 24).join(', ') + ',\n'
  out += ']\n\n'
}
const quoted = s => { assert(/^[\w(),[\]$]*$/.test(s) && !s.includes('$'), s); return `"${s}"` }

const arms = []
for (const d of DIALECTS) {
  const { parser } = require(path.join(parserDir, d + '.js'))
  assert.deepStrictEqual(parser.lexer.options, {})
  const width = Math.max(...Object.values(parser.symbols_)) + 1
  parser.invalidToken = width // one past every real symbol: no table entry
  const P = d.replace(/FOL$/, '').toUpperCase()

  const names = Array(width + 1).fill('')
  for (const [k, v] of Object.entries(parser.terminals_)) names[k] = v
  names[width] = 'invalid_character'

  // Dense table: 0 error, 1000+s shift, 2000+r reduce, 3000 accept, s goto.
  const table = []
  for (const row of parser.table) {
    const dense = Array(width).fill(0)
    for (const [k, a] of Object.entries(row)) {
      if (Array.isArray(a)) {
        assert(!Array.isArray(a[0]) && [1, 2, 3].includes(a[0]) && (a[1] || 0) < 1000)
        dense[k] = a[0] * 1000 + (a[1] || 0)
      } else dense[k] = a
    }
    table.push(...dense)
  }
  const defaults = parser.table.map((_, s) => {
    const a = parser.defaultActions[s]
    if (!a) return 0
    assert.strictEqual(a[0], 2)
    return a[1]
  })

  const lexCases = cases(parser.lexer.performAction)
  const lexer = []
  for (const r of parser.lexer.conditions.INITIAL.rules) {
    const token = lexToken(lexCases[r], parser)
    for (const a of parseRegex(parser.lexer.rules[r])) {
      const body = [token, a.trail, a.trailRanges.length, ...a.trailRanges.flat(), a.items.length]
      for (const it of a.items) body.push(it.min, it.many, it.ranges.length, ...it.ranges.flat())
      lexer.push(body.length + 1, ...body) // length prefix, including itself
    }
  }

  const actCases = cases(parser.performAction)
  const actions = []
  const starts = [0]
  const lhs = [0]
  const lens = [0]
  parser.productions_.forEach((p, r) => {
    if (r === 0) return
    starts.push(actions.length)
    actions.push(...action(actCases[r]))
    lhs.push(p[0])
    lens.push(p[1])
  })

  constant(P + '_TABLE', table)
  constant(P + '_DEFAULTS', defaults)
  constant(P + '_LEXER', lexer)
  constant(P + '_ACTIONS', actions)
  constant(P + '_STARTS', starts)
  constant(P + '_LHS', lhs)
  constant(P + '_LENS', lens)
  constant(P + '_NAMES', names.map(quoted), 'str')
  arms.push([d, P, width])
}
constant('STRINGS', strings.map(quoted), 'str')

out += `/// The generated data for one dialect.
pub struct Grammar {
    width: u64
    table: Vec<u32>
    defaults: Vec<u32>
    lexer: Vec<u32>
    actions: Vec<u32>
    starts: Vec<u32>
    lhs: Vec<u32>
    lens: Vec<u32>
    names: Vec<str>
}

priv fn owned(xs: [u32]) -> Vec<u32> {
    let out: Vec<u32> = Vec.with_capacity(xs.len())
    for x in xs { out.push(x) }
    out
}

priv fn owned_text(xs: [str]) -> Vec<str> {
    let out: Vec<str> = []
    for x in xs { out.push(x.clone()) }
    out
}

/// The tables for a canonical dialect name (a file name in parser/).
pub fn grammar(name: str) -> Option<Grammar> {
`
for (const [d, P, width] of arms) {
  out += `    if name == "${d}" {
        return .Some(Grammar {
            width: ${width}
            table: owned(${P}_TABLE)
            defaults: owned(${P}_DEFAULTS)
            lexer: owned(${P}_LEXER)
            actions: owned(${P}_ACTIONS)
            starts: owned(${P}_STARTS)
            lhs: owned(${P}_LHS)
            lens: owned(${P}_LENS)
            names: owned_text(${P}_NAMES)
        })
    }
`
}
out += `    .None
}
`
fs.writeFileSync(path.join(__dirname, '..', 'tables.blood'), out)
console.log(`tables.blood: ${out.length} bytes`)
