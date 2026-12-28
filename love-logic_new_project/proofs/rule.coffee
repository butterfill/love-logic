# Module for creating requirements on lines of a proof expressed like this:
#     `rule.from('not not φ').to('φ')`
# and:
#     `rule.from( rule.subproof('φ','contradiction') ).to('not φ') `
#
# Having created a rule, use `.check` to see whether a line conforms to the rule:
#     `rule.from( rule.subproof('φ','contradiction') ).to('not φ').check(line)`
#
# Or use `.match` to see whether a line conforms to the rule without recording anything:
# it returns the matches and any messages for the proof writer.  Within this module, checking
# whether requirements are met never changes the line.  Instead the functions that do this
# are given `explain`, which they call with a message.
#
# Note that this module doesn't care at all about the actual justification given.
# (It does care about which lines or subproofs are cited; but it does not 
# check whether the proof writer can cite these lines or subproofs (`add_verification`
# does that job).)
#
# This module depends on `add_line_numbers.to`, `add_status.to` and `add_sentences.to` 
# have been applied to any proof it sees.
#
# Terminology: a `matches` object is a map from metavariables (like `φ` and `α`) to
# the expressions or terms they have matched (see the core module `substitute.findMatches`).
#

_ = require 'lodash'

util = require '../util'
substitute = require '../substitute'
normalForm = require '../normal_form'
fol = require '../fol'


# Rules can be written using any parser.
# (Note that the parser in which the rules are written doesn’t have to be
# the parser in which proofs are written).
parser = undefined 
exports.setParser = (aParser) ->
  parser = aParser



# Add the `.ruleSet` property to each rule.
# This makes it easy to see which rules must all be 
# applied in order to tick a line of the tree proof.
_decorateRulesForTrees = (rules) ->
  for key of rules
    if rules[key].type is 'rule'
      rule = rules[key]
      rule.ruleSet ?= [rule] 
      continue
    if _.isArray(rules[key])
      listOfRules = rules[key]
      for rule in listOfRules
        rule.ruleSet = listOfRules
    if _.isObject(rules[key])
      _decorateRulesForTrees(rules[key])

makeTickCheckers = (rulesObject, tickCheckers) ->
  _decorateRulesForTrees( rulesObject )
  
  dummyTrueTickChecker = {
    checkIsDecomposedInEveryNonClosedBranch : () -> true
    checkIsDecomposedInTheseLines : () -> true
  }
  
  rulesObject.getTickChecker = (sentence) ->
    theTickChecker = tickCheckers[sentence.type] 
    # Default to true
    return dummyTrueTickChecker unless theTickChecker?
    if _.isFunction(theTickChecker.checkIsDecomposedInEveryNonClosedBranch)
      return theTickChecker
    else
      # We need to go one level further into the tickChecker object.
      # This is for rules like `not and decomposition`
      sentence = sentence.left
      return dummyTrueTickChecker unless sentence?
      # console.log "tickChecker level 2: #{sentence.type}"
      theTickChecker = theTickChecker[sentence.type] 
      return dummyTrueTickChecker unless theTickChecker?
      return theTickChecker
    
exports.makeTickCheckers = makeTickCheckers


# `requirement` is a function from lines to an object:
# {success:Boolean, _progress:<will be fed into requirement>}.
# 
requirementIsMetInEveryNonClosedBranch = (block, requirement, _progress) ->
  # If this is a closed branch, the requirement is met by default:
  # (This means that everything can be ticked in a closed tree.
  # but if you mess this up, you also mess up marking branches open.
  # I think this is OK: the machine will complain about incorrect ticks
  # only when noticing their incorrectness potentially enables you to
  # close a branch.)
  return true if block.isClosedBranch()
  # If `requirement` is met in this block, it is met outright:
  {success, _progress} = requirement(block.content, _progress)
  return true if success
  children = block.getChildren()
  return false unless children?.length > 0
  # `requirement` met only if it is met in every child:
  for childBlock in children
     success = requirementIsMetInEveryNonClosedBranch(childBlock, requirement, _progress)
    return false unless success
  return true

tickIf = {}
exports.tickIf = tickIf
# NB: only works with tree proofs (because uses `.verifyTree`)
tickIf.someRuleAppliedInEveryBranch = ( ruleSet ) ->
  ruleSet = [ruleSet] unless _.isArray(ruleSet)
  getRequirement = (line) ->
    candidateLines = line.getLinesThatCiteMe()
    return (linesInBlock) ->
      for l in linesInBlock
        if l in candidateLines
          # If we haven’t yet checked this line, we need to do that so that
          # we have `l.rulesChecked`:
          l.verifyTree() unless l.rulesChecked?
          return {success:false} unless l.rulesChecked?
          for ruleAndMatches in l.rulesChecked
            r = ruleAndMatches.rule
            return {success:true} if r in ruleSet
      return {success:false}
      
  return {
    checkIsDecomposedInEveryNonClosedBranch : (line) ->
      requirement = getRequirement(line)
      return requirementIsMetInEveryNonClosedBranch(line.parent, requirement)  
    checkIsDecomposedInTheseLines : (line, lines) ->
      requirement = getRequirement(line)
      {success} = requirement(lines)
      return success
  }

# NB: only works with tree proofs (because uses `.verifyTree`)
tickIf.allRulesAppliedInEveryBranch = ( ruleSet ) ->
  # (Without this, a rule on its own would count as an empty set, so require nothing.)
  ruleSet = [ruleSet] unless _.isArray(ruleSet)
  
  getRequirement = (line) ->
    candidateLines = line.getLinesThatCiteMe()
    return (linesInBlock, rulesUsed) ->
      rulesUsed ?= []
      rulesUsed = _.clone(rulesUsed)
      for l in linesInBlock
        if l in candidateLines
          # If we haven’t yet checked this line, we need to do that so that
          # we have `l.rulesChecked`:
          l.verifyTree() unless l.rulesChecked?
          return {success:false} unless l.rulesChecked?
          for ruleAndMatches in l.rulesChecked
            r = ruleAndMatches.rule
            rulesUsed.push(r)
      rulesStillToUse = []
      for r in ruleSet
        rulesStillToUse.push(r) unless r in rulesUsed
      if rulesStillToUse.length is 0
        return {success:true} 
      else
        return {success:false, _progress:rulesUsed}
  
  return {
    checkIsDecomposedInEveryNonClosedBranch : (line) ->
      requirement = getRequirement(line)
      return requirementIsMetInEveryNonClosedBranch(line.parent, requirement)  
    checkIsDecomposedInTheseLines : (line, lines) ->
      requirement = getRequirement(line)
      {success} = requirement(lines)
      return success
  }

