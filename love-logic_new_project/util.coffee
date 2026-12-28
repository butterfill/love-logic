dialectManager = require('./dialect_manager/dialectManager')

# The attributes of an expression which are themselves expressions (or lists of them), in the
# order they are visited.  To add an attribute, add it here or to `VALUES` (and to
# `ExpressionParts` in `types/index.d.ts`).
PARTS = [
  'box'
  'substitutions', 'from', 'to'       # for substitutions
  'boundVariable'
  'termlist'
  'term'                              # for boxes
  'left', 'right'
]
# The other attributes which matter to what an expression is, all with primitive values.
# (Attributes about how it was written, like `symbol` and `location`, are not listed.)
VALUES = ['type', 'name', 'letter', 'value']

isPrimitive = (value) -> typeof value in ['boolean', 'number', 'string']
exports.isPrimitive = isPrimitive

exports.uniq = (list) -> Array.from(new Set(list))


# `fn` is told where it is by its second argument, `position`.  This has these properties,
# each `true` for a part of an expression and for everything within that part.
POSITIONS =
  box : 'inBox'
  substitutions : 'inSub'
  from : 'inSubLeft'        # (Everything `inSubLeft` is also `inSub`.)
  boundVariable : 'inBoundVariable'

# Both walks visit children before parents, including null in ψ[α-->null].
# Only walkMutate writes the callback's return values back into the tree.
# `fn` is called with an expression, term or substitution, and `position` (see above).
# Use `o.stopAtBinder` to ignore any quantifier binding this variable, and all it contains.
# Both throw if given `undefined`, because getting it is almost certainly an error.
walk = (expression, fn, o) ->
  traverse(expression, fn, o, false)
  return expression
exports.walk = walk

walkMutate = (expression, fn, o) -> traverse(expression, fn, o, true)
exports.walkMutate = walkMutate

traverse = (expression, fn, o, mutate, position={}) ->
  if Array.isArray(expression)
    if mutate
      return (traverse(e, fn, o, true, position) for e in expression)
    traverse(e, fn, o, false, position) for e in expression
    return

  if expression is null
    return fn(expression, position)

  # A substitution for a variable stops at a quantifier binding it.
  if expression.boundVariable? and o?.stopAtBinder? and areIdenticalExpressions(expression.boundVariable, o.stopAtBinder)
    return expression

  for part in PARTS
    # (`to` is `null` in substitutions like `ψ[α-->null]`.)
    continue unless expression[part]? or (part is 'to' and expression.type is 'substitution')
    partPosition = position
    if part of POSITIONS
      partPosition = Object.assign {}, position, {"#{POSITIONS[part]}":true}
    result = traverse(expression[part], fn, o, mutate, partPosition)
    expression[part] = result if mutate

  return fn(expression, position)


# The attributes with primitive values come first because comparing them is quick 
# and usually enough to show that two expressions differ.
exports.PARTS = PARTS
ATTRIBUTES = VALUES.concat(PARTS)
exports.ATTRIBUTES = ATTRIBUTES

# Walk through `firstExp` and `otherExp` comparing them with `comparator`.
# Stop as soon as `comparator` returns false.
# This will visit termlists, terms, and bound variables.
# It will also visit substitution lists, individual substitutions 
# and their components (like `τ` and `α` in `φ[τ-->α]`) and boxes (like `[a]φ`).
#
# Note that `fn` can receive primitive values, and also null (when visiting 
# substitutions like `ψ[α-->null]`).
walkCompare = (firstExp, otherExp, comparator, o={}) ->

  if comparator?
    result = comparator(firstExp, otherExp)
    return result unless result is undefined
  
  if firstExp is null or otherExp is null
    return (firstExp is otherExp)

  # Primitive values (`undefined` included) must be identical.
  if typeof firstExp isnt 'object' or typeof otherExp isnt 'object'
    return (firstExp is otherExp)
  
  if Array.isArray(firstExp) or Array.isArray(otherExp)
    return false unless Array.isArray(firstExp) and Array.isArray(otherExp) 
    return false unless firstExp.length is otherExp.length
    for e, idx in firstExp
      return false unless walkCompare(e, otherExp[idx], comparator)
    return true
  
  for attr in ATTRIBUTES
    if attr of firstExp or attr of otherExp
      return false unless attr of firstExp and attr of otherExp
      return false unless walkCompare(firstExp[attr], otherExp[attr], comparator)

  return true
