'use strict'
// Differential test: the Blood parser against the original Jison parsers.
// Usage: node tools/compare.cjs PATH_TO_CLI_BINARY [RANDOM_CASES_PER_DIALECT] [SEED] [DIALECT]
// Dialects are independent, so they can be compared in parallel processes.
// Build the binary with: blood build syntax.cli.main -o /tmp/syntax-cli
const { spawnSync } = require('child_process')
const path = require('path')

const [bin, count = '20000', seedArg = '1', only] = process.argv.slice(2)
const parserDir = path.join(__dirname, '..', '..', '..', 'parser')
const DIALECTS = ['awFOL', 'copiFOL', 'forallxFOL', 'logicbookFOL', 'tellerFOL'].filter(d => !only || d === only)

let seed = Number(seedArg)
const random = n => { // mulberry32
  seed = (seed + 0x6D2B79F5) | 0
  let t = Math.imul(seed ^ (seed >>> 15), 1 | seed)
  t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t
  return ((t ^ (t >>> 14)) >>> 0) % n
}
const pick = xs => xs[random(xs.length)]

const BINARY = ['and', 'AND', '&', '∧', '•', 'or', '∨', '+', 'ǀǀ', '|', 'arrow', '->', '⇒', '→', '⊃', '↔', '≡', '⇔',
  'double_arrow', '<->', 'nor', '↓', 'nand', '↑']
const NOT = ['not ', 'Not ', '¬', '~', '˜', '!']
const QUANTIFIER = ['all ', '∀', 'every ', 'some ', 'exists ', '∃', 'All ']
const LETTER = ['A', 'P2', 'B', 'Z10', 'p', 's1', 'φ', 'ψ1', 'χ', 'true', 'false', '⊥', '_|_', 'contra', 'contradiction', 'True']
const NAME = ['a', 'b2', 'c', 'd', 'α', 'τ1', 'β', 'a^', 'α^', 'm']
const VARIABLE = ['x', 'y', 'z1', 'w', 't', 'e', 'τ', 'α']
const SPACES = ['', ' ', ' ', '  ', '\n', '\r\n', '\t', '\r', '\u00a0', '\u2028 ', '\n\u2028  ', '\n  \n ']
const JUNK = ['(', ')', '[', ']', ',', '-->', '=', 'null', 'NULL', '#', '😀', '\ud83d', '\udc00', '"', '\\', '\u0001', '^', '9',
  'truex', 'contrary', 'everyone', 'F', 'Fx', 'F(', 'Orange(a)', 'Bacd', 'abc', 'é', '\ufeff', '{', '$', 'A'.repeat(25), 'F' + '1'.repeat(24)]

const sp = () => pick(SPACES)
const term = () => pick(random(2) ? NAME : VARIABLE)
const terms = sep => Array.from({ length: 1 + random(3) }, term).join(sep)
function substitution (depth) {
  const s = random(2)
    ? `${term()}-->${random(4) ? term() : 'null'}`
    : `${formula(depth - 1)} --> ${random(4) ? formula(depth - 1) : 'null'}`
  return s
}
let current // the dialect being sampled; most samples use its own notation
const aw = () => (current === 'awFOL') === (random(30) !== 0)
const bare = () => ['awFOL', 'forallxFOL'].includes(current) === (random(30) !== 0)
function formula (depth) {
  if (depth <= 0) {
    switch (random(5)) {
      case 0:
      case 1: return aw() ? `F(${terms(',' + sp())})` : `R1${terms('')}`
      case 2: return `${term()}${sp()}=${sp()}${term()}`
      default: return pick(LETTER)
    }
  }
  const f = () => formula(depth - 1)
  switch (random(9)) {
    case 0: return pick(NOT) + sp() + f()
    case 1:
    case 2: return bare() ? `${pick(QUANTIFIER)}${pick(VARIABLE)} ${f()}` : `(${pick(QUANTIFIER)}${pick(VARIABLE)})${sp()}${f()}`
    case 3: return random(3) ? f() : `(${pick(VARIABLE)})${sp()}${f()}`
    case 4: return `${f()}[${Array.from({ length: 1 + random(3) }, () => substitution(depth)).join(',')}]`
    case 5: return `(${sp()}${f()}${sp()})`
    default: return `(${f()} ${sp()}${pick(BINARY)} ${sp()}${f()})`
  }
}
function sample () {
  if (random(8) === 0) { // token soup
    return Array.from({ length: random(9) }, () => pick(pick([JUNK, LETTER, NAME, VARIABLE, BINARY, NOT, QUANTIFIER, SPACES]))).join(pick(['', ' ']))
  }
  let s = formula(random(5))
  if (random(3) === 0) s = s.replace(/^\(([^]*)\)$/, '$1')
  if (random(8) === 0) s = `[${term()}]${sp()}${random(5) ? s : ''}`
  if (random(5) === 0) { // damage it
    const i = random(s.length + 1)
    s = s.slice(0, i) + pick([pick(JUNK), '', pick(BINARY)]) + s.slice(i + random(3))
  }
  return sp() + s + sp()
}

const cases = []
const fixed = ['', ' ', '\n', 'A', 'A and B', 'A arrow B arrow C', 'A\nand\n\nB C', '[a]', '[a]F(a)', 'φ[α-->null][ψ-->A,A-->B]',
  '('.repeat(3000) + 'A' + ')'.repeat(3000), 'not '.repeat(3000) + 'A', 'A and '.repeat(3000) + 'B']
for (const dialect of DIALECTS) {
  current = dialect
  for (const text of fixed) cases.push({ dialect, text })
  for (let i = 0; i < Number(count); i++) cases.push({ dialect, text: sample() })
}

const parsers = Object.fromEntries(DIALECTS.map(d => [d, require(path.join(parserDir, d + '.js'))]))
const run = spawnSync(bin, { input: cases.map(c => JSON.stringify({ method: 'parse', ...c })).join('\n') + '\n', maxBuffer: 2 ** 31 - 1 })
if (run.status !== 0) throw new Error(`exit ${run.status} ${run.signal}: ${run.stderr}`)
const lines = run.stdout.toString('utf8').trimEnd().split('\n')
if (lines.length !== cases.length) throw new Error(`${lines.length} answers for ${cases.length} cases`)

const stats = {}
let bad = 0
cases.forEach(({ dialect, text }, i) => {
  let want
  let kind = 'ast'
  try { want = parsers[dialect].parse(text) } catch (e) { want = { error: e.message }; kind = 'error' }
  want = JSON.stringify(want) // byte for byte, so key order counts too
  stats[dialect] = stats[dialect] || { ast: 0, error: 0 }
  stats[dialect][kind]++
  if (lines[i] !== want && bad++ < 5) {
    console.log(`MISMATCH ${dialect} ${JSON.stringify(text)}\n  want ${want}\n  got  ${lines[i]}`)
  }
})
console.log(stats)
console.log(`${cases.length} cases, ${bad} mismatches`)
process.exitCode = bad ? 1 : 0