# NB: assumes rule has a single `from` clause using a single term_metavariable.
tickIf.ruleAppliedAtLeastOnceAndAppliedToEveryExistingConstant = ( rule ) ->
  
  fromPattern = rule._requirements.from[0].pattern
  toPattern = rule._requirements.to.pattern
  fromMetaVariableNames = fromPattern.listMetaVariableNamesAsList()
  toMetaVariableNames = toPattern.listMetaVariableNamesAsList()
  newMetaVariableNames = _.difference(toMetaVariableNames, fromMetaVariableNames)
  unless newMetaVariableNames.length is 1
    throw new Error "ruleAppliedAtLeastOnceAndAppliedToEveryExistingConstant contract broken, #{newMetaVariableNames}"
  theMetaVariableName = newMetaVariableNames[0]
  
  getRequirement = (line) ->
    candidateLines = line.getLinesThatCiteMe()
    return (lines) ->
      namesUsed = []
      instantiated = []
      for item in lines when item.sentence?
        namesUsed.push(item.sentence.getNames()...)
        continue unless item in candidateLines
        item.verifyTree() unless item.rulesChecked?
        for checked in item.rulesChecked ? [] when checked.rule is rule
          name = checked.matches[theMetaVariableName]
          # A vacuous universal has just one instance for the whole branch.
          return true unless name?
          instantiated.push(name.name)
      return instantiated.length > 0 and _.difference(namesUsed, instantiated).length is 0

  return {
    checkIsDecomposedInEveryNonClosedBranch : (line) ->
      requirement = getRequirement(line)
      for leaf in line.parent.getLeaves() when leaf?.type isnt 'close_branch'
        return false unless leaf?
        lines = leaf.findAllAbove( (item) -> item.type is 'line' )
        lines.push(leaf) if leaf.type is 'line'
        return false unless requirement(lines)
      return true
    checkIsDecomposedInTheseLines : (line, lines) ->
      return getRequirement(line)(lines)
  }


# All ways of describing a rule use this class.
class _From
  constructor: (requirement) ->
    requirement = convertTextToRequirementIfNecessary(requirement)
    @_requirements = {
      from : ([requirement] if requirement?) or []
      to : undefined
    }
    @whereReqs = []
    @andAlso = @
  
  type : 'rule'

  'and' : (requirement) ->
    requirement = convertTextToRequirementIfNecessary(requirement)
    @_requirements.from.push requirement
    return @ 

  to : (requirement) ->
    if @_requirements.to?
      throw new Error "You cannot specify `.to` more than once in a single rule."
    requirement = convertTextToRequirementIfNecessary(requirement)
    @_requirements.to = requirement
    if requirement.isBranchingRule
      @isBranchingRule = true
    return @

  where : (requirement) ->
    @whereReqs.push requirement
    return @ 

  # Does `line` conform to this rule?  Returns `matches` (`false` if not) and `messages`,
  # a list of explanations for the proof writer.  Does not change `line`.
  match : (line) ->
    messages = []
    explain = (text) -> messages.push(text)
    # First test `.from` and `.to` requirements
    currentMatches = matchRequirements(line, @_requirements, explain)
    if currentMatches is false
      messages.push(describeRequirements(line, @_requirements)) if messages.length is 0
      return {matches:false, messages}
    # Test the `.where` requirements
    for req in @whereReqs
      currentMatches = req.check(line, currentMatches, @, explain)
      break if currentMatches is false
    return {matches:currentMatches, messages}

  # Store info about the rule and matches in the line
  # (this is useful for tree proofs).
  recordUse : (line, theMatches) ->
    line.rulesChecked ?= []
    line.rulesChecked.push({rule:@, matches:theMatches})

  # Returns true or false, and records the results in `line`.
  check : (line) ->
    result = @match(line)
    line.status.addMessage(text) for text in result.messages
    return false if result.matches is false
    @recordUse(line, result.matches)
    return true
  

# `from` is the main entry point for this module.  Use it
# like: `rule.from('φ and ψ').to('φ')`. 
from = (requirement) ->
  return new _From(requirement)
exports.from = from


# This allows you to create a rule without any `.from` clause,
# as in `rule.to('α=α')` (for identity introduction).
to = (requirement) ->
  return from().to(requirement)
exports.to = to


# The nearest item before `line` in the same block that has a sentence, if any.
# (The item immediately above may be a divider or blank.)
getPreviousLineWithSentence = (line) ->
  previousLine = line.prev
  while previousLine? and not previousLine.sentence?
    previousLine = previousLine.prev
  return previousLine

# A `.where` check function
exports.previousLineMatches = (pattern) ->
  if _.isString(pattern)
    pattern = fol.parse(pattern)
  return check:(line, priorMatches, rule)->
    previousLine = getPreviousLineWithSentence(line)
    return false unless previousLine?
    # console.log previousLine.sentence.toString()
    # console.log pattern.toString()
    # console.log "#{_matchesToString(priorMatches)}"
    return doesLineMatchPattern(previousLine, pattern, priorMatches)
  

exports.previousLineCitesSameLines = () ->
  return check:(line, priorMatches, rule)->
    previousLine = getPreviousLineWithSentence(line)
    return false unless previousLine?
    # They must cite the same number of lines:
    return false unless line.getCitedLines().length is previousLine.getCitedLines().length
    # They must cite the same lines:
    linesCitedByBoth = _.intersection( line.getCitedLines(), previousLine.getCitedLines() )
    return false unless linesCitedByBoth.length is line.getCitedLines().length
    return priorMatches