exports.walkCompare = walkCompare

areIdenticalExpressions = (firstExp, otherExp, o) ->
  return walkCompare(firstExp, otherExp, undefined, o)
exports.areIdenticalExpressions = areIdenticalExpressions


find = (expression, finder) ->
  decision = finder(expression)
  return decision unless decision is undefined
  
  return undefined if expression is null
  
  return undefined if isPrimitive(expression)
  
  if Array.isArray(expression)
    for x in expression
      decision = find(x, finder)
      return decision unless decision is undefined
    return undefined
  
  for attr in ATTRIBUTES
    if attr of expression
      decision = find(expression[attr], finder)
      return decision unless decision is undefined

  return undefined
exports.find = find  
  
# `mutateFinder` returns on object containing two things: `newExpression` 
# which replaces the expression it recieves (unless this is undefined,
# which means no change is made); and `aResult`, which will be returned 
# wrapped in an object along with `mutatedExpression`.
# For convenience, `mutateFinder` may return undefined (which means keep going
# without doing anything).
walkMutateFindOne = (expression, mutateFinder, o) ->
  # `theResult` stores the result of applying `mutateFinder` to 
  # `expression` and its parts.
  theResult = undefined
  
  wrappedFn = (e, position) ->
    # Once `mutateFinder` has yielded a result, we do nothing.
    return e unless theResult is undefined

    # Note: `mutateFinder` can return undefined (that's why `or {}`).
    {newExpression, aResult } = mutateFinder(e, position) or {}
    theResult = aResult
    return newExpression unless newExpression is undefined
    return e

  mutatedExpression = walkMutate(expression, wrappedFn, o)
  return {theResult, mutatedExpression}
exports.walkMutateFindOne = walkMutateFindOne

  

# This modifies `expression` in place.
# If you create a function that adds attributes to expressions, 
# update this function to be sure that it deletes them.
delExtraneousProperties = (expression) ->
  # For testing, this might be called indirectly with strings or numbers.
  # When that happens, just return what was sent.
  return expression unless expression?.type?
  
  return walk(expression, _delExtraneousProperties)

_delExtraneousProperties = (expression) ->
  return expression if expression is null   # (Because `null` can occur in substitutions.)
  for attr in ['location','symbol','parent']
    delete(expression[attr]) if attr of expression
  for own attr, value of expression
    if typeof value is 'function'
      delete(expression[attr])
  return expression
exports.delExtraneousProperties = delExtraneousProperties


# Returns a clone of expression with no extraneousProperties.
cloneExpression = (expression) ->
  
  # # Some things might be slow because `cloneExpression` is used a lot
  # # in doing substitutions (which get looped quite a bit).
  if expression is null
    return null

  return expression if isPrimitive(expression)
  
  if Array.isArray(expression)
    return (cloneExpression(x) for x in expression)
  
  _clone = {}
  for attr in ATTRIBUTES
    if attr of expression
      _clone[attr] = cloneExpression(expression[attr])

  return _clone

exports.cloneExpression = cloneExpression

# Like `cloneExpression`, but keeps everything else attached to each part, such as `symbol`
# and methods.  (These are not themselves cloned.)
cloneWithExtras = (expression) ->
  return expression if expression is null or isPrimitive(expression)
  return (cloneWithExtras(x) for x in expression) if Array.isArray(expression)
  _clone = Object.assign {}, expression
  for attr in PARTS
    _clone[attr] = cloneWithExtras(expression[attr]) if expression[attr]?
  return _clone
exports.cloneWithExtras = cloneWithExtras

