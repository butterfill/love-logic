dialectManager = require('./dialect_manager/dialectManager')

    
# evaluates `sentenceText` (a sentence of FOL)
# against world `world`: ie returns true if the sentence
# is true in the world and false otherwise
#
evaluate = (sentenceText, world) ->
  e = new Evaluator(sentenceText, world)
  return e.evaluate()

# Are `a` and `b` the same object as far as a world is concerned?  This is used for identity,
# membership of the domain and the members of predicate tuples.
# Arrays, records and dates are compared by content.  (A record is an object which is not
# one of the kinds built in to JavaScript: its enumerable properties are compared.)
# Anything else, such as a function or a `Map`, is the same only as itself.
# `inProgress` lists pairs already being compared, in case an object contains itself.
sameValue = (a, b, inProgress=[]) ->
  return true if a is b or (Number.isNaN(a) and Number.isNaN(b))
  return false unless isObject(a) and isObject(b)
  kind = Object::toString.call(a)
  return false unless kind is Object::toString.call(b)
  return a.getTime() is b.getTime() if kind is '[object Date]'
  return false unless kind in ['[object Array]', '[object Object]']
  return false if kind is '[object Array]' and a.length isnt b.length
  return false if kind is '[object Object]' and getRecordType(a) isnt getRecordType(b)

  # A cycle must return to the same pair on both sides.
  for [x, y] in inProgress
    return x is a and y is b if x is a or y is b
  inProgress = inProgress.concat([[a, b]])
  if kind is '[object Array]'
    # Only indexed entries belong to a tuple. A gap differs from an explicit undefined.
    for i in [0...a.length]
      return false unless has(a, i) is has(b, i) and sameValue(a[i], b[i], inProgress)
    return true

  keys = Object.keys(a)
  return false unless keys.length is Object.keys(b).length
  return keys.every (key) ->
    Object::propertyIsEnumerable.call(b, key) and sameValue(a[key], b[key], inProgress)

isObject = (value) -> typeof value is 'object' and value isnt null

# Records of different classes are different.  All those without a class are of one type.
getRecordType = (record) ->
  prototype = Object.getPrototypeOf(record)
  while prototype? and Object.getPrototypeOf(prototype)?
    return prototype.constructor if has(prototype, 'constructor')
    prototype = Object.getPrototypeOf(prototype)
  return null

has = (object, key) -> Object::hasOwnProperty.call(object, key)

# Useful to have a prototype so we can keep track of
# the world in which we're evaluating the sentence, and 
# the values assigned to variables (for evaluating quantifiers).
Evaluator = (sentenceText, @world) ->
  if typeof sentenceText is 'string'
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
  
  domain = @world.domain ? []

  if sentence.type is 'predicate' or sentence.type is 'identity'
    values = @instantiate_terms(sentence.termlist)
    if sentence.type is 'identity'
      [left, right] = values
      return sameValue(left, right) and domain.some((object) -> sameValue(object, left))
    # `values` must be one of the tuples in the predicate’s extension.  (So a tuple with
    # too many members doesn’t count: `F(a)` isn’t true because `F` is true of [a,b].)
    extension = @world.predicates?[sentence.name] ? []
    return extension.some (tuple) -> sameValue(tuple, values)
  
  if sentence.type is 'existential_quantifier' or sentence.type is 'universal_quantifier'
    boundVariable = sentence.boundVariable
    variableName = boundVariable.name
    if not has(@varStack, variableName)
      @varStack[variableName] = []
    self = @
    isTrueOf = (object) ->
      self.varStack[variableName].push(object)
      res = self.evaluate sentence.left
      self.varStack[variableName].pop()
      return res
    return domain.some(isTrueOf) if sentence.type is 'existential_quantifier'
    return domain.every(isTrueOf)
      
  throw new Error "e (evaluate inner) could not evaluate sentence #{JSON.stringify sentence, null, 4}"  


Evaluator::instantiate_terms = (termlist) ->
  res = []
  for term in termlist
    if term.type is 'name'
      if not (@world.names? and has(@world.names, term.name))
        throw new Error "The name #{term.name} is not defined in this world."
      res.push @world.names[term.name]
    else if term.type is 'variable'
      variable = term
      unless @varStack[variable.name]?.length > 0
        throw new Error "The variable #{variable.name} is not bound by any quantifier."
      res.push @varStack[variable.name].slice(-1)[0]
    else
      throw new Error "Encountered a term of unknown type: #{JSON.stringify term, null, 4}"
  return res


exports.evaluate = evaluate  