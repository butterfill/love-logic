# Verification runs after numbering, justifications, sentences and status (proof.coffee).
# This module checks visibility and selects candidate rules. rule.coffee matches them.
_ = require 'lodash'
util = require '../util'
rule = require './rule'

# Loading each file registers its rules with the dialect manager.
require './fitch_rules'
require './teller_rules'
require './forallx_rules'
require './logicbook_rules'
require './logicbook_tree_rules'

# Tree verification also checks the relationship between lines on different branches.
# Never let missing tree rules fall back to natural deduction.
exports.to = (proof) ->
  proof.walk
    visit : (item) ->
      if item.type is 'block'
        item.verify = (rules) -> verifyBlock(item, rules ? item.getDialect().getRules())
      else
        item.verify = (rules) -> verifyLine(item, rules ? item.getDialect().getRules())
        item.verifyTree = (rules) -> verifyLine(item, rules ? item.getDialect().getTreeRules(), true)
        item.canLineBeTicked = () -> canLineBeTicked(item)
      return undefined

  proof.verifyTree = (rules) ->
    rules ?= proof.getDialect().getTreeRules()
    return false unless verifyBlock(proof, rules, true)
    return false if anythingOtherThanABranchOccursAfterABranch(proof)
    return false unless checkBranchingRules(proof)
    return checkTicksAreCorrect(proof)

isProofStep = (item) -> item.type in ['line', 'close_branch', 'open_branch']

verifyBlock = (block, rules, treeProof=false) ->
  correct = rules?
  block.walk
    visit : (item) ->
      if isProofStep(item)
        correct = false unless verifyLine(item, rules, treeProof)
      return undefined # Check every line even after an error, to collect all messages.
  return correct

anythingOtherThanABranchOccursAfterABranch = (proof) ->
  branches = proof.getChildren()
  # If there are no branches, nothing can occur after them:
  return false unless branches?.length > 0
  # Check all the branches:
  for b in branches
    return true if anythingOtherThanABranchOccursAfterABranch(b)
  # Finally, check the lines of this block:
  foundBranch = false
  for item in proof.content
    foundBranch = true if item.type is 'block'
    if foundBranch and not (item.type in ['block', 'blank_line'])
      return true
  return false

exports.anythingOtherThanABranchOccursAfterABranch = anythingOtherThanABranchOccursAfterABranch

checkTicksAreCorrect = (proof) ->
  walker = 
    visit : (item) ->
      return undefined unless item?.justification?.ticked
      test = canLineBeTicked(item)
      return false if test is false
      return undefined # keep walking
  result = proof.walk(walker)
  return false if result is false
  return true




# In a tree proof, check that where a branch is created,
# the right number of branches have been created using
# the right rules.
checkBranchingRules = (theProof) ->
  branches = theProof.getChildren()
  return true unless branches?.length > 0
  # checkBranchingRules for the children of the branches:
  for b in branches
    test = checkBranchingRules(b)
    return false if test is false
  
  notABranchingRule = (line) ->
    # (`line` may be null, or a block.)
    line?.status?.addMessage("you do not seem to be using a branching rule correctly on this line")
    line?.status?.verified = false
    return false
  
  firstLine = branches[0].getFirstLine()
  ruleSet = firstLine?.rulesChecked?[0]?.rule.ruleSet
  return notABranchingRule(firstLine) unless ruleSet?
  rulesUsed = []
  for b in branches
    line = b.getFirstLine()
    # (Do not call this `rule`: that would overwrite the module `rule`.)
    ruleUsed = line?.rulesChecked?[0]?.rule
    return notABranchingRule(line) unless ruleUsed?.isBranchingRule
    # The alternatives must exhaust a single sentence. Taking one disjunct
    # from each of two premises can close a satisfiable tree.
    unless line.getCitedLines()[0] is firstLine.getCitedLines()[0]
      line.status.addMessage("all branches of a split must cite the same line")
      line.status.verified = false
      return false
    if ruleUsed in rulesUsed
      # You cannot use the same rule twice in branching ...
      # ... provided there is more than one rule.
      # (This is a kludge for rules like `existential D 2`; there is 
      # just one rule that is applied a variable number of times
      # depending on facts about the proof in which it occurs.)
      if ruleSet.length > 1
        # Further exception : when other rules could have verified
        # this line (as happens with or decomposition applied to `A or A`), 
        # it is ok to use the same rule twice.
        itIsOkToUseTheSameRuleTwiceHere = false
        for r in ruleSet
          unless r in rulesUsed
            if r.check(line)
              itIsOkToUseTheSameRuleTwiceHere = true
              rulesUsed.push(r)
        unless itIsOkToUseTheSameRuleTwiceHere
          line.status.addMessage("you cannot use the same rule twice in branching")
          line.status.verified = false
          return false
    if ruleUsed.ruleSet isnt ruleSet
      line.status.verified = false
      line.status.addMessage("you cannot combine different rules in branching")
      return false
    rulesUsed.push(ruleUsed)
  if rulesUsed.length < ruleSet.length
    # All rules in a `RuleSet` must be used in branching ...
    # ... provided there is more than one rule.
    # (This is a kludge for rules like `existential D 2`; for this rule,
    # a guarantee that the correct branches are made is provided via a 
    # `.where` clause in the rule definition.)
    if ruleSet.length > 1
      # May need to exclude some non-branching rules (because the rules
      # for, e.g., `<->` include a mix of branching and non-branching rules).
      nofBranchingRules = (r for r in ruleSet when r.isBranchingRule).length
      if rulesUsed.length < nofBranchingRules
        return false
  return true

