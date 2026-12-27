# Checks the natural deduction rules of every dialect against their meaning:
#
#   1. Each rule accepts at least one instance of its pattern.
#   2. No accepted sample has a countermodel with one or two objects.
#
# The steps are created from the patterns in the rules themselves, so there is nothing
# to add here when a rule is added or changed.  The only standard is validity: this does
# not show whether a rule is as the textbook has it.
#
# (Rules for trees are not included: see `test.logicbook_tree_rules`.)

expect = require('chai').expect
_ = require 'lodash'

fol = require '../../fol'
util = require '../../util'
evaluate = require('../../evaluate').evaluate
dialectManager = require '../../dialect_manager/dialectManager'
proof = require '../proof'

parse = fol.parseUsingSystemParser


# ----
# Creating steps

# What to replace the metavariables in rules with.
PROPOSITIONAL = [
  {'φ':'A', 'ψ':'B', 'χ':'C', 'φ1':'A', 'φ2':'B', 'ψ1':'A', 'ψ2':'B', 'ψ3':'C'}
  {'φ':'A', 'ψ':'A', 'χ':'B', 'φ1':'A', 'φ2':'A', 'ψ1':'A', 'ψ2':'B', 'ψ3':'A'}
]
IDENTITY = ( {'φ':phi} for phi in ['F(a)', 'F(b)', 'R(a,b)', 'R(a,a)', 'all x R(x,a)'] )
# Here `x` is the variable the rule’s quantifier binds.
QUANTIFIED = ( {'φ':phi, 'ψ':psi} for [phi, psi] in [
  ['F(x)', 'A'], ['F(x)', 'F(x)'], ['F(x)', 'F(a)'], ['A', 'A']
  ['R(x,a)', 'false'], ['R(x,a)', 'F(x)'], ['F(x)', 'R(x,a)']
  ['R(x,x)', 'exists x R(x,x)'], ['exists y R(x,y)', 'F(b)']
] )

toMatches = (sentences) ->
  matches = _.mapValues(sentences, (s) -> parse(s))
  for metavariable, term of {'τ':'x', 'α':'a', 'β':'b'}
    matches[metavariable] = parse("#{term}=#{term}").termlist[0]
  matches['α^'] = {type:'name_hat', name:'a^'}  # (Teller’s notation.)
  return matches

# Conclusions to try with every rule.  (We also try some based on the rule.)
CONCLUSIONS = (parse(s) for s in [
  'A', 'B', 'C', 'false', 'F(a)', 'F(b)', 'R(a,b)', 'R(b,a)', 'R(a,a)', 'R(b,b)', 'a=b'
  'exists x F(x)', 'all x F(x)', 'exists x R(x,x)', 'all x R(x,x)', 'exists x R(x,a)', 'all x R(x,a)'
  'exists y R(y,y)', 'all x exists y R(x,y)', 'all x (F(x) arrow A)', 'all x (R(x,a) arrow F(x))'
])

listPatterns = (requirement) ->
  return [requirement.pattern, requirement.sub.from, requirement.sub.to] if requirement.sub?
  return [requirement.pattern] unless requirement.type is 'subproof'
  return [requirement.premise.pattern, requirement.contents..., requirement.conclusion.pattern]

listMatchesToTry = (rule) ->
  patterns = _.flatten(listPatterns(r) for r in [rule._requirements.from..., rule._requirements.to])
  names = _.flatten(p.listMetaVariableNamesAsList() for p in patterns)
  sentences = PROPOSITIONAL
  sentences = IDENTITY if 'α' in names
  sentences = QUANTIFIED if 'τ' in names
  return (toMatches(s) for s in sentences)

# Returns null if a requirement like `ψ[α-->null]` is not met.
instantiate = (pattern, matches) -> pattern.clone().applyMatches(matches).applySubstitutions()

# Returns what the rule needs to be cited (each a list of the lines in a subproof, or
# a list of one line) and the conclusion the rule describes.
createStep = (rule, matches) ->
  {from, to} = rule._requirements
  if to.sub?
    # A rule of replacement.  Replace a part of a sentence, not the whole of it.
    embed = (pattern) ->
      sentence = parse('not (D arrow A)')
      sentence.left.right = instantiate(pattern, matches)
      return sentence
    return {cited:[[embed(to.sub.to)]], conclusion:embed(to.sub.from)}
  cited = ((instantiate(p, matches) for p in listPatterns(r)) for r in from)
  return {cited, conclusion:instantiate(to.pattern, matches)}

hasFreeVariables = ({cited, conclusion}) ->
  sentences = _.compact _.flatten(cited).concat([conclusion])
  return _.some(sentences, (s) -> s.type isnt 'box' and s.getFreeVariableNames().length > 0)

# Create a proof whose last line cites everything in `cited`, and return the last line.
# The single lines cited are premises if `asPremises`; otherwise they depend on nothing.
createLineCiting = (cited, asPremises) ->
  # (The first line is there because a proof cannot start with a subproof.)
  lines = [{text:'| A   premise', sentence:parse('true')}]
  numbers = []
  for sentences in cited
    first = lines.length + 1
    if sentences.length is 1
      lines.push {text:"| A   #{if asPremises then 'premise' else 'reit 1'}", sentence:sentences[0]}
      numbers.push first
    else
      for sentence, idx in sentences
        lines.push {text:"|| A   #{if idx is 0 then 'premise' else 'reit 1'}", sentence}
      numbers.push "#{first}-#{lines.length}"
      lines.push {text:'|'}
  lines.push {text:"| A   reit #{numbers.join(', ')}"}
  theProof = proof.parse (l.text for l in lines).join('\n')
  throw new Error(theProof) if _.isString(theProof)
  for {sentence}, idx in lines when sentence?
    theProof.getLine(idx+1).sentence = sentence
  return theProof.getLine(lines.length)


