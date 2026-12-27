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
  dialectManager.set('forallx')
   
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
  
describe "forallx_rules", ->
  
  before () ->
    pushRulesAndParser()
    setRulesAndParser()
  after () ->
    popRulesAndParser()
    
  
  it "verifies a simple proof", ->
    text = '''
      | A                   premise
      |---
      | B or A						or I 1
    '''
    testProof(text, true)
  
  it "verifies a universal intro proof", ->
    text = '''
      | 
      |---
      | a=a         = intro
      | all x x=x   all intro 3
    '''
    testProof(text, true)
  
  it "spots a universal intro error", ->
    text = '''
      | Fa
      |---
      | all x Fx   all intro 1
    '''
    testProof(text, false)
  
  it "spots another universal intro error", ->
    text = '''
      | all x Fax
      |---
      | Faa        all elim  1
      | all x Fxx   all intro 3
    '''
    testProof(text, false)

  it "verifies an exists elim proof", ->
    text = '''
      | exists x Fx
      | all x (Fx -> Gx)
      |---
      || Fa
      ||---
      || Fa arrow Ga    all elim 2
      || Ga             arrow elim 4,6
      || exists x Gx    exists intro 7
      | exists x Gx     exists elim 1, 4-8
    '''
    testProof(text, true)
  
  it "spots an exists elim error", ->
    text = '''
      | exists x Fx
      | Ga
      |---
      || Fa
      ||---
      || Fa             r 4
      || Ga             r 2
      || exists x Gx    exists intro 7
      | exists x Gx     exists elim 1, 4-8
    '''
    testProof(text, false)

  it "verifies a simple modus-tollens proof", ->
    text = '''
      | A arrow B
      | not B
      |---
      | not A						MT 1,2 
    '''
    testProof(text, true)

  it "verifies a simple dilemma proof", ->
    text = '''
      | A arrow C                   
      | B arrow C
      | A or B
      |---
      | C						DIL 1,2,3 
    '''
    testProof(text, true)

  it "verifies a simple hypothetical-syllogism proof", ->
    text = '''
      | A arrow B                   
      | B arrow C
      |---
      | A arrow C						hypothetical syllogism 1,2 
    '''
    testProof(text, true)

  
  # ---
  # rules of replacement
  
  it "supports rules of replacement (simplest case)", ->
    text = '''
      | A and B      premise
      |---
      | B and A						comm 1
    '''
    testProof(text, true)
  it "supports rules of replacement (one of one subformula)", ->
    text = '''
      | (A and B) or C
      |---
      | (B and A) or C						comm 1
    '''
    testProof(text, true)
  it "supports rules of replacement (all of two subformulae)", ->
    text = '''
      | (A and B) or (C and D)
      |---
      | (B and A) or (D and C)						comm 1
    '''
    testProof(text, true)
  it "supports rules of replacement (one of two subformulae)", ->
    text = '''
      | (A and B) or (C and D)
      |---
      | (B and A) or (C and D)						comm 1
    '''
    testProof(text, true)
  it "supports rules of replacement (all of two subformulae, other side)", ->
    text = '''
      | (A and B) or (C and D)
      |---
      | (A and B) or (D and C)						comm 1
    '''
    testProof(text, true)
  it "supports rules of replacement (both of two nested instances)", ->
    text = '''
      | (A and B) and C
      |---
      | C and (B and A)						comm 1
    '''
    testProof(text, true)
  it "supports rules of replacement (outer only of two nested instances)", ->
    text = '''
      | (A and B) and C
      |---
      | C and (A and B)						comm 1
    '''
    testProof(text, true)
  it "supports rules of replacement (inner only of two nested instances)", ->
    text = '''
      | (A and B) and C
      |---
      | (B and A) and C						comm 1
    '''
    testProof(text, true)
  it "identifies an error using rules of replacement (connective swapped)", ->
    text = '''
      | (A and B) and C
      |---
      | (B or A) and C						comm 1
    '''
    testProof(text, false)
  it "identifies an error using rules of replacement (another connective swapped)", ->
    text = '''
      | (A and B) and C
      |---
      | (B and A) or C						comm 1
    '''
    testProof(text, false)
  it "allows rules of replacement inside quantifiers", ->
    text = '''
      | all x (Fx and Gx) and C
      |---
      | all x (Gx and Fx) and C						comm 1
    '''
    testProof(text, true)
  it "identifies an error using rules of replacement (quantifier variable swapped)", ->
    text = '''
      | all x (Fx and Gx) and C
      |---
      | all y (Gx and Fx) and C						comm 1
    '''
    testProof(text, false)
  it "supports double-negation of replacement, simple", ->
    text = '''
      | ~~A
      |---
      | A						DN 1
    '''
    testProof(text, true)

  it "supports double-negation of replacement, subformula", ->
    text = '''
      | ~~A and B
      |---
      | A and B						double negation 1
    '''
    testProof(text, true)
  it "supports double-negation of replacement, one of two subformulae", ->
    text = '''
      | ~~A and ~~B
      |---
      | A and ~~B						double negation 1
    '''
    testProof(text, true)
  it "supports double-negation of replacement, two of two subformulae", ->
    text = '''
      | ~~A and ~~B
      |---
      | A and B						double negation 1
    '''
    testProof(text, true)
  it "verifies a quantification-replacement proof", ->
    text = '''
      | (not all x Fx) and (not all x Gx)
      |---
      | (exists x not Fx)  and (not all x Gx)     qn 1
    '''
    testProof(text, true)
  it "spots a mistake in a quantification-replacement rule application", ->
    text = '''
      | (not all x Fx) and (not all x Gx)
      |---
      | (all x not Fx)  and (not all x Gx)     qn 1
    '''
    testProof(text, false)

  it "does not let replacement rules change anything else", ->
    for conclusion in ['Fa', 'Fb', 'Fab', 'Ga']
      testProof("1. ¬¬Fa // premise\n2. #{conclusion} // DN 1", conclusion is 'Fa')
      testProof("1. B ∧ ¬¬Fa // premise\n2. B ∧ #{conclusion} // DN 1", conclusion is 'Fa')
  
  it "allows universal intro only when every occurrence of the name is generalised", ->
    premise = '1. ∀xRxx // premise\n2. Raa // all elim 1\n'
    testProof("#{premise}3. ∀xRxx // all intro 2", true)
    testProof("#{premise}3. ∀xRxa // all intro 2", false)
  it "allows universal intro with a quantifier which binds nothing", ->
    testProof('1. Fa // premise\n2. ∀xFa // all intro 1', true)

  it "requires a single name at every free occurrence of the quantified variable", ->
    # (A free variable can be used like a name.)
    for instance in ['Raa', 'Rxx', 'Ryy', 'Rax', 'Rab', 'Rxy']
      testProof("1. ∀xRxx // premise\n2. #{instance} // all elim 1", instance in ['Raa', 'Rxx', 'Ryy'])

  it "allows using a free variable like a name", ->
    testProof("1. ∀xFx // premise\n2. Fy // all elim 1\n3. ∃xFx // exists intro 2", true)
    testProof("1. ∀xFx // premise\n2. Fx // all elim 1\n3. ∀yFy // all intro 2", true)
    testProof("1. ∃xFx // premise\n2. | Fx\n3. | ---\n4. | ∃yFy // exists intro 2\n5. ∃yFy // exists elim 1, 2-4", true)
  it "allows existential elimination when an inner quantifier binds the same variable", ->
    testProof("1. ∃x∃xFx\n2. A\n3. ---\n4. | ∃xFx\n5. | ---\n6. | A // reit 2\n7. A // exists elim 1, 4-6", true)
  it "does not allow a free variable where a name would not be allowed", ->
    testProof("1. Fx // premise\n2. ∀xFx // all intro 1", false)
    testProof("1. ∀xRxx // premise\n2. Rxx // all elim 1\n3. ∀yRyx // all intro 2", false)
    testProof("1. ∃xFx // premise\n2. Gy // premise\n3. | Fy\n4. | ---\n5. | ∃x(Fx and Gx) // exists intro 3\n6. ∃xFx // exists elim 1, 3-5", false)
    testProof("1. ∃xFx // premise\n2. | Fy\n3. | ---\n4. | Fy // reit 2\n5. Fy // exists elim 1, 2-4", false)

  it "rejects variable capture in both directions of instantiation", ->
    testProof("1. ∀x∃yRxy // premise\n2. ∃yRyy // all elim 1", false)
    testProof("1. ∀yRyy // premise\n2. ∃x∀yRxy // exists intro 1", false)
    testProof("1. ∀x∃yRxy // premise\n2. ∃yRay // all elim 1", true)

  it "preserves the chosen variable in quantifier negation in both dialects", ->
    try
      for dialect in ['forallx', 'logicbook']
        dialectManager.set(dialect)
        quantifier = (q) -> if dialect is 'logicbook' then "(#{q})" else q
        premise = "not #{quantifier('all y')} Fy    premise\n"
        testProof(premise + "#{quantifier('exists y')} not Fy    qn 1", true)
        testProof(premise + "#{quantifier('exists x')} not Fy    qn 1", false)
    finally
      setRulesAndParser()

  it "does not allow existential elimination on a quantifier which binds nothing, or with an escaping witness", ->
    try
      for dialect in ['forallx', 'logicbook']
        dialectManager.set(dialect)
        q = if dialect is 'logicbook' then '(∃x)' else '∃x'
        testProof("""
          1 | #{q} Fa
            |---
          2 || Fa
            ||---
          3 || Fa     R 2
          4 | Fa      ∃E 1, 2-3
        """, false)
        testProof("""
          1 | #{q} Fx
            |---
          2 || Fa
            ||---
          3 || Fa     R 2
          4 | Fa      ∃E 1, 2-3
        """, false)
    finally
      setRulesAndParser()

  it "does not crash when an earlier line has no justification", ->
    testProof('''
      1 | Fa
        |---
      2 | Gb
      3 | ∀x Gx     ∀I 2
    ''', false)