# A `.where` check function.
# Use like `rule.from('exists τ φ').to( rule.matches('φ[τ-->α]').and.branches() ).where( rule.ruleIsAppliedToEveryExistingConstantAndANewConstant('α') )`
exports.ruleIsAppliedToEveryExistingConstantAndANewConstant = (termMetaVarName) ->
  return check:(line, priorMatches, rule, explain)->
    unless priorMatches[termMetaVarName]?
      explain("there is no name to branch on here. Use existential D without branching.")
      return false
    # Have all siblings been checked already?
    # The test passes if not.
    sisterBranches = line.parent.parent.getChildren()
    siblings = (x.getFirstLine() for x in sisterBranches)
    for sib in siblings
      # ignore this line:
      continue if sib is line
      return priorMatches unless sib?.rulesChecked?.length > 0
      rules = (x.rule for x in sib.rulesChecked)
      return priorMatches unless rule in rules
      
    # Get a list of all names ocurring in the branch above:
    namesInBranch = []
    walker = (item) ->
      if item.sentence?
        namesInBranch.push(item.sentence.getNames())
      return undefined # keep walking
    line.findAbove(walker)
    namesInBranch = _.uniq(_.flatten(namesInBranch))
    
    # Get a list of names matched in applying the rule:
    namesMatchedInApplyingTheRule = []
    for sib in siblings
      rulesChecked = sib.rulesChecked or [{rule, matches:priorMatches}]
      for ruleAndMatch in rulesChecked
        if ruleAndMatch.rule is rule
          theMatches = ruleAndMatch.matches
          nameMatch = theMatches[termMetaVarName]
          namesMatchedInApplyingTheRule.push(nameMatch.name)
    
    for name in namesInBranch
      unless name in namesMatchedInApplyingTheRule
        explain("you don’t have a branch for the name ‘#{name}’")
        return false 
    # One of the names to which the rule is applied must be a name
    # that doesn’t feature anywhere above:
    for name in namesMatchedInApplyingTheRule
      if not (name in namesInBranch)
        return priorMatches 
    explain("you don’t branch for a new name")
    return false
  


# For testing only:
_matchesToString = (priorMatches) ->
  res = ""
  for key of priorMatches
    res += "#{key} : #{fol._decorate(priorMatches[key]).toString()} ; "
  return res

# for trees
branch = (sentence) ->
  return matches(sentence).and.branches()
exports.branch = branch

# Use like rule.from( rule.matches('ψ[τ-->α]').and.isNewName('α') ).to(...
matches = (sentence) ->
  pattern = parseAndDecorateIfNecessary(sentence)
  # All check functions must return (1) false if check fails, or 
  # the new matches involved in applying the rule if check succeeds
  # (if there are no new matches, just return `priorMatches`)
  baseCheck = (line, priorMatches) ->
    test = doesLineMatchPattern(line, pattern, priorMatches)
    return test
  checkFunctions = [baseCheck]
  rulePart = {
    pattern : pattern
    check : (line, priorMatches, explain) ->
      currentMatches = priorMatches
      for f in checkFunctions
        test = f(line, currentMatches, explain)
        # if test is false
        #   console.log "    did not match #{pattern} to #{line.sentence}, #{_matchesToString(priorMatches)}"
        # else
        #   console.log "    matched #{pattern} to #{line.sentence}, #{_matchesToString(test)}"
        return false if test is false
        currentMatches = test
      return currentMatches
    
    # TODO : couldn’t make this work!
    # additionalRequirementsMsg : []
    
    toString : (o) ->
      s = pattern.toString(o)
      # if @additionalRequirementsMsg? and @additionalRequirementsMsg.length isnt 0
      #   s += 'where ' + additionalRequirementsMsg.join('; and ')
      return s
    
    # Add a requirement to the match: `name` must not occur on
    # any line above in the proof (except in a closed subproof).
    isNewName : (name) ->
      nameThatMustBeNew = _parseNameIfNecessaryAndDecorate(name)
      # msgs = @additionalRequirementsMsg
      newNameCheck = (line, priorMatches) ->
        nameThatMustBeNewClone = nameThatMustBeNew.clone()
        nameThatMustBeNewClone = nameThatMustBeNewClone.applyMatches(priorMatches).applySubstitutions()
        if nameThatMustBeNewClone.type is 'term_metavariable'
          # The quantifier binds nothing so there is no name.  Existential elimination does not
          # allow this, except where another quantifier binds the same variable, as in 
          # `exists x exists x F(x)`.  In that case, count the variable as the name.
          variable = _.first(pattern.clone().applyMatches(priorMatches).substitutions)?.from
          if variable? and doesAQuantifierBind(variable.name, line.sentence)
            newMatches = _.clone priorMatches
            newMatches[nameThatMustBeNewClone.name] = variable
            return newMatches
          return priorMatches
        theNameTxt = nameThatMustBeNewClone.name
        # msgs.push "#{name} (i.e. #{theNameTxt} in this case) must be a new name"
        # console.log "checking #{theNameTxt} is new from line #{line.number}"
        return false if doesALineAboveContainThisName(theNameTxt, line)
        return priorMatches
      checkFunctions.push newNameCheck
      return @
      
    isNotInAnyUndischargedPremise : (name) ->
      nameThatCantBeInAnyUndischargedPremise = _parseNameIfNecessaryAndDecorate(name)
      # msgs = @additionalRequirementsMsg
      newCheck = (line, priorMatches) ->
        nameClone = nameThatCantBeInAnyUndischargedPremise.clone()
        nameClone = nameClone.applyMatches(priorMatches).applySubstitutions()
        nameTxt = nameClone.name
        # msgs.push "#{name} (i.e. #{NameTxt} in this case) must not appear in any undischarged premise"
        return false if doesAPremiseHereOrAboveContainThisName(nameTxt, line)
        return priorMatches
      checkFunctions.push newCheck
      return @
    
    # HINT : use this at the point where most substitutions are established
    # (ie. prefer using it in premises to conclusions.)
    # Passes if `name` has not been matched yet.  (It may never be: e.g. in inferring
    # `all x F(a)` from `F(a)`, no name is generalised.)  So if a later match could still
    # settle what `name` is, this check must be repeated: see `subproof`.
    doesNotContainName : (name) ->
      nameThatCantBeHere = _parseNameIfNecessaryAndDecorate(name)
      newCheck = (line, priorMatches) ->
        nameClone = nameThatCantBeHere.clone()
        nameClone = nameClone.applyMatches(priorMatches).applySubstitutions()
        return priorMatches if nameClone.type in ['term_metavariable', 'term_metavariable_hat']
        aSentenceClone = pattern.clone().applyMatches(priorMatches)
        # Replacing a variable with itself leaves nothing behind: `F(x)` in `all x F(x)`.
        return priorMatches if _.some(aSentenceClone.substitutions, (s) -> s.from?.name is nameClone.name)
        delete aSentenceClone.substitutions
        delete aSentenceClone.box
        return false if doesSentenceContainName(nameClone.name, aSentenceClone)
        return priorMatches
      checkFunctions.push newCheck
      return @
    
    isName : (name) ->
      thingThatShouldBeAName = _parseNameIfNecessaryAndDecorate(name)
      newCheck = (line, priorMatches) ->
        nameClone = thingThatShouldBeAName.clone()
        nameClone = nameClone.applyMatches(priorMatches).applySubstitutions()
        if nameClone.getNames().length is 0
          return false
        return priorMatches
      checkFunctions.push newCheck
      return @
    
    
    # Use like `matches('phi').and.branches()
    branches : () ->
      @isBranchingRule = true
      newCheck = (line, priorMatches, explain) ->
        block = line.parent
        # This must be a subproof (not the main proof):
        unless block.parent?
          explain('to use this rule you must branch')
          return false
        unless block.getFirstLine() is line
          explain('to use this rule you must branch')
          return false 
        return priorMatches
      checkFunctions.push newCheck
      return @
      
    # Use like `matches('phi').and.doesntBranch()
    doesntBranch : () ->
      newCheck = (line, priorMatches, explain) ->
        block = line.parent
        # Fine unless we are the first line of a subproof:
        if block?.getFirstLine() is line
          explain('you cannot use this rule to branch')
          return false
        return priorMatches
      checkFunctions.push newCheck
      return @
  }
  rulePart.and = rulePart
  return rulePart
