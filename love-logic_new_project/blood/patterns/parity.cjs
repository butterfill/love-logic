'use strict'

// Compares the port with the original modules. Loads the original CoffeeScript directly.
//   blood build patterns.cli.main -o /tmp/patterns-cli && node parity.cjs /tmp/patterns-cli [K/N]

const assert = require('node:assert/strict')
const { execFileSync } = require('node:child_process')
const path = require('node:path')

const cli = path.resolve(process.argv[2])
require('coffeescript/register')
const original = (name) => require(path.join(__dirname, '../..', name))
const old = { match: original('match'), substitute: original('substitute') }
const util = original('util')
const managers = original('dialect_manager/dialectManager')
const awFOL = managers.getParser('awFOL')

const call = (request) => {
  const out = execFileSync(cli, { input: JSON.stringify(request) + '\n', encoding: 'utf8' })
  const result = JSON.parse(out)
  if (result && result.error !== undefined) throw new Error(result.error)
  return result
}
const port = require('./index.cjs')(call)

const parse = (s) => awFOL.parse(s)
const json = (x) => (x === undefined ? undefined : JSON.parse(JSON.stringify(x)))
const outcome = (f) => {
  try { return { value: json(f()) } } catch (e) { return { error: e.message } }
}
// An optional `K/N` argument runs every Nth comparison from the Kth, so N shards can run at once.
const [shard, shards] = (process.argv[3] || '0/1').split('/').map(Number)
let seen = 0
let count = 0
// `make` builds fresh arguments each time, because some originals mutate theirs.
const compare = (label, make, run) => {
  if (seen++ % shards !== shard) return
  const expected = outcome(() => run(old, ...make()))
  const actual = outcome(() => run(port, ...make()))
  if (expected.error && !expected.error.startsWith('_internal')) {
    assert.ok(actual.error, `${label}: original threw "${expected.error}", port did not`)
  } else {
    assert.deepEqual(actual, expected, label)
  }
  count += 1
}

assert.deepEqual(port.substitute.subsForPNF, json(old.substitute.subsForPNF))
assert.deepEqual(port.substitute.subs_eliminate_redundancy, json(old.substitute.subs_eliminate_redundancy))

const term = (s) => parse(`F(${s})`).termlist[0]

// [expression, pattern], mostly from test/test.match.coffee.
const pairs = [
  ['not not A', 'not not φ'], ['not (not A and B)', 'not not φ'], ['not (A or (B arrow C))', 'not (φ or ψ)'],
  ['A or B', 'φ or φ'], ['A or A', 'φ or φ'], ['B or B', 'A or A'], ['F(x)', 'F(α)'],
  ['[a]F(a)', '[α]φ'], ['[a]', '[α]'], ['A', '[α] A'], ['F(a)', '[α]φ'], ['[b]F(a) and a=b', '[α]φ and α=b'],
  ['[a] F(a)', '[α]F(α)'], ['∀y Loves(b,y)', 'all τ φ'], ['exists y Loves(b,y)', 'all τ φ'],
  ['exists x exists y (F(x) and G(y))', 'exists τ1 exists τ2 (F(τ1) and G(τ2))'],
  ['a=b and b=a', 'α1=α2 and α1=α2'], ['F(b)', 'F(a)[a-->b]'], ['F(a)', 'F(a)[a-->b]'],
  ['a=b', '(a=a)[a-->α]'], ['a=b1 and a=b2', '((a=a) and (a=a))[a-->α]'],
  ['((F(a) or F(b)) and (F(b) and F(a)))', '((F(a) or F(a)) and (F(a) and F(a)))[a-->β]'],
  ['((F(a) or F(d)) and (F(c) and F(a)))', '((F(a) or F(a)) and (F(a) and F(a)))[a-->β]'],
  ['A and A', '(A and B)[B-->φ]'], ['A and A', '(φ and A)[φ-->φ]'], ['B and C and A', '(φ and φ and A)[φ-->φ]'],
  ['B and C and C and B and A', '(φ and φ and φ and φ and A)[φ-->ψ]'], ['B and C', '(A and B)[A-->B][B-->C]'],
  ['B and C and A', '(φ and φ and φ)[φ-->ψ][ψ-->χ]'], ['B and C and A', '((φ and φ)[φ-->ψ] and φ)[φ-->χ]'],
  ['B and C and A', '((A and A)[A-->B] and A)[B-->C]'],
  ['F(c,d) and F(a1,a2) and A', '(F(a,b) and F(a,b) and B)[B-->φ][a-->α][b-->β]'],
  ['F(c,d) and F(a,b) and A', '(F(a,b) and F(a,b) and B)[B-->φ][a-->α][b-->β]'],
  ['(F(c) and F(b) and F(a) and F(d))', '((F(c) and F(d) and F(c))[c-->α] and F(d))[d-->β]'],
  ['F(a) and F(b)', '(F(c) and F(b))[c-->x,x-->y,y-->z,z-->a]'],
  ['F(a) and F(b)', '((F(c) and F(b))[x-->a])[c-->x]'], ['a=a', 'x=x[x-->α]'], ['A', '(A and a=b)[a-->null]'],
]
for (const [e, p] of pairs) {
  const label = `${e} ~ ${p}`
  compare(`find ${label}`, () => [parse(e), parse(p)], (m, x, y) => m.match.find(x, y))
  compare(`findWithout ${label}`, () => [parse(e), parse(p)], (m, x, y) => m.match.findWithoutApplyingSubs(x, y))
  compare(`find given φ, α: ${label}`, () => [parse(e), parse(p), { φ: parse('A'), α: term('a') }],
    (m, x, y, z) => m.match.find(x, y, z))
  compare(`branches ${p}`, () => [parse(p)], (m, x) => {
    const seen = []
    m.match.doAfterApplyingSubstitutions(x, (c) => { seen.push(util.cloneExpression(c)) })
    return seen
  })
  compare(`inwards ${p}`, () => [parse(p)], (m, x) => m.match._moveAllSubsInwards(x))
  for (const o of [undefined, { noClone: true }]) {
    compare(`apply ${p}`, () => [parse(p), { φ: parse('F(x)'), α: term('a'), τ: term('x') }],
      (m, x, y) => m.match.apply(x, y, o))
  }
}

