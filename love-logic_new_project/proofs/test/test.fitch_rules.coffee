chai = require 'chai' 
expect = chai.expect
_ = require 'lodash'

dialectManager = require('../../dialect_manager/dialectManager')
proof = require '../proof'

oldRules = []
oldParser = []
oldSymbols = []
pushRulesAndParser = () ->
  oldRules.push dialectManager.getCurrentRulesName()
  oldParser.push dialectManager.getCurrentParserName()
  oldSymbols.push dialectManager.getSymbolsName()
popRulesAndParser = () ->
  dialectManager.setCurrentRules(oldRules.pop())
  dialectManager.setCurrentParser(oldParser.pop())
  dialectManager.setSymbols(oldSymbols.pop())
setRulesAndParser = () ->
  dialectManager.set('lpl')
   
testProof = (proofText, expected) ->
  theProof = proof.parse proofText
  console.log theProof if _.isString(theProof)
  newPrfTxt = theProof.toString({numberLines:true})
  console.log newPrfTxt
  theProof = proof.parse newPrfTxt
  result = theProof.verify()
  if expected
    if result isnt expected
      console.log theProof.listErrorMessages()
    expect(result).to.be.true
  else
    expect(result).to.be.false
  
describe "fitch_rules", ->
  
  before () ->
    pushRulesAndParser()
    setRulesAndParser()
  after () ->
    popRulesAndParser()
    
  

  it "does not allow universal elimination on a quantifier which binds nothing", ->
    testProof("∀x F(a)   Premise\nF(a)      ∀ Elim 1", false)
    testProof("∀x ∃x F(x)   Premise\n∃x F(x)      ∀ Elim 1", false)

  it "spots a mistake in universal intro", ->
    text = '''
      |          
      |---       
      || [a]     Premise 
      ||---      
      || a=a     = Intro 
      | ∀x x=a   ∀ Intro 3-5
    '''
    testProof(text, false)
  it "allows a correct universal intro proof", ->
    text = '''
      |          
      |---       
      || [a]     Premise 
      ||---      
      || a=a     = Intro 
      | ∀x x=x   ∀ Intro 3-5
    '''
    testProof(text, true)


  it "spots a mistake in conditional universal intro", ->
    text = '''
      |                  
      |---               
      || [a]F(a)         Premise 
      ||---              
      || a=a             = Intro 
      | ∀x(F(x) → a=x)   ∀ Intro 3-5
    '''
    testProof(text, false)
  it "allows a correct conditional universal intro", ->
    text = '''
      |                  
      |---               
      || [a]F(a)         Premise 
      ||---              
      || a=a             = Intro 
      | ∀x(F(x) → x=x)   ∀ Intro 3-5
    '''
    testProof(text, true)


  it "does not allow an incorrect proof with variables", ->
    text = '''
      |            
      |---         
      || [y]       Premise 
      ||---        
      ||| [y]      Premise 
      |||---       
      ||| y=y      = Intro 
      || ∀x x=y    ∀ Intro 5-7
      | ∀y∀x x=y   ∀ Intro 3-8
    '''
    testProof(text, false)

describe "fitch_rules (scope of names and variables)", ->
  check = (text, expected) ->
    expect(proof.parse(text).verify(), text).to.equal(expected)
  before -> 
    @previousDialect = dialectManager.getCurrentDialectNameAndVersion()
    dialectManager.set('lpl')
  after -> 
    dialectManager.set(@previousDialect.name, @previousDialect.version)

  it "does not substitute for variables bound by an inner quantifier", ->
    check('1. all x exists x x=a // premise\n2. exists x b=a // all elim 1', false)
    check('1. exists y all x R(x,y) // premise\n2. exists x exists y all x R(x,y) // exists intro 1', true)
    check('1. all x not R(b,a) // premise\n2. exists x all x not R(x,a) // exists intro 1', false)
  
  it "requires general conditional proof to replace every occurrence of the name in the box", ->
    text = (conclusion) -> """
      1. all x (F(x) arrow G(x))
      2. ---
      3. | [b] F(b)
      4. | ---
      5. | F(b) arrow G(b)      // all elim 1
      6. | G(b)                 // arrow elim 3,5
      7. #{conclusion}          // all intro 3-6
    """
    check(text('all x (F(x) arrow G(x))'), true)
    check(text('all x (F(x) arrow G(b))'), false)
    check(text('all x (F(b) arrow G(x))'), false)
    # This one used to be accepted:
    text = """
      1. all x all y x=y
      2. ---
      3. | [b] b=a
      4. | ---
      5. | all y b=y             // all elim 1
      6. | b=b                   // all elim 5
      7. all x (x=a arrow b=b)   // all intro 3-6
    """
    check(text, false)