exports.matches = matches


# Supports rules of replacement (see Magnus or Bergmann et al).
# Use like: rule.from('φ').to( rule.replace('φ', {from:'ψ or χ', to:'χ or ψ'}) )
# Does not support substitutions in any params (because no need).
# Also does not support matching the expression meta variables in 
# the subsitution ` {from:'ψ or χ', to:'χ or ψ'}` (because no need).
exports.replace = (sentence, sub) ->
  pattern = parseAndDecorateIfNecessary(sentence)
  sub.from = parseAndDecorateIfNecessary(sub.from)
  sub.to = parseAndDecorateIfNecessary(sub.to)
  baseCheck = (line, priorMatches) ->
    # First check that `priorMatches` contains matches for 
    # everything in `pattern`:
    metaVariableNames = pattern.listMetaVariableNames()
    for varName in metaVariableNames.inExpression
      if not (varName of priorMatches)
        # console.log "    fail check because #{varName} not of priorMatches, #{_matchesToString(priorMatches)}"
        return false
    
    patternClone = pattern.clone().applyMatches(priorMatches)
    
    aSentence = line.sentence
    return false unless aSentence?
    if not patternClone.box? and aSentence.box?
      aSentence = aSentence.clone()
      delete aSentence.box
    return false unless substitute.isOneASubstitutionInstanceOfTheOther(aSentence, patternClone, sub)
    return priorMatches
  checkFunctions = [baseCheck]
  return {
    pattern : pattern
    sub : sub
    check : (line, priorMatches, explain) ->
      currentMatches = priorMatches
      for f in checkFunctions
        test = f(line, currentMatches, explain)
        # if test is false
        #   console.log "    did not match #{pattern} to #{line.sentence}, #{_matchesToString(priorMatches)}"
        # else
        #   console.log "    matched #{pattern} to #{line.sentence}, #{_matchesToString(test)}"
        return false if test is false
        currentMatches = test
      return currentMatches
    
    toString : (o) ->
      return "#{pattern.toString(o)}[#{sub.from.toString(o)}-->#{sub.to.toString(o)}]"
  }
    
doesAQuantifierBind = (variableName, expression) ->
  finder = (e) -> if e?.boundVariable?.name is variableName then true else undefined
  return util.find(expression, finder) is true

# Would replacing free occurrences of the variable `from` in `expression` with the
# variable `to` put `to` within the scope of a quantifier that binds it?
isCapturedBySubstitution = (expression, from, to) ->
  if expression.boundVariable?
    return false if expression.boundVariable.name is from.name
    if expression.boundVariable.name is to.name
      return normalForm.isVariableFree(from.name, expression.left)
  for part in [expression.left, expression.right] when part?
    return true if isCapturedBySubstitution(part, from, to)
  return false