# For tree proofs.  A line can be ticked if 
# all rules that can be applied to it have been
# applied.
# Defaults to true if there is no `tickChecker` for the 
# connective (e.g. with identity).
canLineBeTicked = (line) ->
  theRules = line.getDialect().getTreeRules()
  sentence = line.sentence
  return false unless sentence?
  tickChecker = theRules.getTickChecker(sentence)
  return tickChecker.checkIsDecomposedInEveryNonClosedBranch(line)
# for testing only:
exports.canLineBeTicked = canLineBeTicked
  
verifyLine = (theLine, theRules, treeProof=false) ->
  theLine.status.verificationAttempted = true
  theLine.status.resetMessages()
  delete theLine.rulesChecked
  theLine.status.verified = false

  if treeProof and not theRules?
    theLine.status.addMessage "the current dialect has no rules for tree proofs."
    return false

  unless isProofStep(theLine)
    theLine.status.verified = true
    theLine.status.addMessage("(This is a #{theLine.type.replace(/_/g,' ')})")
    return true

  unless theRules?
    theLine.status.addMessage "the current dialect has no rules for natural deduction."
    return false

  # We can't go on if there are errors, nor if justification is missing.
  if theLine.sentenceErrors? or 
      theLine.justificationErrors? or
      not theLine.justification?
    return false 
  
  # From here on, we have a justification and no sentence errors.
  
  # do general requirements
  if theLine.sentence? and theRules.generalRequirements?
    if theRules.generalRequirements.noFreeVariables 
      fv = theLine.sentence.getFreeVariableNames()
      if fv.length isnt 0
        theLine.status.addMessage "the sentence ‘#{theLine.sentence}’ contains free variables (#{fv.join(' and ')}). All variables must be bound by a quantifier."
        return false
    
    sentence = theLine.sentence
    aBox = (sentence if sentence.type is 'box') or (sentence.box if sentence.box?)
    
    if theRules.generalRequirements.boxAllowedInPremiseOnly
      if aBox?
        unless theLine.isPremise()
          theLine.status.addMessage "you can only use the box (‘#{aBox}’) in the premise of a subproof."
          return false 

    if theRules.generalRequirements.boxMustBeNewName
      if aBox?
        theName = aBox.term.name
        test = rule.doesALineAboveContainThisName(theName, theLine)
        if test isnt false
          theLine.status.addMessage("'#{theName}' must be a new name (although it may appear below, and within a closed subproof above)")
          return false
      
    
  # check that the lines cited are legit.
  areLinesCitedOk = _linesCitedAreOk(theLine)
  if areLinesCitedOk isnt true
    errorMessage = areLinesCitedOk
    theLine.status.addMessage errorMessage
    return false
  
  return checkItAccordsWithTheRules theLine, theRules