# ----
# Finding countermodels

# Every way of choosing one value for each key of `options`.
listChoices = (options) ->
  choices = [{}]
  for key, values of options
    choices = _.flatten( (_.assign({}, c, {"#{key}":v}) for v in values) for c in choices )
  return choices

listSubsets = (list) ->
  subsets = [[]]
  subsets.push((s.concat([item]) for s in subsets)...) for item in list
  return subsets

# Remove boxes, and treat hatted names as names.
prepare = (sentence) ->
  return parse('true') if sentence.type is 'box'
  sentence = util.cloneExpression(sentence)
  delete sentence.box
  return util.walk sentence, (e) ->
    e.type = 'name' if e?.type is 'name_hat'

getNamesIn = (sentences) -> _.uniq _.flatten(s.getNames() for s in sentences)

# Is there a world in which everything cited holds but `conclusion` is false?
# To hold, a subproof’s premise must be false or all its other lines true.  Anything cited
# must hold no matter what is named by names which do not occur in a premise.
findCountermodel = (cited, conclusion, asPremises) ->
  cited = ( (fol._decorate(prepare(s)) for s in sentences) for sentences in cited )
  conclusion = fol._decorate(prepare(conclusion))
  all = _.flatten(cited).concat([conclusion])
  names = getNamesIn(all)
  arbitraryNames = names
  arbitraryNames = _.difference(names, getNamesIn(s[0] for s in cited when s.length is 1)) if asPremises
  letters = _.uniq _.flatten(s.getSentenceLetters() for s in all)
  predicates = _.uniq _.flatten(_.pluck(s.getPredicates(), 'name') for s in all)

  holds = ([first, others...], world) ->
    return evaluate(first, world) if others.length is 0
    return not evaluate(first, world) or _.every(others, (s) -> evaluate(s, world))

  for domain in [[1], [1,2]]
    pairs = _.flatten( ([x,y] for y in domain) for x in domain )
    extensions = {F:listSubsets([x] for x in domain), R:listSubsets(pairs)}
    reassignments = listChoices _.zipObject([n, domain] for n in arbitraryNames)
    options = _.zipObject([l, [true, false]] for l in letters)
    nameAssignments = listChoices _.zipObject([n, domain] for n in names)
    predicateAssignments = listChoices _.pick(extensions, predicates)
    for values in listChoices(options)
      for theNames in nameAssignments
        for thePredicates in predicateAssignments
          world = _.assign {domain, names:theNames, predicates:thePredicates}, values
          continue if evaluate(conclusion, world)
          citedHold = _.every cited, (sentences) -> _.every reassignments, (r) ->
            holds(sentences, _.assign({}, world, {names:_.assign({}, theNames, r)}))
          return world if citedHold
  return undefined


# ----

# `rules` contains rules, lists of rules, and objects containing these.
listRules = (rules, path=[]) ->
  return [{name:path.join(' '), rule:rules}] if rules.type is 'rule'
  return _.flatten( listRules(v, path.concat(k)) for k, v of rules when _.isObject(v) )

# Returns a description of the first problem found, if any.
findProblem = (rule) ->
  steps = _.reject((createStep(rule, m) for m in listMatchesToTry(rule)), hasFreeVariables)
  candidates = _.uniq _.compact(CONCLUSIONS.concat(_.pluck(steps, 'conclusion'))), String
  acceptsWhatItDescribes = false
  for {cited, conclusion} in steps
    for asPremises in [true, false]
      line = createLineCiting(cited, asPremises)
      for candidate in candidates
        line.sentence = candidate
        continue unless rule.check(line)
        acceptsWhatItDescribes = true if conclusion? and candidate.isIdenticalTo(conclusion)
        if findCountermodel(cited, candidate, asPremises)
          return "accepts #{(s.join(' ... ') for s in cited).join('; ')} ⊢ #{candidate}"
  return "does not accept what it describes" unless acceptsWhatItDescribes
  return undefined

describe "countermodel search", ->
  it "distinguishes a name in a premise from an arbitrary name", ->
    cited = [[parse('F(a)')]]
    conclusion = parse('all x F(x)')
    # Generalizing from a premise fails only when there is another object.
    world = findCountermodel(cited, conclusion, true)
    expect(world.domain).to.have.length(2)
    expect(evaluate(cited[0][0], world)).to.be.true
    expect(evaluate(conclusion, world)).to.be.false
    expect(findCountermodel(cited, conclusion, false)).to.be.undefined

describe "the natural deduction rules", ->
  previousDialect = undefined
  before () -> previousDialect = fol.getCurrentDialectNameAndVersion()
  after () -> fol.setDialect(previousDialect)

  for {name} in fol.getAllDialectNamesAndDescriptions()
    do (dialect=name) ->
      it "of #{dialect} accept an instance of each pattern and pass the small-model checks", ->
        @timeout 60000
        fol.setDialect(dialect)
        problems = {}
        for {name, rule} in listRules(dialectManager.getCurrentRules()) when name isnt 'premise'
          problem = findProblem(rule)
          problems[name] = problem if problem?
        expect(problems).to.deep.equal({})
