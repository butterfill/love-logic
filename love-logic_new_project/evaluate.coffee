_ = require 'lodash'
dialectManager = require('./dialect_manager/dialectManager')

    
# evaluates `sentenceText` (a sentence of FOL)
# against world `world`: ie returns true if the sentence
# is true in the world and false otherwise
#
evaluate = (sentenceText, world) ->
  e = new Evaluator(sentenceText, world)
  return e.evaluate()

# Identity, domain membership and predicate tuples use the same equality.
# Lodash 4 compares several more kinds of object by contents than Lodash 3 did.
# Keep those distinct, even inside a tuple or record.
# Lodash 3 compared only enumerable string keys on records. Project the
# graph only when symbol keys occur, retaining cycles and prototypes.
stringKeysOnly = (value, seen=new WeakMap()) ->
  return value unless _.isArray(value) or Object::toString.call(value) is '[object Object]'
  return seen.get(value) if seen.has(value)
  copy = if _.isArray(value) then new Array(value.length) else Object.create(Object.getPrototypeOf(value))
  seen.set(value, copy)
  for own key, part of value
    Object.defineProperty(copy, key, {value:stringKeysOnly(part, seen), enumerable:true})
  return copy

compareObjects = (a, b) ->
  return true if a is b
  return undefined unless _.isObjectLike(a) and _.isObjectLike(b)
  switch Object::toString.call(a)
    when '[object Map]', '[object Set]', '[object ArrayBuffer]', '[object DataView]' then return false
    when '[object BigInt64Array]', '[object BigUint64Array]', '[object Symbol]'
      return false
    when '[object Uint8Array]'
      # A Node Buffer and a Uint8Array with the same bytes compared equal.
      if Object::toString.call(b) is '[object Uint8Array]'
        return a.length is b.length and a.every((byte, i) -> byte is b[i])
    when '[object Object]'
      if Object.getOwnPropertySymbols(a).length or Object.getOwnPropertySymbols(b).length
        return false unless Object::toString.call(b) is '[object Object]'
        return sameValue(stringKeysOnly(a), stringKeysOnly(b))
    when '[object Date]'
      return false if _.isNaN(+a)
  return undefined # Use the ordinary deep comparison.

sameValue = (a, b) -> _.isEqualWith(a, b, compareObjects)

# Useful to have a prototype so we can keep track of
# the world in which we're evaluating the sentence, and 
# the values assigned to variables (for evaluating quantifiers).
Evaluator = (sentenceText, @world) ->
  if _.isString(sentenceText)
    @sentence = dialectManager.getCurrentParser().parse(sentenceText)
  else
    @sentence = sentenceText    
  # `varStack` is used in interpreting quantifier expressions.
  # it is a map from variable names to lists of the objects assigned to them, innermost
  # quantifier last.  (The list is empty when no quantifier currently binds the variable.)
  @varStack = {}
  return @
  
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
    return @evaluate(sentence.left) is @evaluate(sentence.right)
  
  if sentence.type is 'sentence_letter'
    # A missing letter is false, including when returned directly by and/or.
    return Boolean(@world[sentence.letter])
  
  if sentence.type is 'predicate' or sentence.type is 'identity'
    values = @instantiate_terms(sentence.termlist)
    if sentence.type is 'identity'
      [left, right] = values
      return sameValue(left, right) and _.some(@world.domain, (object) -> sameValue(object, left))
    # `values` must be one of the tuples in the predicate’s extension.  (So a tuple with
    # too many members doesn’t count: `F(a)` isn’t true because `F` is true of [a,b].)
    return _.some @world.predicates?[sentence.name], (tuple) -> sameValue(tuple, values)
  
  if sentence.type is 'existential_quantifier' or sentence.type is 'universal_quantifier'
    boundVariable = sentence.boundVariable
    variableName = boundVariable.name
    if not _.has(@varStack, variableName)
      @varStack[variableName] = []
    self = @
    theTest = _.some if sentence.type is 'existential_quantifier' 
    theTest = _.every if sentence.type is 'universal_quantifier' 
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
      if not (@world.names? and _.has(@world.names, term.name))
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