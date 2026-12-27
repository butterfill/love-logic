'use strict'

// A drop-in for proofs/rule.coffee whose checking is done in Blood.
//
//   const rule = require('./blood/deduction/index.cjs')(call, { fol })
//
// `call(plainObject)` hands a request to `deduction.dispatch` and synchronously returns the
// decoded response, throwing if it is an `{error}`. See README.md.

const ATTRIBUTES = [
  'substitutions', 'from', 'to', 'box', 'term', 'boundVariable', 'termlist',
  'left', 'right', 'type', 'name', 'letter', 'value',
]

// The AST without parser locations, symbols or the functions `fol._decorate` adds.
const plain = (e) => {
  if (e === null || typeof e !== 'object') return e
  if (Array.isArray(e)) return e.map(plain)
  const out = {}
  for (const key of ATTRIBUTES) if (key in e && e[key] !== undefined) out[key] = plain(e[key])
  return out
}

const plainMatches = (matches) => {
  const out = {}
  if (matches && typeof matches === 'object') {
    for (const key of Object.keys(matches)) if (matches[key] !== undefined) out[key] = plain(matches[key])
  }
  return out
}

const formOf = (requirement) => String(requirement).replace(/-->/g, '/')

module.exports = (call, deps = {}) => {
  let parser
  let nextRuleId = 1
  const ruleIds = new WeakMap()
  const idOf = (rule) => {
    if (rule === null || typeof rule !== 'object') return 0
    if (!ruleIds.has(rule)) ruleIds.set(rule, nextRuleId++)
    return ruleIds.get(rule)
  }

  const parse = (text, withParser) => {
    if (deps.fol) return deps.fol.parse(text, withParser)
    if (deps.parse) return deps.parse(text, withParser)
    throw new Error('deduction: pass `{ fol }` or `{ parse }` as the second argument to write rules as text')
  }
  const toPattern = (sentence) => (typeof sentence === 'string' ? parse(sentence, parser) : sentence)
  const toName = (name) => (typeof name === 'string' ? toPattern(`F(${name})`).termlist[0] : name)

  // ---- Proof snapshots ----

  // `lines` are extra roots, for lines that do not belong to a proof.
  const snapshot = (start, { citations = false, tried = new Set(), lines = [] } = {}) => {
    const objects = [null]
    const ids = new Map()
    const visit = (item) => {
      if (ids.has(item)) return
      ids.set(item, objects.length)
      objects.push(item)
      if (item.type === 'block') item.content.forEach(visit)
    }
    for (const item of [start, ...lines]) {
      if (!item) continue
      let root = item
      while (root.parent) root = root.parent
      visit(root)
      visit(item)
    }

    const refs = (list) => list.map((x) => ids.get(x)).filter(Boolean)
    // Citations are found by searching upwards, so only look for the ones that are needed:
    // those of `start`, and of the lines before it (for `previousLineCitesSameLines`).
    const wanted = new Set([start])
    for (let p = start && start.prev; p; p = p.prev) {
      wanted.add(p)
      if (p.sentence) break
    }
    const cites = new Map()
    const citedBy = new Map()
    for (const item of objects) {
      if (!item || !item.getCitedLines || !(citations || wanted.has(item))) continue
      const cited = refs(item.getCitedLines())
      cites.set(item, cited)
      for (const id of new Set(cited)) {
        if (!citedBy.has(id)) citedBy.set(id, [])
        citedBy.get(id).push(ids.get(item))
      }
    }

    const items = objects.slice(1).map((item) => {
      const out = { type: item.type }
      if (item.parent) out.parent = ids.get(item.parent)
      if (item.prev) out.prev = ids.get(item.prev)
      if (item.next) out.hasNext = true
      if (item.number !== undefined && item.number !== null) out.number = String(item.number)
      if (item.type === 'block') {
        out.content = refs(item.content)
        out.closed = item.content.some((x) => x.type === 'close_branch')
        return out
      }
      if (item.sentence) out.sentence = plain(item.sentence)
      const justification = item.justification
      out.premise = Boolean(justification && justification.rule && justification.rule.connective === 'premise')
      if (item.canBeDecomposed) out.decomposable = item.canBeDecomposed()
      else out.decomposable = true
      if (cites.has(item)) out.cites = cites.get(item)
      if (item === start && item.getCitedBlocks) out.blocks = refs(item.getCitedBlocks())
      if (citations && citedBy.has(ids.get(item))) out.citedBy = citedBy.get(ids.get(item))
      if (tried.has(item)) out.tried = true
      if (item.rulesChecked) {
        out.rulesChecked = item.rulesChecked.map(({ rule, matches }) => ({ rule: idOf(rule), matches: plainMatches(matches) }))
      }
      return out
    })
    return { objects, ids, items }
  }

  // Send one request about `line`. When the answer depends on a line that has not been checked
  // yet, Blood names it; check it with the proof's own `.verifyTree` and ask again.
  const ask = (line, options, makeRequest) => {
    const tried = new Set()
    for (;;) {
      const snap = snapshot(line, { ...options, tried })
      const response = call({ line: snap.ids.get(line) || 0, items: snap.items, ...makeRequest(snap) })
      if (response && response.error) throw new Error(response.error)
      if (response.need) {
        const unchecked = snap.objects[response.need]
        if (tried.has(unchecked)) throw new Error('deduction: the same line was asked for twice')
        tried.add(unchecked)
        unchecked.verifyTree()
        continue
      }
      for (const { line: at, text, ifNone } of response.messages || []) {
        const { status } = snap.objects[at]
        if (ifNone) status.addMessageIfNoneAlready(text)
        else status.addMessage(text)
      }
      return response
    }
  }
  const matchesOrFalse = (response) => (response.ok ? response.matches : false)

  // ---- Requirements ----

  // Every native requirement and `.where` clause carries a function describing itself to Blood.
  const DESCRIBE = Symbol('describe')
  const describe = (requirement, line, snap) => {
    if (!requirement || !requirement[DESCRIBE]) {
      throw new Error('deduction: .from and .to only take requirements made by this module (custom checks can go in .where)')
    }
    return { ...requirement[DESCRIBE](line, snap), text: formOf(requirement) }
  }
  const requirement = (describeIt, extra = {}) => {
    const made = {
      ...extra,
      [DESCRIBE]: describeIt,
      check(line, priorMatches) {
        return matchesOrFalse(ask(line, { citations: made.needsCitations }, (snap) => ({
          op: 'requirement',
          requirement: describe(made, line, snap),
          ticks: made.ticks ? made.ticks(line, snap) : [],
          matches: plainMatches(priorMatches),
        })))
      },
    }
    return made
  }

  function matches(sentence) {
    const pattern = toPattern(sentence)
    const checks = []
    const adder = (kind) => function (name) {
      checks.push(name === undefined ? { kind } : { kind, name: plain(toName(name)) })
      return this
    }
    const part = requirement(() => ({ kind: 'matches', pattern: plain(pattern), checks }), {
      pattern,
      toString: () => pattern.toString(),
      isNewName: adder('isNewName'),
      isNotInAnyUndischargedPremise: adder('isNotInAnyUndischargedPremise'),
      doesNotContainName: adder('doesNotContainName'),
      isName: adder('isName'),
      branches() {
        this.isBranchingRule = true
        checks.push({ kind: 'branches' })
        return this
      },
      doesntBranch: adder('doesntBranch'),
    })
    part.and = part
    return part
  }
  const toRequirement = (r) => (typeof r === 'string' ? matches(r) : r)

  function branch(sentence) {
    return matches(sentence).and.branches()
  }

  function replace(sentence, sub) {
    const pattern = toPattern(sentence)
    sub.from = toPattern(sub.from)
    sub.to = toPattern(sub.to)
    return requirement(() => ({ kind: 'replace', pattern: plain(pattern), from: plain(sub.from), to: plain(sub.to) }), {
      toString: () => `${pattern}[${sub.from}-->${sub.to}]`,
    })
  }

  function subproof(premisePattern, conclusionPattern) {
    const parts = [toRequirement(premisePattern), toRequirement(conclusionPattern)]
    const contained = []
    return requirement((line, snap) => ({
      kind: 'subproof',
      parts: parts.map((p) => describe(p, line, snap)),
      contains: contained.flat().map(plain),
    }), {
      type: 'subproof',
      contains(...sentences) {
        contained.push(sentences.map(toPattern))
        return this
      },
      toString: () => `${parts[0]} ⊢ ${parts[1]}` +
        contained.map((c) => `, where this subproof contains ${c.join(' and ')}`).join(''),
    })
  }

  const premise = () => requirement(() => ({ kind: 'premise' }))
  const premiseInTreeProof = () => requirement(() => ({ kind: 'premiseInTreeProof' }))
  const closeBranch = () => requirement(() => ({ kind: 'closeBranch' }))
  const openBranch = (theRules) => {
    const made = requirement(() => ({ kind: 'openBranch' }))
    made.needsCitations = true
    made.ticks = (line, snap) => line.findAllAbove((item) => item.type === 'line' && item.sentence)
      .map((item) => ({ item: snap.ids.get(item), ...describeTick(theRules.getTickChecker(item.sentence)) }))
    return made
  }

  // ---- `.where` clauses ----

  const where = (describeIt) => ({
    [DESCRIBE]: describeIt,
    check: (line, priorMatches, rule) => matchesOrFalse(ask(line, {}, () => ({
      op: 'where', where: describeIt(), ruleId: idOf(rule), matches: plainMatches(priorMatches),
    }))),
  })
  const previousLineMatches = (sentence) => {
    const pattern = typeof sentence === 'string' ? parse(sentence) : sentence
    return where(() => ({ kind: 'previousLineMatches', pattern: plain(pattern) }))
  }
  const previousLineCitesSameLines = () => where(() => ({ kind: 'previousLineCitesSameLines' }))
  const ruleIsAppliedToEveryExistingConstantAndANewConstant = (name) => where(() => ({ kind: 'everyConstant', name }))

  // ---- Rules ----

  class Rule {
    constructor(first) {
      const requirement = toRequirement(first)
      this._requirements = { from: requirement ? [requirement] : [], to: undefined }
      this.whereReqs = []
      this.andAlso = this
    }

    and(r) {
      this._requirements.from.push(toRequirement(r))
      return this
    }

    to(r) {
      if (this._requirements.to) throw new Error('You cannot specify `.to` more than once in a single rule.')
      this._requirements.to = toRequirement(r)
      if (this._requirements.to.isBranchingRule) this.isBranchingRule = true
      return this
    }

    where(r) {
      this.whereReqs.push(r)
      return this
    }

    check(line) {
      const { from, to } = this._requirements
      // Leading native `.where` clauses go with the request; from the first custom one on, run them here.
      const firstCustom = this.whereReqs.findIndex((r) => !r[DESCRIBE])
      const split = firstCustom === -1 ? this.whereReqs.length : firstCustom
      const all = to ? [to, ...from] : from
      const response = ask(line, { citations: all.some((r) => r.needsCitations) }, (snap) => ({
        op: 'check',
        rule: {
          id: idOf(this),
          name: line.getRuleName(),
          from: from.map((r) => describe(r, line, snap)),
          to: to ? describe(to, line, snap) : null,
          where: this.whereReqs.slice(0, split).map((r) => r[DESCRIBE]()),
        },
        ticks: all.flatMap((r) => (r.ticks ? r.ticks(line, snap) : [])),
      }))
      if (!response.ok) return false
      let current = response.matches
      for (const r of this.whereReqs.slice(split)) {
        current = r.check(line, current, this)
        if (current === false) return false
      }
      if (!line.rulesChecked) line.rulesChecked = []
      line.rulesChecked.push({ rule: this, matches: current })
      return true
    }
  }
  Rule.prototype.type = 'rule'

  // Plain functions, because existing code calls these with `new` as well.
  function from(r) {
    return new Rule(r)
  }
  function to(r) {
    return new Rule().to(r)
  }

  // ---- Ticks (tree proofs) ----

  const describeTick = (checker) => {
    if (!checker[DESCRIBE]) throw new Error('deduction: tick checkers must be made with this module’s `tickIf`')
    return checker[DESCRIBE]()
  }
  const tickChecker = (describeIt) => ({
    [DESCRIBE]: describeIt,
    checkIsDecomposedInEveryNonClosedBranch: (line) => ask(line, { citations: true }, (snap) => ({
      op: 'tickEverywhere', ticks: [{ item: snap.ids.get(line), ...describeIt() }],
    })).ok,
    checkIsDecomposedInTheseLines: (line, lines) => ask(line, { citations: true, lines }, (snap) => ({
      op: 'tickInLines', ticks: [{ item: snap.ids.get(line), ...describeIt() }], lines: lines.map((l) => snap.ids.get(l)),
    })).ok,
  })
  // As in rule.coffee, a rule passed on its own (not in a list) counts as an empty rule set.
  const idsOf = (ruleSet) => (Array.isArray(ruleSet) ? ruleSet.map(idOf) : [])
  const alwaysTicked = {
    [DESCRIBE]: () => ({ kind: 'always' }),
    checkIsDecomposedInEveryNonClosedBranch: () => true,
    checkIsDecomposedInTheseLines: () => true,
  }
  const tickIf = {
    someRuleAppliedInEveryBranch: (ruleSet) => tickChecker(() => ({ kind: 'some', rules: idsOf(ruleSet) })),
    allRulesAppliedInEveryBranch: (ruleSet) => tickChecker(() => ({ kind: 'all', rules: idsOf(ruleSet) })),
    ruleAppliedAtLeastOnceAndAppliedToEveryExistingConstant: (rule) => {
      const fromPattern = rule._requirements.from[0].pattern
      const toPattern = rule._requirements.to.pattern
      const known = fromPattern.listMetaVariableNamesAsList()
      const added = [...new Set(toPattern.listMetaVariableNamesAsList())].filter((n) => !known.includes(n))
      if (added.length !== 1) {
        throw new Error(`ruleAppliedAtLeastOnceAndAppliedToEveryExistingConstant contract broken, ${added}`)
      }
      return tickChecker(() => ({ kind: 'each', from: plain(fromPattern), to: plain(toPattern), var: added[0] }))
    },
  }

  const setRuleSets = (rules) => {
    for (const key of Object.keys(rules)) {
      const value = rules[key]
      if (value === null || typeof value !== 'object') continue
      if (value.type === 'rule') {
        if (!value.ruleSet) value.ruleSet = [value]
        continue
      }
      if (Array.isArray(value)) for (const rule of value) rule.ruleSet = value
      setRuleSets(value)
    }
  }
  const makeTickCheckers = (rules, checkers) => {
    setRuleSets(rules)
    rules.getTickChecker = (sentence) => {
      const checker = checkers[sentence.type]
      if (!checker) return alwaysTicked
      if (typeof checker.checkIsDecomposedInEveryNonClosedBranch === 'function') return checker
      // One level further in, for rules like `not and decomposition`.
      return (sentence.left && checker[sentence.left.type]) || alwaysTicked
    }
  }

  // ---- Helpers ----

  // Returns the item found, as `line.findAbove` does, or false.
  const doesALineAboveContainThisName = (name, line) => {
    const { ok } = ask(line, {}, () => ({ op: 'nameAbove', name }))
    return ok && line.findAbove((item) => item.type === 'line' && item.sentence && item.sentence.getNames().includes(name))
  }
  const linesContainPatterns = (lines, patterns, priorMatches) => matchesOrFalse(
    ask(lines[0], { lines }, (snap) => ({
      op: 'linesContain', lines: lines.map((l) => snap.ids.get(l)), patterns: patterns.map(plain), matches: plainMatches(priorMatches),
    })),
  )
  const _permutations = (list) => (list.length === 0 ? [[]] : list.flatMap((head, i) => (
    _permutations([...list.slice(0, i), ...list.slice(i + 1)]).map((rest) => [head, ...rest]))))

  return {
    setParser: (aParser) => { parser = aParser },
    from, to, matches, branch, replace, subproof,
    premise, premiseInTreeProof, closeBranch, openBranch,
    previousLineMatches, previousLineCitesSameLines, ruleIsAppliedToEveryExistingConstantAndANewConstant,
    tickIf, makeTickCheckers,
    doesALineAboveContainThisName, linesContainPatterns, _permutations,
    _notImplementedYet: (line) => {
      throw new Error(`the rule \`${line.justification.rule.connective}\` (or some part of it) is not implemented yet!`)
    },
  }
}
