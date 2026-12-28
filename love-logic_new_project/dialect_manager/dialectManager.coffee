_ = require 'lodash'

symbols = require('../symbols')


dialects =
  lpl :
    available : true
    description : 'The language and natural deduction proof system presented in Barker-Plummer, Barwise and Etchemndy’s ‘Language, Proof and Logic’'
    textbook : "‘Language, Proof and Logic’ by Barker-Plummer, Barwise & Etchemendy"
    versions : 
      "0.1" : # version 0.1
        symbols : 'default'
        parser : 'awFOL'
        rules : 'fitch'
        treeRules : 'logicbook_tree'
  teller :
    available : true
    description : 'The language and natural deduction proof system presented in Teller’s ‘A Modern Formal Logic Primer’ (1998)'
    textbook : "‘A Modern Formal Logic Primer’ by Teller"
    versions : 
      "0.1" : 
        symbols : 'teller'
        parser : 'teller'
        rules : 'teller'
  copi :
    available : false
    versions : 
      "0.1" : 
        symbols : 'copi'
        parser : 'copi'
        # TODO : copi rules don’t exist yet!
        rules : 'copi'
  forallx :
    available : true
    description : 'The language and natural deduction proof system presented in Magnus’ ‘forallx’ (2014)'
    textbook : "‘forallx’ Primer by Magnus"
    versions : 
      "0.1" : 
        symbols : 'forallx'
        parser : 'forallx'
        rules : 'forallx'
  logicbook :
    available : true
    description : 'The language and natural deduction proof system presented in Bergmann, Moore and Nelson’s ‘The Logic Book’ (2014)'
    textbook : "‘The Logic Book’ by Bergmann, Moore and Nelson"
    versions : 
      "0.1" : 
        symbols : 'logicbook'
        parser : 'logicbookFOL'
        rules : 'logicbook'
        treeRules : 'logicbook_tree'
    

# What parsing, writing and checking depend on.
class Dialect
  constructor : ({@name, @version, @symbolsName, @parserName, @rulesName, @treeRulesName}) ->
  getSymbols : () -> symbols[@symbolsName]
  getParser : () -> parsers[@parserName]
  # (These are looked up when needed because rule sets are registered later.)
  getRules : () -> ruleSets[@rulesName]
  getTreeRules : () -> ruleSets[@treeRulesName]

# `name` can also be an object with a `name` and a `version`, such as a `Dialect`.
# `version` is optional.
createDialect = (name, version) ->
  if name?.version?
    version = name.version
    name = name.name
  allVersions = dialects[name]?.versions
  throw new Error "unknown dialect ‘#{name}’" unless allVersions?
  unless version?
    version = Math.max(_.keys(allVersions)...)
  throw new Error "unknown version ‘#{version}’ of dialect ‘#{name}’" unless Object::hasOwnProperty.call(allVersions, version)
  d = allVersions[version]
  return new Dialect({
    name, version, symbolsName:d.symbols, parserName:d.parser, rulesName:d.rules, treeRulesName:d.treeRules
  })

# The current dialect is used wherever no dialect is specified.
currentDialect = undefined
set = (name, version) ->
  currentDialect = createDialect(name, version)
  return undefined
exports.set = set
# Change some aspects of the current dialect only.
modifyCurrentDialect = (changes) ->
  currentDialect = new Dialect(_.assign({}, currentDialect, changes))
  return undefined

# Returns the current dialect if `name` is missing.
exports.getDialect = (name, version) ->
  return currentDialect unless name?
  return name if name instanceof Dialect
  return createDialect(name, version)
exports.getCurrentDialectNameAndVersion = () ->
  return {name:currentDialect.name, version:currentDialect.version}
exports.getTextbookForDialect = (name) ->
  name ?= currentDialect.name
  throw new Error "unknown dialect ‘#{name}’" unless Object::hasOwnProperty.call(dialects, name)
  return dialects[name].textbook
exports.getAllDialectNamesAndDescriptions = () ->
  dialectNames = _.keys(dialects)
  res = []
  for key in dialectNames
    d = dialects[key]
    continue unless d.available is true
    res.push { name:key, description:d.description, textbook:d.textbook }
  return res

exports.getTreeRules = () -> currentDialect.getTreeRules()

exports.listDialects = () ->
  return _.keys(dialects)
  
exports.setSymbols = (name) -> modifyCurrentDialect {symbolsName:name}
exports.getSymbols = (name) ->
  unless name?
    return currentDialect.getSymbols()
  return symbols[name] if Object::hasOwnProperty.call(symbols, name)
exports.getSymbolsName = () -> currentDialect.symbolsName

parsers = 
  awFOL : require '../parser/awFOL'
  copi : require '../parser/copiFOL'
  teller : require '../parser/tellerFOL'
  forallx : require '../parser/forallxFOL'
  logicbookFOL : require '../parser/logicbookFOL'
exports.registerParser = (name, parser) ->
  parsers[name] = parser
exports.getParser = (name) -> 
  unless name of parsers
    throw new Error "unknown parser #{name}"
  return parsers[name]
exports.getCurrentParser = () -> currentDialect.getParser()
exports.getCurrentParserName = () -> currentDialect.parserName
exports.setCurrentParser = (name) ->
  unless name of parsers
    throw new Error "unknown parser ‘#{name}’"
  modifyCurrentDialect {parserName:name}

  
ruleSets = {}
exports.registerRuleSet = (name, rules) ->
  ruleSets[name] = rules
exports.getCurrentRules = () -> currentDialect.getRules()
exports.getCurrentRulesName = () -> currentDialect.rulesName
exports.setCurrentRules = (name) -> modifyCurrentDialect {rulesName:name}

# A default:
set('lpl')