# Return false if not; otherwise return the `newMatches` involved
# in matching the line to the pattern.
doesLineMatchPattern = (line, pattern, priorMatches) ->
  return false unless line?.type is 'line'
  
  # check that we can do the substitutions
  metaVariableNames = pattern.listMetaVariableNames()
  # console.log "metaVariableNames.inSub.left = #{metaVariableNames.inSub.left} for pattern #{pattern}."
  for varName in metaVariableNames.inSub.left
    if not (varName of priorMatches)
      # console.log "    fail check because #{varName} not of priorMatches, #{_matchesToString(priorMatches)}"
      return false
  
  patternClone = pattern.clone().applyMatches(priorMatches)

  # A forbidden name in a substitution such as `[a-->null]` fails the rule.
  if patternClone.substitutions?
    fullySubstituted = patternClone.applySubstitutions()
    return false if fullySubstituted is null

  aSentence = line.sentence
  # We might in principle be citing a blank line or something:
  return false unless aSentence?
  
  if not patternClone.box? and aSentence.box?
    aSentence = aSentence.clone()
    delete aSentence.box

  # console.log "#{reqClone.toString({replaceSymbols:true})}"
  # Quantifier rules instantiate every free occurrence with the same name.
  # Matching the fully substituted pattern also avoids trying every subset
  # of occurrences. Identity elimination still permits selective replacement.
  sub = pattern.substitutions?[0]
  if sub?.from.name is 'τ' and sub.to?
    newMatches = aSentence.findMatches fullySubstituted, priorMatches
    if newMatches is false and sub.to.type is 'term_metavariable_hat'
      # Teller’s universal introduction needs a hatted name, but the quantified variable
      # itself will also do: `(all x) F(x)` from `F(x)`.
      body = patternClone.clone()
      delete body.substitutions
      newMatches = aSentence.findMatches body, priorMatches
      return false unless newMatches
      newMatches = _.clone newMatches
      newMatches[sub.to.name] = patternClone.substitutions[0].from
      return newMatches
    return false unless newMatches
    # A vacuous quantifier need not match any name.
    instance = newMatches[sub.to.name]
    if instance?.type is 'variable'
      # Some dialects allow using a free variable where you would expect a name.  But 
      # it must not be captured: `exists y R(y,y)` is no instance of `all x exists y R(x,y)`.
      return false if isCapturedBySubstitution(patternClone, patternClone.substitutions[0].from, instance)
    else
      return false if instance? and instance.type not in ['name', 'name_hat']
  else
    newMatches = aSentence.findMatches patternClone, priorMatches
  
  # console.log "_checkOneLine sentence = #{aLine.sentence.toString()}"
  # console.log "_checkOneLine aReq = #{aReq.toString()}"
  # console.log "_checkOneLine reqClone = #{reqClone.toString()}"
  # console.log "_checkOneLine priorMatches = #{util.matchesToString priorMatches}"
  # console.log "_checkOneLine newMatches = #{util.matchesToString newMatches}"
  
  return false if (newMatches is false)
  
  # Special case: if `aReq` involves a box, we need to apply the requirement
  # that the name in the box must not already occur in the proof.
  if patternClone.box? or (patternClone.type is 'box')
    aBox = (patternClone if patternClone.type is 'box') or (patternClone.box if patternClone.box?)
  
    # Do this or fail test `454092AA-57A4-11E5-9C09-B0C78BD11E5D`.
    # (It's necessary because the box may contain a `term_metavariable` which
    # we have only now just matched.)
    aBox = aBox.applyMatches(newMatches).applySubstitutions()
  
    # The name in the box must not occur on a line earlier in the proof
    # (although it may appear in earlier subproofs).
    theName = aBox.term.name
    # nameInBoxIsAlreadyUsedInProof = @_isALineContainingTheName(theName, aLine)
    test = doesALineAboveContainThisName(theName, line)
    # console.log "    checked #{theName} does not appear above line #{line.number}: #{test}"
    if test isnt false
      # TODO : not working because `line` is the box rather than line where it’s used.
      # explain("'#{theName}' must be a new name (although it may appear within a closed subproof)")
      return false

  return newMatches  

# Hatted names (as in Teller’s `a^`) count too, although `.getNames` does not list them.
# So do free variables, because some dialects allow using these where you would expect a name.
# Note that param `theName` is a string (eg. 'a' or 'a^'), and that 'a' and 'a^' are distinct.
doesSentenceContainName = (theName, sentence) ->
  found = false
  sentence.walk (e) ->
    found = true if e?.type in ['name', 'name_hat'] and e.name is theName
    return undefined
  return found or normalForm.isVariableFree(theName, sentence)

# Check whether `theName` occurs anywhere above the `lineOrBlock`
# ignoring any closed subproofs.
# Note that param `theName` is a string (eg. 'a'), not a fol name object.
doesALineAboveContainThisName = (theName, aLine) ->
  test = (lineOrBlock) ->
    # Note: we don't care if the name occurs in closed subproofs
    # as long as it doesn't occur in any line above this one.
    return false if lineOrBlock.type isnt 'line'
    # console.log "#{lineOrBlock.number} : #{lineOrBlock.sentence} contains #{theName}? #{(theName in lineOrBlock.sentence.getNames())}"
    return false unless lineOrBlock?.sentence?
    return true if doesSentenceContainName(theName, lineOrBlock.sentence)
    return false
  return aLine.findAbove( test )
exports.doesALineAboveContainThisName = doesALineAboveContainThisName

doesAPremiseHereOrAboveContainThisName = (theName, aLine) ->
  if aLine.isPremise() and aLine.sentence?
    return true if doesSentenceContainName(theName, aLine.sentence)
  test = (lineOrBlock) ->
    # Note: we don't care if the name occurs in closed subproofs
    # as long as it doesn't occur in any line above this one:
    return false if lineOrBlock.type isnt 'line'
    # console.log "#{lineOrBlock.number} : #{lineOrBlock.sentence} contains #{theName}? #{(theName in lineOrBlock.sentence.getNames())}"
    # We only care about premises:
    return false unless lineOrBlock.sentence? and lineOrBlock.isPremise()
    return true if doesSentenceContainName(theName, lineOrBlock.sentence)
    return false
  return aLine.findAbove( test ) 

convertTextToRequirementIfNecessary = (requirement) ->
  return matches(requirement) if _.isString(requirement)
  return requirement 
  