# Create a string representation of a fol expression.
# It uses the symbols that were specified when the expression was parsed (where these exist) unless param `o.replaceSymbols` is true or `o.symbols` is specified.
expressionToString = (expression, o) ->
  o = Object.assign {}, o   # (Do not modify the caller’s object.)
  if o.symbols?
    o.replaceSymbols = true
  else 
    # (Even if we are not replacing symbols, these determine things like the use of brackets.)
    o.symbols = dialectManager.getDialect(o.dialect).getSymbols()
  
  # Help with debug 
  return "#{expression}" if isPrimitive(expression) or Array.isArray(expression)

  # This counter is used to index the symbols when param `o.wrapWithDivs` is true.
  symbolNum = 0
  
  walker = (e) ->
    return 'null' if e is null 
    
    symbolNum += 1
    
    return "#{e}" if isPrimitive(e)

    if Array.isArray(e)
      if o.symbols.predicationBracketsAndCommas is false
        return e.join('')
      else
        return e.join(',')
      

    if not e?.type?
      return '[undefined]' if e is undefined
    
    if e.type in ['variable','name','name_hat','term_metavariable','term_metavariable_hat']
      return e.name unless e.substitutions
      return "{#{e.name}[#{e.substitutions}]}"
    
    if e.type is 'box'
      return "[#{e.term}]"
    
    if e.type is 'termlist'
      return (x.name for x in e)
    
    if e.type is 'substitution'
      return "#{e.from}-->#{e.to}"
    
    if e.box?
      aBox = e.box
    
    if e.substitutions
      theSubs = "[#{e.substitutions}]"
    
    if e.termlist? 
      symbol = e.name or e.symbol or o.symbols[e.type] or e.type
      if o.symbols.singleLetterPredicates is true and e.type is 'predicate'
        # `symbol` is the name of the predicate.
        # Replace the name with just the first letter unless the name
        # is of the form /[A-Z][0-9]*/:
        unless symbol.replace(/[A-Z][0-9]*/, '') is ''
          symbol = symbol[0]
      if o.symbols.predicationBracketsAndCommas is false
        middle = "#{symbol}#{e.termlist.join('')}"
      else
        middle = "#{symbol}(#{e.termlist.join(',')})"
  
    if e.type is 'identity'
      symbol = (e.symbol or '=')
      [lhs,rhs] = e.termlist
      middle = "#{lhs}#{symbol}#{rhs}"
    
    if e.type in ['sentence_letter','expression_variable']
      middle = e.letter

    if e.type is 'value'
      middle = "#{((e.symbol if e.symbol?) or (o.symbols.false if e.value is "false" or e.value is false) or e.value)}"
    
    bracketsNeeded = e.right?
    left_bracket = ""
    right_bracket = ""
    if bracketsNeeded 
      left_bracket = "(" 
      right_bracket = ")" 

    # All of the following need the `symbol`, e.g. `and` or `arrow`
    symbol = e.symbol or o.symbols[e.type] or ''
    if o.wrapWithDivs
      symbol = "<span class='_symbolWrap' data-symbolNum='#{symbolNum}'>#{symbol}</span>"
    
    if e.boundVariable?
      # e is a quantifier phrase
      variableName = e.boundVariable
      if o.symbols.universal_quantifier is '' or o.symbols.quantifiersInBrackets is true
        # Copi style
        middle = "(#{symbol}#{variableName})#{left_bracket}#{e.left}#{e.right or ''}#{right_bracket}"
      else
        middle = "#{symbol}#{variableName} #{left_bracket}#{e.left}#{e.right or ''}#{right_bracket}"
    
    if e.left? and not e.boundVariable?
      if not e.right?   # e.g. `not P`
        middle = "#{left_bracket}#{symbol}#{e.left or ''}#{right_bracket}"
      else 
        middle = "#{left_bracket}#{e.left or ''} #{symbol} #{e.right or ''}#{right_bracket}"
        
    if o.wrapWithDivs
      middle = "<span class='_expressionWrap'>#{middle}</span>"
      
    return "#{aBox or ''}#{middle}#{theSubs or ''}"

  if o.replaceSymbols
    eClone = cloneExpression expression
  else
    eClone = cloneWithExtras expression
  expressionStr = walkMutate eClone, walker
  
  _cleanUp = 
    remove_extra_whitespace :
      from : /\s+/g
      to : ' '
    remove_space_between_quantifiers : 
      from : /([∀∃].)\s+([∀∃].)/
      to: '$1$2'
    remove_space_between_quantifier_and_brackets : 
      from : /([∀∃].)\s+(\()/
      to: '$1$2'
    remove_outer_brackets :
      #   (^\s*\()    --- start of line, any amount of space, left bracket
      #   ([\s\S]*)   --- anything at all
      #   (\)\s*$)    --- right bracket, any amount of space, end of line
      from : /(^\s*\()([\s\S]*)(\)\s*$)/
      to : '$2'
  unless (o.symbols.universal_quantifier is '' or o.symbols.quantifiersInBrackets is true) and expression.boundVariable?
    # no cleanup for Copi style (will break!)
    for k, rplc of _cleanUp
      expressionStr = expressionStr.replace(rplc.from, rplc.to)
  return expressionStr.trim()
  
exports.expressionToString = expressionToString



# Takes a set of matches (from metavariables to terms or expressions) and 
# returns a string representation.
matchesToString = (matches) ->
  return "false" if matches is false 
  return "[no]" if not matches 
  _str = ""
  for own k,v of matches
    if v?.type? 
      _str = "#{_str}\n\t#{k} : #{expressionToString v}"
  return _str
exports.matchesToString = matchesToString



# Apply `fn` to `expression` until doing so makes no difference 
# according to `comparitor` and then return the result.
# This function uses clones so `expression` itself will not be modified.
# Note: `fn` must return an expression.
exhaust = (expression, fn, comparator) ->
  comparator ?= areIdenticalExpressions
  pre = null
  post = expression
  while not comparator(pre, post)
    pre = post
    post = fn(cloneExpression(pre))
  return post
exports.exhaust = exhaust  


listOfAtomicExpressionsComparator = (left, right) ->
  # Shorter lists go first.
  return -1 if left.length < right.length
  return 1 if left.length > right.length
  
  for leftElement, idx in left
    result = atomicExpressionComparator leftElement, right[idx]
    return result unless result is 0
  
  return 0
exports.listOfAtomicExpressionsComparator = listOfAtomicExpressionsComparator


atomicExpressionComparator = (left, right) ->
  result = _typeComparator(left.type, right.type)
  return result unless result is 0
  
  # Negated atomic statements are sorted according to the sort order of what they negate.
  if left.type is 'not' and right.type isnt 'not'
    test = atomicExpressionComparator left.left, right
    return 1 if test is 0  #not comes after the unnegated thing
    return test

  if left.type isnt 'not' and right.type is 'not'
    test = atomicExpressionComparator left, right.left
    return -1 if test is 0  #not comes after the unnegated thing
    return test

  if left.type is 'not' and right.type is 'not'
    return atomicExpressionComparator left.left, right.left
    
  # From now on, we know that `left` and `right` are of the same type.

  # Truth values are sorted by value
  if left.value?
    return -1 if left.value < right.value
    return 1 if left.value > right.value
    return 0

  # Sentence letters are sorted by name.
  if left.letter?
    return -1 if left.letter < right.letter
    return 1 if left.letter > right.letter
    return 0
  
  # Predicates are sorted by name.
  if left.name?
    return -1 if left.name < right.name
    return 1 if left.name > right.name
    return 0
  
  # Identity statements are sorted like this.
  if left.termlist?
    leftToCompare = max left.termlist[0], left.termlist[1], termComparator
    rightToCompare = max right.termlist[0], right.termlist[1], termComparator
    return termComparator leftToCompare, rightToCompare
  
  throw new Error "Could not do a comparison for #{JSON.stringify left,null,4}"
exports.atomicExpressionComparator = atomicExpressionComparator


max = (left, right, comparator) ->
  return left unless comparator(left,right)>0
  return right


# A comparator for variables and names only.
termComparator = (left, right) ->
  result =  _typeComparator(left.type, right.type)
  return result unless result is 0
  
  return -1 if left.name < right.name
  return 1 if left.name > right.name
  return 0
exports.termComparator = termComparator


# A comparator for some expression types.
_typeComparator = (left, right) ->
  if left is 'not' or right is 'not'
    # we do not sort nots
    return 0
  order = {value:5, sentence_letter:10, predicate:20, identity:30, "name":50, "variable":60}
  return -1 if  order[left] < order[right]
  return 1 if  order[left] > order[right]
  return 0

  
# Returns a list of terms in `expression`.
# (What is returned are the actual terms (objects), not their names.)
# Includes the variable attached to a quantifier.
listTerms = (expression) ->
  terms = []
  fn = (expression) ->
    if expression?.type in ['variable','name','term_metavariable']
      terms.push(expression)
  walk expression, fn
  return terms
exports.listTerms = listTerms



# Returns an object with lists of the names of the metavariables (such as α and ψ)
# in various parts of an expression.
listMetaVariableNames = (expression) ->
  result = 
    inExpression : []
    inBox : []
    inSub : 
      left : []
      right : []

  walker = (expression, position) ->
    return expression if not expression?.type?
    return expression if expression.type isnt 'term_metavariable' and expression.type isnt 'expression_variable'
    theName = (expression.letter if expression?.letter?) or expression.name
    if position.inSub
      if position.inSubLeft
        result.inSub.left.push theName
      else
        result.inSub.right.push theName
    else
      if position.inBox
        result.inBox.push theName
      else
        result.inExpression.push theName
    return expression

  walk expression, walker
  return result
exports.listMetaVariableNames = listMetaVariableNames

exports.listMetaVariableNamesAsList = (expression) ->
  i = listMetaVariableNames(expression)
  return [].concat(i.inExpression).concat(i.inBox).concat(i.inSub.left).concat(i.inSub.right)
    
# A list of everything that counts as an expression in awFOL.
expressionTypes = [
  'existential_quantifier'
  'universal_quantifier'
  'and'
  'or'
  'nand'
  'nor'
  'arrow'
  'double_arrow'
  'not'
  'value'
  'predicate'
  'identity'
  'expression_variable'
  'sentence_letter'
]
exports.expressionTypes = expressionTypes

termTypes = [
  'name'
  'name_hat'
  'variable'
  'term_metavariable'
  'term_metavariable_hat'
]
exports.termTypes = termTypes

# Return true if an expression contains substitutions.
expressionContainsSubstitutions = (expression) ->
  finder = (e) ->
    return true if e?.substitutions?
    return undefined
  test = find expression, finder
  return true if test is true
  return false
exports.expressionContainsSubstitutions = expressionContainsSubstitutions

# Return true if sub is in expression.substitutions.
expressionHasSub = (expression, sub) ->
  return false unless expression?.substitutions? 
  for candidateSub in expression.substitutions
    if areIdenticalExpressions(candidateSub.from, sub.from) and areIdenticalExpressions(candidateSub.to, sub.to) 
      return true
  return false
exports.expressionHasSub = expressionHasSub

# returns, e.g., ['FOL'] or ['SL','QL']
exports.getLanguageNames = (dialect) ->
  symbols = dialectManager.getDialect(dialect).getSymbols()
  propLanguageName = symbols?.propLanguageName
  predLanguageName = symbols?.predLanguageName or 'quantificational logic'
  res = [predLanguageName]
  if propLanguageName? and propLanguageName isnt predLanguageName
    res.unshift(propLanguageName)
  return res

exports.getPredLanguageName = () ->
  return dialectManager.getSymbols()?.predLanguageName or 'quantificational logic'