const sentences = [
  'A', 'A and B', 'A[A-->B]', '(A[A-->B] and C)[B-->D]', '((A and D)[A-->B])[B-->C]', 'A[A-->not not B]',
  'x=x[α-->τ][α-->null]', '(a=c and A)[a-->null]', '(b=c and A)[a-->null]', '[a]F(a)', 'not not A',
  'not (not not A & B)', 'not (not A and not (B or not C))', '(A ↔ B) ↔ (B and (A ↔ (A ↔ C)))',
  'not all z Loves(a,z)', 'P and all z Loves(a,z)', 'exists x F(x) or all z G(z)', 'A or (not a=a or not A)',
  'A or not A', '(B or A) or A', 'false or A', 'true and A',
]
const rules = { ...old.substitute.subsForPNF, ...old.substitute.subs_eliminate_redundancy }
for (const s of sentences) {
  compare(`applySubstitutions ${s}`, () => [parse(s)], (m, x) => m.substitute.applySubstitutions(x))
  for (const [from, to] of [[term('a'), term('b')], [parse('A'), parse('B or C')], [term('a'), null]]) {
    compare(`replace in ${s}`, () => [parse(s)], (m, x) => m.substitute.replace(x, { from, to }))
  }
  for (const [name, sub] of Object.entries(rules)) {
    compare(`doSub ${name} ${s}`, () => [parse(s)], (m, x) => m.substitute.doSub(x, sub))
    compare(`doSubRecursive ${name} ${s}`, () => [parse(s)], (m, x) => m.substitute.doSubRecursive(x, sub))
  }
  for (const t of sentences) {
    compare(`instance ${s} / ${t}`, () => [parse(s), parse(t)],
      (m, x, y) => m.substitute.isOneASubstitutionInstanceOfTheOther(x, y, rules.dbl_neg))
  }
}

const aToB = { type: 'substitution', from: term('a'), to: term('b') }
const propAToB = { type: 'substitution', from: parse('A'), to: parse('B') }
for (const s of ['a=x and F(α)', 'all x F(x)', '[a]F(a) and A', 'F(a)[a-->c]', '(A and φ)[A-->B]']) {
  compare(`addTerm ${s}`, () => [parse(s)], (m, x) => m.match._addSubToEveryTerm(x, aToB))
  compare(`addSentence ${s}`, () => [parse(s)], (m, x) => m.match._addSubToEverySentence(x, propAToB))
}

// The callback's result ends the enumeration and is returned.
compare('early exit', () => [parse('(a=a)[a-->b]')], (m, x) =>
  m.match.doAfterApplyingSubstitutions(x, (c) => (c.termlist[0].name === 'a' ? 'hello' : undefined)))
compare('isThereAWay', () => [parse('not not A')], (m, x) =>
  m.substitute.isThereAWayOfApplyingTheSubstitutionToMakeTheFunctionReturnTrue(x, rules.dbl_neg, (r) => r.letter === 'A'))

// Hats, from the Teller dialect.
const teller = original('parser/tellerFOL')
for (const s of ['Fa^', 'Fa']) {
  compare(`hat ${s}`, () => [teller.parse(s), teller.parse('φ[τ-->α^]')], (m, e, p) =>
    m.match.find(e, m.match.apply(p, { φ: teller.parse('Fx'), τ: teller.parse('Fx').termlist[0] })))
}

console.log(`${count} comparisons agree, plus both rule tables`)