# When the prerequisites for a rule include subproofs,
# specify them using `rule.subproof` as in:
# `rule.from( rule.subproof('φ','contradiction') ).to('not φ')`.
subproof = (premisePattern, conclusionPattern) ->
  premiseReq = convertTextToRequirementIfNecessary(premisePattern)
  conclusionReq = convertTextToRequirementIfNecessary(conclusionPattern)
  
  baseCheck = (subproof, priorMatches, explain) ->
    premiseLine = subproof.getFirstLine()
    conclusionLine = subproof.getLastLine()
    currentMatches = priorMatches
    testPremise1 = premiseReq.check(premiseLine, currentMatches, explain)
    # First try testing the premise and then then the conclusion:
    if testPremise1 isnt  false
      currentMatches = testPremise1
      testConculsion1 = conclusionReq.check(conclusionLine, currentMatches, explain)
      if testConculsion1 isnt false
        newMatches = testConculsion1
        return newMatches
    # Try testing the conclusion and then the premise:
    currentMatches = priorMatches
    testConclusion2  = conclusionReq.check(conclusionLine, currentMatches, explain)
    return false if testConclusion2 is false
    currentMatches = testConclusion2
    testPremise2 = premiseReq.check(premiseLine, currentMatches, explain)
    return false if testPremise2 is false
    # Matching the premise may have settled what a name in the conclusion is, so 
    # check the conclusion again.  (Otherwise `.doesNotContainName` could be avoided.)
    return conclusionReq.check(conclusionLine, testPremise2, explain)
    
  checkFunctions = [baseCheck]
  baseToString = (o) ->
    "#{premiseReq.toString(o)} ⊢ #{conclusionReq.toString(o)}"
  toStringFunctions = [baseToString]
  return {
    type : 'subproof'
    premise : premiseReq
    conclusion : conclusionReq
    contents : []   # Patterns for other lines (see `.contains`).
    
    check : (subproof, priorMatches, explain) ->
      currentMatches = priorMatches
      for f in checkFunctions
        test = f(subproof, currentMatches, explain)
        return false if test is false
        currentMatches = test
      return currentMatches
    
    # Use like `rule.subproof('not φ', 'φ2').contains('ψ', 'not ψ')`
    contains : (listOfSentencesThatMustBeInSubproof...) ->
      listOfSentencesThatMustBeInSubproof = (parseAndDecorateIfNecessary(x) for x in listOfSentencesThatMustBeInSubproof)
      @contents.push(listOfSentencesThatMustBeInSubproof...)
      newCheck = (subproof, priorMatches) ->
        # Get the lines of proof against which we will match:
        linesOfProof = []
        for item in subproof.content
          if item.type is 'line'
            unless item.isPremise()  # we aren’t allowed to match premises
              linesOfProof.push(item) 
        return linesContainPatterns(linesOfProof, listOfSentencesThatMustBeInSubproof, priorMatches)
      checkFunctions.push newCheck
      newToString = (o) ->
        ", where this subproof contains #{(x.toString(o) for x in listOfSentencesThatMustBeInSubproof).join(' and ')}"
      toStringFunctions.push newToString
      return @
    
    toString : (o) ->
      res = ""
      for f in toStringFunctions
        res += f(o)
      return res
  }
exports.subproof = subproof
#
#
# # Attempt to find matches for each of `listOfPatterns (e.g. `['φ', 'not φ']`)
# # in `listOfLines`.  Return new matches if success; otherwise return false.
# # TODO: permuting order of lines is a bit suboptimal!
# # TODO: don’t need to permuate order of patterns if we optimise order by
# # considering whether one pattern matches another (e.g. 'φ' matches 'not φ' but
# # not conversely).
# linesContainPatterns = (listOfLines, listOfPatterns, priorMatches) ->
#   patternsPerms = _permutations(listOfPatterns)
#   linesPerms = _permutations(listOfLines)
#   for thePatterns in patternsPerms
#     for someLines in linesPerms
#       test = _allPatternsAreMatched(someLines, thePatterns, priorMatches)
#       return test if test isnt false
#   return false
# # Are all thePatterns matched in theLines?
# _allPatternsAreMatched = (listOfLines, thePatterns, priorMatches) ->
#   newMatches = priorMatches
#   for pattern in thePatterns
#     test = _doesPatternMatchAnyLines(listOfLines, pattern, newMatches)
#     return false if test is false
#     newMatches = test
#   return newMatches
# # Do any of `theLines` match `pattern`?
# _doesPatternMatchAnyLines = (listOfLines, pattern, priorMatches) ->
#   for line in listOfLines
#     sentence = line.sentence
#     test = sentence.findMatches(pattern, priorMatches)
#     # console.log "tested req #{pattern.toString()} against #{line.sentence}, res is #{test}, newMatches contains entries for #{(x.toString() for x in _.keys(test)).join(', ')} with newMatches.ψ = #{fol._decorate(test.ψ).toString() if test.ψ}"
#     return test unless test is false
#   # We didn’t find any lines that match pattern:
#   # console.log "didn’t find #{pattern} with #{_matchesToString(priorMatches)}"
#   return false
# # For testing only :
# exports.linesContainPatterns = linesContainPatterns

linesContainPatterns = (listOfLines, thePatterns, priorMatches) ->
  return priorMatches if thePatterns.length is 0
  thePatterns = _.clone(thePatterns)
  pattern = thePatterns.pop()
  candidateMatches = _whichLinesMatchThisPattern(listOfLines, pattern, priorMatches)
  return false if candidateMatches.length is 0
  for candidate in candidateMatches
    currentMatches = candidate.matches
    line = candidate.line
    test = linesContainPatterns(listOfLines, thePatterns, currentMatches)
    newMatches = test
    return newMatches if test isnt false
  return false
# For testing only :
exports.linesContainPatterns = linesContainPatterns

_whichLinesMatchThisPattern  = (listOfLines, pattern, priorMatches) ->
  result = []
  for line in listOfLines
    sentence = line.sentence
    # Ignore any line whose sentence could not be parsed.
    continue unless sentence?
    test = sentence.findMatches(pattern, priorMatches)
    if test isnt false
      result.push {line, matches:test}
  return result



# Return false if not; matches made if yes.
matchRequirements = (line, theReqs, explain) ->
  citationProblem = describeCitationProblem(line, theReqs)
  if citationProblem?
    explain(citationProblem)
    return false
  
  citedLines = []
  # We make sure that each thing cited is a distinct object (which it need
  # not be since the same line can be cited twice).  This will make it simpler
  # to keep track of which lines have been matched later.
  for l in line.getCitedLines()
    if l in citedLines
      citedLines.push(_.clone(l))
    else
      citedLines.push(l)
  # Don’t do the same for citedBlocks because _.clone removes some functions
  # we will need to call.  
  # TODO: find a way around this!  (Maybe need more elegant method to keep
  # track of what has been cited.)
  citedBlocks= line.getCitedBlocks()
  # console.log "Start checking #{ruleName} at line #{line.number} ..."
  
  # We may have to consider any permutation of the order of the lines and blocks
  # (as well as permutations of the order of the rules later):
  # TODO: check whether this is really necessary.
  citedLinesPerms = _permutations citedLines
  citedBlocksPerms = _permutations citedBlocks
  for citedLineOrdering in citedLinesPerms
    for citedBlockOrdering in citedBlocksPerms
      test = areRequirementsMetByTheseLinesAndBlocks(theReqs, line, citedLineOrdering, citedBlockOrdering, explain)
      if test isnt false
        theMatches = test
        return theMatches
  
  # There is no path along which all requirements can be met.
  return false

