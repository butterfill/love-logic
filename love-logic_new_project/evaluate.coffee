_ = require 'lodash'
dialectManager = require('./dialect_manager/dialectManager')
parser = dialectManager.getCurrentParser()

    
# evaluates `sentenceText` (a sentence of FOL)
# against world `world`: ie returns true if the sentence
# is true in the world and false otherwise
#
evaluate = (sentenceText, world) ->
  e = new Evaluator(sentenceText, world)
  return e.evaluate()

# Useful to have a prototype so we can keep track of
# the world in which we're evaluating the sentence, and 
# the values assigned to variables (for evaluating quantifiers).
Evaluator = (sentenceText, @world) ->
  if _.isString(sentenceText)
    @sentence = parser.parse(sentenceText)
  else
    @sentence = sentenceText    
  # `varStack` is used in interpreting quantifier expressions.
  # it is a map from variable names to lists of the objects assigned to them, innermost
  # quantifier last.  (The list is empty when no quantifier currently binds the variable.)
  @varStack = {}
  # @logSentence()
  return @
  
Evaluator::logSentence = ->
  console.log "sentence #{JSON.stringify @sentence, null, 4}"  

Evaluator::evaluate = (sentence) ->
  sentence = sentence ? @sentence
  
  if sentence.type is 'value' 
    return sentence.value
  
  if sentence.type is 'and'
    return @evaluate(sentence.left) and @evaluate(sentence.right)
  
  if sentence.type is 'nand'
    return not (@evaluate(sentence.left) and @evaluate(sentence.right))
  
  if sentence.type is 'or'
    return @evaluate(sentence.left) or @evaluate(sentence.right)

  if sentence.type is 'nor'
    return not (@evaluate(sentence.left) or @evaluate(sentence.right))
  
  if sentence.type is 'not'
    return not @evaluate(sentence.left)
  
  if sentence.type is 'arrow'
    return (not @evaluate(sentence.left)) or @evaluate(sentence.right)
  
  if sentence.type is 'double_arrow'
    # (Compare truth values because a sentence letter the world doesn’t mention is
    # `undefined`, which counts as false.)
    return (not @evaluate(sentence.left)) is (not @evaluate(sentence.right))
  
  if sentence.type is 'sentence_letter'
    return @world[sentence.letter]
  
  if sentence.type is 'predicate' or sentence.type is 'identity'
    values = @instantiate_terms(sentence.termlist)
    if sentence.type is 'identity'
      [left, right] = values
      return _.isEqual(left, right) and _.some(@world.domain, (object) -> _.isEqual(object, left))
    # `values` must be one of the tuples in the predicate’s extension.  (So a tuple with
    # too many members doesn’t count: `F(a)` isn’t true because `F` is true of [a,b].)
    return _.some @world.predicates[sentence.name], (tuple) -> _.isEqual(tuple, values)
  
  if sentence.type is 'existential_quantifier' or sentence.type is 'universal_quantifier'
    boundVariable = sentence.boundVariable
    variableName = boundVariable.name
    if not (variableName of @varStack)
      @varStack[variableName] = []
    self = @
    theTest = _.some if sentence.type is 'existential_quantifier' 
    theTest = _.all if sentence.type is 'universal_quantifier' 
    return theTest @world.domain, (object) ->
      self.varStack[variableName].push(object)
      res = self.evaluate sentence.left
      self.varStack[variableName].pop()
      return res
      
  throw new Error "e (evaluate inner) could not evaluate sentence #{JSON.stringify sentence, null, 4}"  


Evaluator::instantiate_terms = (termlist) ->
  res = []
  for term in termlist
    if term.type is 'name'
      if not (term.name of @world.names)
        throw new Error "The name #{term.name} is not defined in this world."
      res.push @world.names[term.name]
    else if term.type is 'variable'
      variable = term
      unless @varStack[variable.name]?.length > 0
        throw new Error "The variable #{variable.name} is not bound by any quantifier."
      res.push _.last @varStack[variable.name]
    else
      throw new Error "Encountered a term of unknown type: #{JSON.stringify term, null, 4}"
  return res


exports.evaluate = evaluate  