# This function checks that the lines cited are (i) visible to `line`
# and (ii) contain correct sentences of awFOL.
# It returns `true` if checks are passed, or an error string if they fail.
# It does not check the rule of proof at all.
_linesCitedAreOk = (line) ->
  numbers = line.justification.numbers
  return true if not numbers
  for num in numbers
    found = line.findLineOrBlock(num)
    if not found
      return "something you cited, #{num}, cannot be cited here (either it does not exist, or it is below this line, or else it occurs above but in a closed subproof)."
    ancestors = []
    parent = line.parent
    while parent
      ancestors.push parent
      parent = parent.parent
    if found in ancestors
      return "you cannot cite a subproof (#{num}) from within that subproof (you must close it, then cite it)."
    if not (found.type in ['line','block'])
      return "you cannot cite line #{num} because it is a #{found.type.replace(/_/g,' ')}."
    if found.type is 'line' and found.status.sentenceParsed isnt true
      languageNames = util.getLanguageNames(line.getDialect())
      return "you cannot cite line #{num} yet because it does not contain a correct sentence of #{languageNames.join(' or ')}."
    if found.type is 'block' 
      firstLine = found.getFirstLine()
      lastLine = found.getLastLine()
      if lastLine?.type is 'block'
        return "you cannot cite #{num} because it finishes with an unclosed (sub)subproof (you must close it, then cite it)"
      if not (firstLine? and lastLine? and firstLine.status.sentenceParsed and lastLine.status.sentenceParsed)
        languageNames = util.getLanguageNames(line.getDialect())
        return "you cannot cite subproof #{num} yet because it contains lines that are not correct sentence of #{languageNames.join(' or ')}."
  return true
exports._linesCitedAreOk = _linesCitedAreOk


checkLineAccordsWithOneOfTheseRules = (line, rules) ->
  errorMessages = []
  for aRule in rules
    result = aRule.match(line)
    if result.matches isnt false
      aRule.recordUse(line, result.matches)
      line.status.addMessage(text) for text in result.messages
      line.status.verified = true
      return true
    # The rule does not match, but a later one may.  (Show the last problem found first.)
    errorMessages.push(result.messages.reverse()...)
    
  # None of the rules matched.
  if errorMessages.length is 1
    line.status.addMessage(errorMessages[0])
  if errorMessages.length > 1
    msg = "this rule has multiple forms and none of them matched:  "
    for m, idx in errorMessages
      msg += "(#{idx+1}) "+"#{m} ".replace('you can only','you can')
    line.status.addMessage msg
  return false
    


checkItAccordsWithTheRules = (line, theRules) ->
  # `connective` is 'and', 'reit' or 'premise' or ...
  connective = line.justification.rule.connective
  # `intronation` is 'elim' or 'intro'
  intronation = line.justification.rule.variant?.intronation
  # `side` is 'left' or 'right'
  side = line.justification.rule.variant?.side

  ruleMap = theRules[connective]

  if not ruleMap?
    line.status.addMessage("the rule you specified, `#{connective} #{intronation or ''} #{side or ''}` does not exist (or, if it does, you are not allowed to use it in this proof).".replace /\s\s+/g,'')
    return false
  
  if intronation
    ruleMap = ruleMap[intronation]
    unless ruleMap?
      line.status.addMessage "you specified the rule #{connective} *#{intronation}* but there is no ‘#{intronation}’ version of the rule for #{connective} (or, if there is, you are not allowed to use it in this proof)."
      return false

    if side
      ruleMap = ruleMap[side]
      unless ruleMap?
        line.status.addMessage "you specified the rule #{connective} #{intronation} *#{side}* but there is no ‘#{side}’ version of  #{connective} #{intronation} (or, if there is, you are not allowed to use it in this proof)."
        return false

  # A leaf is one rule or a list of alternatives. Only the side may be omitted.
  if ruleMap.type is 'rule' or _.isArray(ruleMap)
    return checkLineAccordsWithOneOfTheseRules(line, _.castArray(ruleMap))
  unless intronation
    line.status.addMessage "you only partially specified the rule: `#{connective}` needs something extra (intro? elim?)."
    return false

  # Try left first: order determines which match is recorded and how errors are reported.
  rules = [].concat(ruleMap.left ? [], ruleMap.right ? [])
  return checkLineAccordsWithOneOfTheseRules(line, rules)