# Explain to the proof writer what the rule requires.
describeRequirements = (line, theReqs) ->
  o = {symbols:line.getDialect().getSymbols()}
  msg = []
  if theReqs.to?
    msg.push "on a line with the form #{theReqs.to.toString(o).replace(/-->/g,'/')}"
  for r in theReqs.from
    if r.type is 'subproof'
      msg.push " citing a subproof of the form #{r.toString(o).replace(/-->/g,'/')}"
    else
      msg.push " citing a line of the form #{r.toString(o).replace(/-->/g,'/')}"
  return "you can only use #{line.getRuleName()} #{msg.join('; ')}."

areRequirementsMetByTheseLinesAndBlocks = (theReqs, line, citedLineOrdering, citedBlockOrdering, explain) ->
  checkList = []
  if theReqs.to?
    checkList.push {
      req : theReqs.to
      linesOrBlocks : [line]
    }
    
  for aReq in theReqs.from
    checkList.push {
      req : aReq
      linesOrBlocks : (citedBlockOrdering if aReq.type is 'subproof') or citedLineOrdering
    }
  
  # If possible we will start with the `.to` requirement and then check 
  # the `.from` requirements in the order they were given.  (This allows rule 
  # writers to optimise by writing the rule in an intuitive way.)
  # checkList.reverse()
  
  # Cycle through all possible orderings of rules
  # (This matters because in cases like a=c, b=c therefore a=b there may
  # be multiple ways of meeting any single requirement.)
  checkListPermutations = _permutations(checkList)
  for thingsToCheck in checkListPermutations
    test = areAllRequirementsMet(thingsToCheck, explain)
    if test isnt false
      theMatches = test
      return theMatches

  return false

# If the wrong number of lines or subproofs is cited, returns a message for the proof writer.
describeCitationProblem = (line, theReqs) ->
  citedLines = line.getCitedLines()
  nofCitedLines = citedLines.length
  citedBlocks = line.getCitedBlocks()
  nofCitedBlocks = citedBlocks.length
  
  nofLinesNeeded = 0
  nofSubproofsNeeded = 0
  for r in theReqs.from
    if r.type is 'subproof'
      nofSubproofsNeeded += 1
    else
      nofLinesNeeded += 1

  if (nofLinesNeeded is nofCitedLines) and (nofSubproofsNeeded is nofCitedBlocks)
    return undefined
  
  describe = (nofLines, nofBlocks) ->
    parts = [numberToWords(nofLines, 'line'), numberToWords(nofBlocks, 'subproof')]
    return _.compact(parts).join(' and ') or 'nothing'
  needed = describe nofLinesNeeded, nofSubproofsNeeded
  cited = describe nofCitedLines, nofCitedBlocks
  return "you must cite #{needed} when using the rule #{line.getRuleName()} (you cited #{cited})."

areAllRequirementsMet = (thingsToCheck, explain) ->
  # console.log "  Start checking all requirements from scratch ..."
  matchedLinesAndBlocks = []
  currentMatches = {}
  for checkThis in thingsToCheck
    req = checkThis.req
    candidates = []
    for c in checkThis.linesOrBlocks
      unless c in matchedLinesAndBlocks
        candidates.push(c)
    # candidates = checkThis.linesOrBlocks
    test = doAnyCandidatesMeetThisReq(req, candidates, currentMatches, explain)
    return false if test is false
    {newMatches, matchedLineOrBlock} = test
    currentMatches = newMatches
    matchedLinesAndBlocks.push(matchedLineOrBlock)
  return currentMatches

# Returns false or the new matches made in meeting the requirement.
doAnyCandidatesMeetThisReq = (req, candidates, priorMatches, explain) ->
  for lineOrBlock in candidates
    test = req.check(lineOrBlock, priorMatches, explain)
    if test isnt false 
      return {
        newMatches : test
        matchedLineOrBlock : lineOrBlock
      }
  # console.log "  failed to satisfy #{req}"
  return false
        


# Use like `rule.from().to( rule.premise() )`
# when the line in question
# must be a premise or assumption.
premise = () ->
  return {check:_checkIsPremise}
exports.premise = premise      
# Note: we cannot just use `line.isPremise()` below because we do not
# want to allow that a subproof can have more than one premise?
_checkIsPremise = (line, priorMatches, explain) ->
  # The first line of any proof or subproof can be a premise.
  return priorMatches if not line.prev
  
  # From now on we know that this is not the first line of a proof or subproof.
  
  lineIsInASubproof = line.parent.parent?
  if lineIsInASubproof
    explain "only the first line of a subproof may be a premise."
    return false
  
  # From this point on, we are in the main proof (not in a subproof).
  
  # Is there a non-premise or subproof above line?
  isNeitherAPremiseNorASubproof = (item) ->
    if item.type is 'line'
      thisIsAPremise = item.justification?.rule.connective is 'premise'
      return false if thisIsAPremise 
      return true if not thisIsAPremise
    if item.type is 'block'   # A block is a subproof.
      return true
    # We don't care about dividers, blank lines and whatever else.
    return false
  thereIsANonPremiseAbove = line.findAbove( isNeitherAPremiseNorASubproof )
  if thereIsANonPremiseAbove
    explain  "premises may not occur after non-premises."
    return false
  return priorMatches
exports.premiseInTreeProof = () ->
  premiseInTreeProofRule = (line, priorMatches, explain) ->
    # Only lines in the main proof (not subproofs) can be premises
    if line.parent.parent?
      explain('you cannot have a premise (aka ‘assumption’, ‘set member’) in a branch')
      return false
    return _checkIsPremise(line, priorMatches, explain)
  return {check:premiseInTreeProofRule}
    

phi = fol.parse('φ')
notPhi = fol.parse('not φ')
notAIsA = fol.parse('not α=α')

branchContainsASimpleContradiction = (line) ->
  lines = line.findAllAbove( (item) -> item.type is 'line' )
  test = linesContainPatterns(lines, [notPhi, phi], {})
  return true if test isnt false
  test2 = linesContainPatterns(lines, [notAIsA], {})
  return true if test2 isnt false
  return false

