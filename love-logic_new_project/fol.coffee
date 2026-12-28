# This module ties together a parser (e.g. `parser/awFOL`) with
# methods for performing substitutions and other actions on expressions
# and their components.
#
# The aim is to include everything needed for parsing and verifying proofs,
# for evaluating sentences in worlds and verifying counterexamples, and for
# building truth tables.

util = require './util'
match = require './match'
substitute = require './substitute'
normalForm = require './normal_form'
evaluate = require('./evaluate')
op = require('./op')
symbols = require('./symbols')
dialectManager = require('./dialect_manager/dialectManager')


  
# Use `o.dialect` to specify a dialect.  The expression will always be written with the symbols
# of that dialect.  Without it, the current dialect is used for parsing and, whenever the
# expression is written, for writing.  (Alternatively `o` can be a parser.)
parse = (text, o) ->
  return _decorate(o.parse(text)) if o?.parse?
  dialect = getDialectIfSpecified(o)
  parser = (dialect ? dialectManager.getDialect()).getParser()
  return _decorate(parser.parse(text), dialect)
exports.parse = parse
# (Here `o.dialect` affects only how the expression is written.)
exports.parseUsingSystemParser = (text, o) ->
  parser = dialectManager.getParser('awFOL')
  return _decorate(parser.parse(text), getDialectIfSpecified(o))

getDialectIfSpecified = (o) ->
  return undefined unless o?.dialect?
  return dialectManager.getDialect(o.dialect)

exports.symbols = symbols
exports.getLanguageNames = () -> util.getLanguageNames()
exports.getPredLanguageName = () -> util.getPredLanguageName()

# Use `fol.setDialect` to determine how sentences will be 
# parsed and toStrung, and which rules of proof the proof checker will use.
exports.setDialect = (name, version) ->
  dialectManager.set(name, version)
exports.getAllDialectNamesAndDescriptions = () ->
  dialectManager.getAllDialectNamesAndDescriptions()
exports.getCurrentDialectNameAndVersion = () ->
  dialectManager.getCurrentDialectNameAndVersion()
exports._dialectManager = dialectManager
exports.getTextbookForDialect = (name) ->
  dialectManager.getTextbookForDialect(name)
# Add some useful functions to an expression and every part of it.
# `dialect` is used for writing it.  If missing, the current dialect is used.
_decorate = (expression, dialect) ->
  walker = (e) ->
    return if e is null # (Because `null` can occur in substitutions.)
    return if Array.isArray(e) or util.isPrimitive(e)
    
    e.walk = (fn) ->
      util.walk e, (part) -> fn(part)
      return e
    e.delExtraneousProperties = () ->
      # Note: this will remove all `_decoration`s and break the chain.
      util.delExtraneousProperties e
    e.isIdenticalTo = (otherExpression) ->
      return util.areIdenticalExpressions(e, otherExpression)
    e.clone = () ->
      theClone = util.cloneExpression e
      _decorate theClone, dialect
      return theClone
    e.toString = (o) ->
      o = Object.assign {dialect}, o   # (Do not modify the caller’s object.)
      o.replaceSymbols = (o.replaceSymbols isnt false)
      return util.expressionToString e, o
    e.listMetaVariableNames = () ->
      return util.listMetaVariableNames e
    e.listMetaVariableNamesAsList = () ->
      return util.listMetaVariableNamesAsList e
      
    e.findMatches = (pattern, _matches, o) ->
      result = match.find e, pattern, _matches, o
      return result
    e.applyMatches = (matches) ->
      result =  match.apply e, matches
      _decorate(result, dialect)
      return result
    e.applySubstitutions = () ->
      result =  substitute.applySubstitutions(e)
      _decorate(result, dialect)
      return result
    e.containsSubstitutions = () ->
      _subsFound = false
      subFinder = (expression) ->
        _subsFound = true if expression?.substitutions?
        return undefined
      e.walk subFinder
      return _subsFound
    e.getAllSubstitutionInstances = () ->
      res = []
      addToRes = (sentence) -> 
        res.push(if sentence is e then e else _decorate(sentence, dialect))
        return undefined
      match.doAfterApplyingSubstitutions(e, addToRes)
      return res
    # Get all names in the expression
    e.getNames = () ->
      _names = []
      nameFinder = (expression) ->
        return undefined unless expression?.type is 'name'
        _names.push expression.name
        return undefined 
      e.walk nameFinder
      return _names

    e.getPredicates = () ->
      _predicates = []
      predicateFinder = (expression) ->
        return undefined unless expression?.type is 'predicate'
        _predicates.push {name:expression.name, arity:expression.termlist.length}
        return undefined 
      e.walk predicateFinder
      isFirst = (p1, idx) ->
        idx is _predicates.findIndex((p2) -> p2.name is p1.name and p2.arity is p1.arity)
      return _predicates.filter(isFirst)
        

    # Get all sentence letters in the expression
    e.getSentenceLetters = () ->
      _letters = []
      letterFinder = (expression) ->
        return undefined unless expression?.type is 'sentence_letter'
        _letters.push expression.letter
        return undefined 
      e.walk letterFinder
      return _letters.sort()
    
    # Return the names of any variables not bound by a quantifier
    e.getFreeVariableNames = () ->
      allTerms = util.listTerms(e)
      allVariableNames = util.uniq( (t.name for t in allTerms when t.type is 'variable') )
      unboundVariables = (v for v in allVariableNames when normalForm.isVariableFree(v, e))
      return unboundVariables

    e.negate = () ->
      # The operand is shared and already decorated. Only the root is new.
      negation = op.negate(e)
      walker(negation)
      return negation
    
    e.convertToPNFsimplifyAndSort = () ->
      newE = normalForm.convertToPNFsimplifyAndSort(e)
      _decorate(newE, dialect)
      return newE
    
    e.isPNFExpressionEquivalent = (other) ->
      return normalForm.arePNFExpressionsEquivalent(e, other)
    
    e.evaluate = (world) ->
      return evaluate.evaluate(e, world)
      
    
  util.walk expression, walker
  return expression
exports._decorate = _decorate