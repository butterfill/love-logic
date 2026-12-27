'use strict'

// Runs the existing proof tests with proofs/rule.coffee swapped for the Blood engine.
//
//   blood build deduction.cli.main -o .blood/deduction-cli
//   node test/parity.cjs [test-name...]      e.g. rule fitch_rules
//
// `--original` runs the same tests on the untouched module, for comparison.

const { spawnSync } = require('node:child_process')
const Module = require('node:module')
const path = require('node:path')

const root = path.resolve(__dirname, '../../..')
const binary = process.env.DEDUCTION_CLI || path.resolve(__dirname, '../.blood/deduction-cli')
const load = (name) => require(require.resolve(name, { paths: [root] }))
load('coffeescript/register')

const args = process.argv.slice(2)
const original = args.includes('--original')
const picked = args.filter((a) => !a.startsWith('--'))
let calls = 0

const call = (request) => {
  calls += 1
  const run = spawnSync(binary, { input: JSON.stringify(request), encoding: 'utf8', maxBuffer: 1 << 28 })
  if (run.error) throw run.error
  if (run.status !== 0) throw new Error(`deduction-cli exited ${run.status}: ${run.stderr}`)
  const response = JSON.parse(run.stdout)
  if (response.error) throw new Error(response.error)
  return response
}

if (!original) {
  const target = path.join(root, 'proofs/rule.coffee')
  let replacement
  const realLoad = Module._load
  Module._load = function (request, parent, isMain) {
    if (/(^|\/)rule$/.test(request) && Module._resolveFilename(request, parent, isMain) === target) {
      replacement = replacement || require('../index.cjs')(call, { fol: require(path.join(root, 'fol')) })
      return replacement
    }
    return realLoad.apply(this, arguments)
  }
}

// `--dump=FILE` records how every proof the tests parse ends up: what was verified, with which
// messages and matches. The files made with and without `--original` should be the same.
const dump = (args.find((a) => a.startsWith('--dump=')) || '').slice('--dump='.length)
const proofs = []
if (dump) {
  const blockParser = require(path.join(root, 'proofs/block_parser'))
  const { parse } = blockParser
  blockParser.parse = (...a) => {
    const proof = parse(...a)
    proofs.push(proof)
    return proof
  }
}
const describeProof = (proof) => {
  const { cloneExpression } = require(path.join(root, 'util'))
  const out = []
  proof.walk({
    visit(item) {
      if (item.type === 'block' || !item.status) return undefined
      const uses = (item.rulesChecked || []).map(({ matches }) => (
        // rule.coffee sometimes records a bare `true` in place of the matches.
        matches === true ? null : Object.keys(matches).sort().map((k) => [k, sorted(cloneExpression(matches[k]))])))
      out.push({ number: item.number, text: item.originalText, verified: item.status.verified, messages: item.status.messages, uses })
      return undefined
    },
  })
  return out
}
const sorted = (e) => {
  if (e === null || typeof e !== 'object') return e
  if (Array.isArray(e)) return e.map(sorted)
  return Object.fromEntries(Object.keys(e).sort().map((k) => [k, sorted(e[k])]))
}

const Mocha = load('mocha')
const mocha = new Mocha({ reporter: 'dot', timeout: 60000 })
const all = ['rule', 'add_verification', 'proof', 'fitch_rules', 'forallx_rules', 'teller_rules', 'logicbook_tree_rules']
for (const name of picked.length ? picked : all) mocha.addFile(path.join(root, `proofs/test/test.${name}.coffee`))
const log = console.log
mocha.run((failures) => {
  log(`${original ? 'original' : 'blood'}: ${failures} failures, ${calls} calls into Blood`)
  if (dump) require('node:fs').writeFileSync(dump, proofs.map((p) => JSON.stringify(describeProof(p), null, 1)).join('\n'))
  process.exitCode = failures ? 1 : 0
})