closeBranch = () ->
  return {
    check : (line, priorMatches, explain) ->
      # Nothing can come after the closure of a branch!
      if line.next?
        explain "You can only close on the final line of a branch."
        return false 
      if branchContainsASimpleContradiction(line)
        return priorMatches
      # Failed to close:
      explain "you can only close a branch if it contains either a sentence like ‘¬α=α’, or two sentences like ‘φ’ and ‘¬φ’."
      return false
  }
exports.closeBranch = closeBranch

_selfIdenticalPattern = fol.parse 'α=α'
sentenceIsSelfIdentity = (s) -> (s?) and s.findMatches(_selfIdenticalPattern) isnt false
# This is a special rule: it needs to know which rule set it is in.
openBranch = (theRules) ->
  return {
    check : (line, priorMatches, explain) ->
      # Nothing can come after marking a branch open!
      if line.next?
        explain "You can only put a ‘branch open’ marker on the final line of a branch."
        return false 
      if branchContainsASimpleContradiction(line)
        explain "You can only mark a branch open if it contains neither a sentence like ‘¬α=α’, nor two sentences like ‘φ’ and ¬‘φ’."
        return false
      
      # Check that everything above can be ticked:
      # (Ignore lines whose sentences could not be parsed: they are marked incorrect anyway.)
      linesAbove = line.findAllAbove( (item) -> item.type is 'line' and item.sentence? )
      for aLineAbove in linesAbove
        tickChecker = theRules.getTickChecker(aLineAbove.sentence)
        unless tickChecker.checkIsDecomposedInTheseLines(aLineAbove, linesAbove)
          explain "You can only mark a branch open if you have exhaustively decomposed every sentence on it, but line #{aLineAbove.number} has not been exhaustively decomposed."
          return false
      
      # Check that identity rules have been exhaustively applied
      # (strictly: that you couldn’t add information by further applying them).
      identityLinesAbove = (item for item in linesAbove when (item.sentence?.type is 'identity' and sentenceIsSelfIdentity(item.sentence) is false))
      targetsForIdentityLines = (item for item in linesAbove when item.canBeDecomposed() is false)
      for identityLine in identityLinesAbove
        # Get a list of the lines that this identity statement could be 
        # applied to.
        identityLineNames = identityLine.sentence.getNames()
        leftName = identityLineNames[0]
        rightName = identityLineNames[1]
        # There is nothing to substitute unless both terms are names.
        continue unless leftName? and rightName?
        targetsForThisIdentity = { left:[], right:[] }
        for t in targetsForIdentityLines
          continue if t is identityLine
          # We don’t want to include sentences like `a=a`:
          continue if sentenceIsSelfIdentity(t.sentence)
          # We do want to include sentences containing names in the identity.
          containsLeftName = leftName in t.sentence.getNames()
          if containsLeftName
            targetsForThisIdentity.left.push(t)
          containsRightName = rightName in t.sentence.getNames()
          if containsRightName
            targetsForThisIdentity.right.push(t)
        sentenceStringsInLinesAbove = (l.sentence.toString({replaceSymbols:true}) for l in linesAbove when l.sentence?)
        theParser = line.getDialect().getParser()
        substitutionsLeft = fol.parse("φ[#{leftName}-->#{rightName}]", theParser).substitutions
        substitutionsRight = fol.parse("φ[#{rightName}-->#{leftName}]", theParser).substitutions
        
        getAllSubstitutionInstances = (sentence, sub) ->
          sentenceClone = sentence.clone()
          sentenceClone.substitutions = sub
          return sentenceClone.getAllSubstitutionInstances()
        allSentencesDoAppearAbove = ( sentences ) ->
          for s in sentences
            return false unless s.toString({replaceSymbols:true}) in sentenceStringsInLinesAbove
          return true
        allSubstitutionInstancesDoAppearAbove = (sentences, sub) ->
          for s in sentences
            return false unless allSentencesDoAppearAbove( getAllSubstitutionInstances(s, sub) )
          return true
        leftTargetSentences = (t.sentence for t in targetsForThisIdentity.left)
        unless allSubstitutionInstancesDoAppearAbove(leftTargetSentences, substitutionsLeft)
          explain "You can only mark a branch open if you have exhaustively applied every identity statement in it, but you have not done so for the identity statement on line #{identityLine.number}."
          return false
        rightTargetSentences = (t.sentence for t in targetsForThisIdentity.right)
        unless allSubstitutionInstancesDoAppearAbove(rightTargetSentences, substitutionsRight)
          explain "You can only mark a branch open if you have exhaustively applied every identity statement in it, but you have not done so for the identity statement on line #{identityLine.number}."
          return false
        
      return priorMatches
      
  }
exports.openBranch = openBranch

_notImplementedYet = (line) ->
  throw new Error "the rule `#{line.justification.rule.connective}` (or some part of it) is not implemented yet!"
exports._notImplementedYet = _notImplementedYet


parseAndDecorateIfNecessary = (sentence) ->
  if _.isString sentence
    sentence = fol.parse sentence, parser
  return sentence

_parseNameIfNecessaryAndDecorate = (name) ->
  return name unless _.isString(name)
  # (Use identity because not every dialect’s parser allows brackets in `F(a)`.)
  sentence = parseAndDecorateIfNecessary("#{name}=#{name}")
  return sentence.termlist[0]
  


# helper : create all permutations involving every element of `list`
# modified from https://gist.github.com/md2perpe/8210411
# (Different from the `permutations` function below which gives numbered lists.)
_permutations = (list) ->
  # Empty list has one permutation
  return [ [] ] if list.length is 0
    
  result = []
  for i in [0..(list.length-1)]
    copy = _.clone(list)
    # Cut one element from list
    head = copy.splice(i, 1)
    # Permute rest of list
    rest = _permutations(copy)
    # Add head to each permutation of rest of list
    for j in [0..(rest.length-1)]
      next = head.concat(rest[j])
      result.push next
  result
# exported for testing only
exports._permutations = _permutations



numberToWords = (num, type) ->
  return '' if num is 0
  return "1 #{type}" if num is 1
  return "#{num} #{type}s" if num > 1


