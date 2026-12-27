chai = require('chai')
assert = chai.assert
expect = chai.expect
fol = require '../parser/awFOL'
util = require('../util')
match = require '../match'
normalForm = require('../normal_form')
evaluate = require('../evaluate').evaluate

PROP_P = fol.parse "P"
PROP_Q = fol.parse "Q"
VARIABLE_X = fol.parse("F(x)").termlist[0]
VARIABLE_Y = fol.parse("F(y)").termlist[0]

# True if `expression` or any part of it has the given `type`.
containsType = (expression, type) ->
  finder = (part) -> if part?.type is type then true else undefined
  return util.find(expression, finder) is true


# ----
# Helpers for the exhaustive semantic tests.

CONNECTIVES = ['and', 'or', 'arrow', '↔', 'nand', 'nor']

# `sentences` plus everything you can make from them using one connective.
combine = (sentences) ->
  result = sentences.slice()
  result.push "not (#{s})" for s in sentences
  for connective in CONNECTIVES
    for left in sentences
      for right in sentences
        result.push "(#{left}) #{connective} (#{right})"
  return result

subsets = (list) ->
  return ( (x for x, idx in list when row & (1 << idx)) for row in [0...(1 << list.length)] )

PROPOSITIONAL_WORLDS = [
  {A:true, B:true}, {A:true, B:false}, {A:false, B:true}, {A:false, B:false}
]

# Every interpretation of the one-place predicates F and G and the name a.
MONADIC_WORLDS = []
# Every interpretation of F and the two-place predicate R.
RELATIONAL_WORLDS = []
# (In both cases, on domains with one and with two objects.)
for domain in [[1], [1,2]]
  singles = ([x] for x in domain)
  pairs = []
  for x in domain
    pairs.push([x,y]) for y in domain
  for F in subsets(singles)
    for G in subsets(singles)
      for a in domain
        MONADIC_WORLDS.push {domain, names:{a}, predicates:{F, G}}
    for R in subsets(pairs)
      RELATIONAL_WORLDS.push {domain, names:{}, predicates:{F, R}}

# A string recording whether `expression` is true in each of the `worlds`.
truthValues = (expression, worlds) ->
  return ( (if evaluate(expression, world) then 'T' else 'F') for world in worlds ).join('')

# An independent check that `expression` is some quantifiers followed by a
# conjunction of disjunctions of literals.
isPrenexCNF = (expression) ->
  isLiteral = (e) ->
    e = e.left if e.type is 'not'
    return e.type in ['sentence_letter', 'predicate', 'identity', 'value']
  isClause = (e) ->
    return isClause(e.left) and isClause(e.right) if e.type is 'or'
    return isLiteral e
  isCNF = (e) ->
    return isCNF(e.left) and isCNF(e.right) if e.type is 'and'
    return isClause e
  core = expression
  core = core.left while core.boundVariable?
  return isCNF core

# Check that converting each of the `sentences` to prenex normal form, and then
# simplifying it, yields something with the right form and the same truth value
# in all of the `worlds`.
checkNormalForms = (sentences, worlds) ->
  problems = []
  for sentence in sentences
    expression = fol.parse sentence
    before = util.cloneExpression expression
    expected = truthValues expression, worlds

    pnf = normalForm.prenexNormalForm expression
    pnfString = util.expressionToString pnf
    problems.push "#{sentence} was mutated" unless util.areIdenticalExpressions(expression, before)
    problems.push "#{sentence} is not in PNF: #{pnfString}" unless isPrenexCNF(pnf)
    problems.push "#{sentence} is not equivalent to its PNF: #{pnfString}" unless truthValues(pnf, worlds) is expected

    simplified = normalForm.convertToPNFsimplifyAndSort pnf
    simplifiedString = util.expressionToString simplified
    problems.push "#{sentence} when simplified is not in PNF: #{simplifiedString}" unless isPrenexCNF(simplified)
    problems.push "#{sentence} is not equivalent to its simplification: #{simplifiedString}" unless truthValues(simplified, worlds) is expected
  expect(problems).to.deep.equal([])

# Check that no two `sentences` which differ in truth value in any of the `worlds`
# are said to be equivalent.  (The converse need not hold: `areExpressionsEquivalent`
# only aims to ignore some differences.)
checkEquivalenceIsSound = (sentences, worlds) ->
  problems = []
  numEquivalent = 0
  items = ( {sentence:s, expression:fol.parse(s), values:truthValues(fol.parse(s), worlds)} for s in sentences )
  for left in items
    for right in items when normalForm.areExpressionsEquivalent(left.expression, right.expression)
      numEquivalent += 1
      problems.push "#{left.sentence} and #{right.sentence}" unless left.values is right.values
  expect(problems).to.deep.equal([])
  # Test the test: every sentence is at least equivalent to itself.
  expect(numEquivalent).to.be.at.least(sentences.length)


describe "normalForm", ->
  
  
  describe "isPNF", ->
    it "can tell you something isn't in PNF (quantifier scope wrong)", ->
      expression = fol.parse 'F(a) and exists(x) G(x)'
      expect( normalForm.isPNF(expression) ).to.be.false
    it "can tell you something isn't in PNF (disjunction outside conjunction)", ->
      expression = fol.parse 'A and (B or (A and B))'
      expect( normalForm.isPNF(expression) ).to.be.false
    it "can tell you something is in PNF", ->
      expression = fol.parse 'exists x all y ( (F(x) or G(x) ) and (F(y) or G(y)) )'
      expect( normalForm.isPNF(expression) ).to.be.true
      

  describe "prenexNormalForm", ->
    it "gets rid of arrow", ->
      expression = fol.parse 'A arrow (B arrow C)'
      expect(containsType expression, 'arrow').to.be.true  # Test the test.
      result = normalForm.prenexNormalForm expression
      #console.log "#{util.expressionToString result}"
      expect(containsType result, 'arrow').to.be.false

    it "gets rid of double arrow", ->
      expression = fol.parse '(A ↔ B) ↔ (B and (A ↔ C))'
      expect(containsType expression, 'double_arrow').to.be.true  # Test the test.
      result = normalForm.prenexNormalForm expression
      expect(containsType result, 'double_arrow').to.be.false

    it "sorts out conjunction, negation and disjunction", ->
      expression = fol.parse 'not (not ((A and not B) or not (C or (D and not E))))'
      result = normalForm.prenexNormalForm expression
      # If it is in PNF then we should have conjunctions of disjunctions of atomic sentences.
      conjuncts = normalForm.listJuncts result, 'and'
      nestedDisjuncts = ( normalForm.listJuncts(junct, 'or') for junct in conjuncts)
      for someDisjuncts in nestedDisjuncts
        for disjunct in someDisjuncts
          if disjunct.type isnt 'not'
            expect(disjunct.type).to.equal('sentence_letter')

    it "puts existential quantifiers outwards of conjuncts", ->
      expression = fol.parse '(exists x F(x)) and (exists x G(x))'
      result = normalForm.prenexNormalForm expression
      #console.log "result = #{util.expressionToString result}"
      expectedMatch = fol.parse 'exists τ1 exists τ2 (F(τ2) and G(τ1))'
      test = match.find result, expectedMatch
      expect(test).not.to.be.false
    
    it "deals with an example from wikipedia", ->
      expression = fol.parse 'all x ((exists y F(y)) or ((exists z G(z)) arrow H(x)))'
      result = normalForm.prenexNormalForm expression
      # console.log "result = #{util.expressionToString result}"
      test = normalForm.isPNF result
      expect(test).to.be.true
      
  describe 'renameVariables', ->
    it "should rename the variables in a single quantifier phrase properly", ->
      expression = fol.parse 'exists(x) F(x)'
      normalForm.renameVariables expression
      #console.log "expression #{JSON.stringify expression,null,4}"
      expect(expression.boundVariable.name).to.equal('x1')
      expect(expression.left.termlist[0].name).to.equal('x1')
      
    it "should rename the variables in a multiple quantifier phrase properly", ->
      expression = fol.parse 'exists(x) all(y) some(z) R(y,a,x,z)'
      normalForm.renameVariables expression
      quantifier1 = expression
      quantifier2 = quantifier1.left
      quantifier3 = quantifier2.left
      predicate =  quantifier3.left
      terms = predicate.termlist
      expect(quantifier1.boundVariable.name).to.equal('x1')
      expect(quantifier2.boundVariable.name).to.equal('x2')
      expect(quantifier3.boundVariable.name).to.equal('x3')
      expect(terms[0].name).to.equal(quantifier2.boundVariable.name)
      expect(terms[1].name).to.equal('a') #i.e. was not renamed
      expect(terms[2].name).to.equal(quantifier1.boundVariable.name)
      expect(terms[3].name).to.equal(quantifier3.boundVariable.name)
      
    it "renames the variables in a tricky quantifier phrase properly", ->
      expression = fol.parse 'exists(x) (F(x) and all(x) G(x))'
      normalForm.renameVariables expression
      quantifier1 = expression
      quantifier2 = expression.left.right
      predicate1 = quantifier1.left.left
      predicate2 = quantifier2.left
      # Note: this test is a bit fragile because it depends on the particular 
      # renaming strategy used.
      console.log util.expressionToString(expression)
      expect(quantifier1.boundVariable.name).to.equal('x1')
      expect(quantifier2.boundVariable.name).to.equal('x2')
      expect(predicate1.termlist[0].name).to.equal(quantifier1.boundVariable.name)
      expect(predicate2.termlist[0].name).to.equal(quantifier2.boundVariable.name)
      
    it "should rename the variables in expressions involving identity", ->
      expression = fol.parse 'exists(x) x=a'
      normalForm.renameVariables expression
      expect(expression.left.termlist[0].name).to.equal('x1')
    
    it "does not repeat a variable name", ->
      expression = fol.parse '(exists x F(x)) and (exists x G(x))'
      normalForm.renameVariables expression
      quantifier1 = expression.left
      quantifier2 = expression.right
      predicate1 = quantifier1.left
      predicate2 = quantifier2.left
      expect(quantifier1.boundVariable.name).to.equal('x1')
      expect(quantifier2.boundVariable.name).to.equal('x2')
      
    it "should create patterns if newVariableBaseName is a term metavariable symbol", ->
      expression = fol.parse '(exists x F(x)) and (exists x G(x))'
      normalForm.renameVariables expression, 'τ'
      pattern = expression
      expression2 = fol.parse '(exists y F(y)) and (exists x1 G(x1))'
      theMatch = match.find expression2, pattern
      expect(theMatch).not.to.be.false

    it "is fine with expressions that already contain names like `x1`", ->
      expression = fol.parse '(exists x2 F(x2)) and (exists x1 G(x1))'
      normalForm.renameVariables expression
      quantifier1 = expression.left
      quantifier2 = expression.right
      predicate1 = quantifier1.left
      predicate2 = quantifier2.left
      expect(quantifier1.boundVariable.name).to.equal('x1')
      expect(quantifier2.boundVariable.name).to.equal('x2')
      expect(predicate1.termlist[0].name).to.equal(quantifier1.boundVariable.name)
      expect(predicate2.termlist[0].name).to.equal(quantifier2.boundVariable.name)
  
  
    it "leaves the outer variable alone when an inner quantifier binds the same name", ->
      expression = fol.parse 'exists x ((all x G(x)) and F(x))'
      result = normalForm.renameVariables expression
      expect(util.areIdenticalExpressions(result, fol.parse('exists x1 ((all x2 G(x2)) and F(x1))'))).to.be.true
    it "does not rename free variables, or capture them", ->
      expression = fol.parse '(exists x F(x)) and R(x,x1)'
      result = normalForm.renameVariables expression
      expect(util.areIdenticalExpressions(result, fol.parse('(exists x2 F(x2)) and R(x,x1)'))).to.be.true

  describe "listJuncts", ->
    it "should get the juncts right in 'P and (Q and (R or (P1 and P2)))'", ->
      result = normalForm.listJuncts fol.parse('P and (Q and (R or (P1 and P2)))'), 'and'
      # console.log "result #{JSON.stringify (util.expressionToString(e) for e in result)}"
      # console.log "result.length #{result.length}"
      expectedResult = [PROP_P, PROP_Q, fol.parse('(R or (P1 and P2))')]
      expect(result.length).to.equal(3)
      for expression, i in result
        expect( util.areIdenticalExpressions(result[i],expectedResult[i]) ).to.be.true
    
    it "should get the juncts right in '(F(x) or not F(y)) or P'", ->
      result = normalForm.listJuncts fol.parse('(F(x) or not F(y)) or P'), 'or'
      expect(result.length).to.equal(3)
      expect( result[1].type).to.equal('not')
    
    it "should get the juncts right when there aren't any", ->
      result = normalForm.listJuncts fol.parse('(F(x) or not F(y)) or P'), 'and'
      expect(result.length).to.equal(1)


  describe "listQuants", ->
    it "should identify the variables in 'all x all y F(x,y)'", ->
      expression = fol.parse('all x all y F(x,y)')
      result = normalForm.listQuants expression, 'universal_quantifier'
      expect(result.boundVariables.length).to.equal(2)
      if util.areIdenticalExpressions(result.boundVariables[0], VARIABLE_Y)
        expect( util.areIdenticalExpressions(result.boundVariables[1], VARIABLE_X)).to.be.true
      else
        expect( util.areIdenticalExpressions(result.boundVariables[0], VARIABLE_X)).to.be.true
        expect( util.areIdenticalExpressions(result.boundVariables[1], VARIABLE_Y)).to.be.true
        
    it "should identify the quantified expressions in 'all x all y F(x,y)'", ->
      expression = fol.parse('all x all y F(x,y)')
      result = normalForm.listQuants expression, 'universal_quantifier'
      expect(result.quantifiedExpression.type).to.equal('predicate')
      expect(result.quantifiedExpression.name).to.equal('F')
      
    it "should identify the variables in 'exists x exists y all z (F(x,y,z) and P)'", ->
      expression = fol.parse 'exists x exists y all z (F(x,y,z) and P)'
      result = normalForm.listQuants expression, 'existential_quantifier'
      expect(result.boundVariables.length).to.equal(2)
      if util.areIdenticalExpressions(result.boundVariables[0], VARIABLE_Y)
        expect( util.areIdenticalExpressions(result.boundVariables[1], VARIABLE_X)).to.be.true
      else
        expect( util.areIdenticalExpressions(result.boundVariables[0], VARIABLE_X)).to.be.true
        expect( util.areIdenticalExpressions(result.boundVariables[1], VARIABLE_Y)).to.be.true

    it "should identify the quantified expression in 'exists x exists y all z (F(x,y,z) and P)'", ->
      expression = fol.parse 'exists x exists y all z (F(x,y,z) and P)'
      result = normalForm.listQuants expression, 'existential_quantifier'
      expect(result.quantifiedExpression.type).to.equal('universal_quantifier')
      expect(result.quantifiedExpression.boundVariable.name).to.equal('z')


  describe "rebuildExpression", ->
    it "should rebuild a conjunction", ->
      juncts = [ fol.parse 'A'
                  fol.parse 'B'
                  fol.parse 'C'
                ]
      result = normalForm.rebuildExpression juncts, 'and'
      expectedResult = fol.parse "A and (B and C)"
      # console.log "result #{util.expressionToString result}"
      # console.log "result #{JSON.stringify util.delExtraneousProperties(result),null,4}"
      expect( util.areIdenticalExpressions(result, expectedResult) ).to.be.true

    it "should rebuild a disjunction", ->
      juncts = [ fol.parse 'A'
                  fol.parse 'B'
                  fol.parse 'C'
                ]
      result = normalForm.rebuildExpression juncts, 'or'
      expectedResult = fol.parse "A or (B or C)"
      console.log "result #{util.expressionToString result}"
      expect( util.areIdenticalExpressions(result, expectedResult) ).to.be.true

  describe "sortPNFExpression", ->
    it "should re-order a simple expression", ->
      expression = fol.parse '(B or C) and (C or A)'
      result = normalForm.sortPNFExpression expression
      expectedResult = fol.parse '(A or C) and (B or C)'
      # console.log "sorted expression : #{util.expressionToString result } "
      expect( util.areIdenticalExpressions(result, expectedResult) ).to.be.true
      
    it "should re-order an expression involving quantifiers", ->
      expression = fol.parse 'exists x all y ( P and (x=y or R(x,y) ) )'
      result = normalForm.sortPNFExpression expression
      expectedResult = fol.parse 'exists x all y ( P and (R(x,y) or x=y))'
      # console.log "sorted expression : #{util.expressionToString result } "
      expect( util.areIdenticalExpressions(result, expectedResult) ).to.be.true
      
    it "should order some more complex expressions of uniqueness", ->
      theF = [ 
        fol.parse 'exists x (F(x) and all y (F(y) arrow x=y))'
        fol.parse 'exists x (all y (F(y) arrow x=y) and F(x))'
        fol.parse 'exists x all y (F(y) ↔ x=y)'
        fol.parse 'exists x all y (x=y ↔ F(y))'
      ]
      pnf = ( normalForm.prenexNormalForm(e) for e in theF )
      pnf = ( normalForm.sortPNFExpression(e) for e in pnf )
      # for e in pnf
      #   console.log "the F : #{util.expressionToString e} "
      expect( util.areIdenticalExpressions(pnf[0], pnf[1]) ).to.be.true
      expect( util.areIdenticalExpressions(pnf[2], pnf[3]) ).to.be.true
      #expect( util.areIdenticalExpressions(pnf[4], pnf[5]) ).to.be.true
      

  describe "arePrefixedQuantifiersEquivalent", ->
    it "should match when the quantifiers are identical", ->
      left = fol.parse "all x all y P"
      right = fol.parse "all x all y (Q and R)"
      expect( normalForm.arePrefixedQuantifiersEquivalent(left, right) ).to.be.true
      
    it "should match when universal quantifiers are different", ->
      left = fol.parse "all y all x P"
      right = fol.parse "all x all y (Q and R)"
      expect( normalForm.arePrefixedQuantifiersEquivalent(left, right) ).to.be.true
      
    it "should still work when left expression is just the quantifiers", ->
      left = fol.parse "all y all x P"
      left = normalForm.getPrefixedQuantifiers left
      right = fol.parse "all x all y (Q and R)"
      expect( normalForm.arePrefixedQuantifiersEquivalent(left, right) ).to.be.true

    it "should still work when right expression is just the quantifiers", ->
      left = fol.parse "all y all x P"
      right = fol.parse "all x  (Q and R)"
      right = normalForm.getPrefixedQuantifiers right
      expect( normalForm.arePrefixedQuantifiersEquivalent(left, right) ).to.be.false

    it "should match when multiple types of quantifiers are different", ->
      left = fol.parse "all y all x exists z1 exists z2 all z3 P"
      right = fol.parse "all x all y exists z2 exists z1 all z3 (Q and R)"
      expect( normalForm.arePrefixedQuantifiersEquivalent(left, right) ).to.be.true
    
    it "should not match when variables are different", ->
      left = fol.parse "all x all y P"
      right = fol.parse "all x all z4 (Q and R)"
      expect( normalForm.arePrefixedQuantifiersEquivalent(left, right) ).to.be.false
      
    it "should not match when variables are different (version 2)", ->
      left = fol.parse "all x all z P"
      right = fol.parse "all y all z (Q and R)"
      expect( normalForm.arePrefixedQuantifiersEquivalent(left, right) ).to.be.false
      
    it "should not match when number of quantifiers is different", ->
      left = fol.parse "all x all y P"
      right = fol.parse "all x all y all z (Q and R)"
      expect( normalForm.arePrefixedQuantifiersEquivalent(left, right) ).to.be.false

    it "should not match when order of quantifiers is different", ->
      left = fol.parse "all x exists y P"
      right = fol.parse "exists y all x (Q and R)"
      expect( normalForm.arePrefixedQuantifiersEquivalent(left, right) ).to.be.false

    it "should not match when order of quantifiers is different (version 2)", ->
      left = fol.parse "all x exists y P"
      right = fol.parse "exists x all y (Q and R)"
      expect( normalForm.arePrefixedQuantifiersEquivalent(left, right) ).to.be.false
      
    
  describe "arePNFExpressionsEquivalent", ->
    it "does not confuse a free variable with a generated bound name", ->
      open = fol.parse "all x R(x,x1)"
      closed = fol.parse "all y R(y,y)"
      renamed = fol.parse "all z R(z,x1)"
      expect(normalForm.areExpressionsEquivalent(open, closed)).to.be.false
      expect(normalForm.areExpressionsEquivalent(closed, open)).to.be.false
      expect(normalForm.areExpressionsEquivalent(open, renamed)).to.be.true

    it "should say true and true are equivalent", ->
      e1 = fol.parse 'true'
      e2 = fol.parse 'true'
      expect( normalForm.areExpressionsEquivalent(e1, e2) ).to.be.true

    it "should say A and A are equivalent", ->
      e1 = fol.parse 'A'
      e2 = fol.parse 'A'
      expect( normalForm.areExpressionsEquivalent(e1, e2) ).to.be.true
      
    it "should cope when a quantifier doesn't bind any variables", ->
      e1 = fol.parse 'exists x A'
      e2 = fol.parse 'exists x A'
      expect( normalForm.areExpressionsEquivalent(e1, e2) ).to.be.true
    
    it "should be ok with all x all y Loves(x,y) things", ->
      expressions = [
        fol.parse 'all x all y Loves(x,y)'
        fol.parse 'all x all y Loves(y,x)'
        fol.parse 'all y all x Loves(x,y)'
        fol.parse 'all y all x Loves(y,x)'
      ]
      for e1 in expressions
        for e2 in expressions when e2 isnt e1
          expect( normalForm.arePNFExpressionsEquivalent(e1, e2) ).to.be.true

    it "should be fine with identities containing names occurring in different orders", ->
      e1 = fol.parse "a=b and x=d and x=y"
      e2 = fol.parse "b=a and d=x and y=x"
      expect( normalForm.arePNFExpressionsEquivalent(e1, e2) ).to.be.true

    it "should be fine with sentence letters occurring in different orders", ->
      e1 = fol.parse "A and B and C"
      e2 = fol.parse "C and A and B"
      expect( normalForm.arePNFExpressionsEquivalent(e1, e2) ).to.be.true

    it "should be fine with sentence letters being repeated", ->
      e1 = fol.parse "A and (A or A)"
      e2 = fol.parse "A"
      expect( normalForm.arePNFExpressionsEquivalent(e1, e2) ).to.be.true

    it "should realise quantifier order matters in exists x all y Loves(x,y)", ->
      e1 = fol.parse 'exists x all y Loves(x,y)'
      e2 = fol.parse 'all y exists x Loves(x,y)'
      expect( normalForm.arePNFExpressionsEquivalent(e1, e2) ).to.be.false
    
    it "should realise the order of variables matters in exists x all y Loves(x,y)", ->
      e1 = fol.parse 'exists x all y Loves(x,y)'
      e2 = fol.parse 'exists x all y Loves(y,x)'
      expect( normalForm.arePNFExpressionsEquivalent(e1, e2) ).to.be.false

    it "should cope with reversals of identity (version 1a)", ->
      # This was failing because there are multiple possible matches for the core expressions.
      # Solved by sorting identity expressions according to the order in which variables 
      # appear in the quantifiers.
      e1 = fol.parse 'exists x all y x=y'
      e2 = fol.parse 'exists x all y y=x'
      expect( normalForm.arePNFExpressionsEquivalent(e1, e2) ).to.be.true
      
    it "should cope with reversals of identity (version 1b)", ->
      # This matters because it shows the problem posed by 1a
      # can't be solved by sorting relative to
      # variable names.
      e1 = fol.parse 'exists y all x x=y'
      e2 = fol.parse 'exists x all y x=y'
      expect( normalForm.arePNFExpressionsEquivalent(e1, e2) ).to.be.true
      
    it "should cope with reversals of identity (version 1c)", ->
      # This is fine (by contrast with version 1a) because the order of the quantifiers doesn't matter.
      e1 = fol.parse 'exists x exists y x=y'
      e2 = fol.parse 'exists x exists y y=x'
      expect( normalForm.arePNFExpressionsEquivalent(e1, e2) ).to.be.true
    
    it "should cope with reversals of identity (version 2a)", ->
      e1 = fol.parse "exists x (a=x)"
      e2 = fol.parse "exists x (x=a)"
      expect( normalForm.arePNFExpressionsEquivalent(e1, e2) ).to.be.true
      
    it "should cope with reversals of identity (version 2b)", ->
      e1 = fol.parse "exists x exists y (a=x and b=y)"
      e2 = fol.parse "exists y exists x (y=b and x=a)"
      expect( normalForm.arePNFExpressionsEquivalent(e1, e2) ).to.be.true
    
    it "should detect differences with identity", ->
      e1 = fol.parse 'exists x all y x=y'
      e2 = fol.parse 'exists x all y x=x'
      expect( normalForm.arePNFExpressionsEquivalent(e1, e2) ).to.be.false

    it "should be fine with additional redundant clauses", ->
      e1 = fol.parse 'exists x F(x)'
      e2 = fol.parse 'exists x F(x) and y=y'
      expect( normalForm.areExpressionsEquivalent(e1, e2) ).to.be.true
      
    it "should equate tautologies", ->
      e1 = fol.parse 'exists x (F(x) or not F(x))'
      e2 = fol.parse 'exists x (G(x) or not G(x))'
      expect( normalForm.areExpressionsEquivalent(e1, e2) ).to.be.true
      
    it "should equate contradictions", ->
      e1 = fol.parse 'exists x (F(x) and not F(x))'
      e2 = fol.parse 'exists x (G(x) and not G(x))'
      expect( normalForm.areExpressionsEquivalent(e1, e2) ).to.be.true
      
    it "should equate contradictions even with multiple quantifiers", ->
      e1 = fol.parse 'exists x (F(x) and not F(x))'
      e2 = fol.parse 'exists x exists y (G(x,y) and not G(x,y))'
      expect( normalForm.areExpressionsEquivalent(e1, e2) ).to.be.true

    it "should equate tautologies even with multiple quantifiers", ->
      e1 = fol.parse 'exists x (F(x) or not F(x))'
      e2 = fol.parse 'exists x exists y (G(x,y) or not G(x,y))'
      expect( normalForm.areExpressionsEquivalent(e1, e2) ).to.be.true

    it "should identify alternatively ordered expressions of uniqueness", ->
      # Note: it won't identify all of these as equivalent, just 0,1 and 2,3 and 4,5
      theF = [  [ fol.parse 'exists x (F(x) and all y (F(y) arrow x=y))'
                  fol.parse 'exists x (F(x) and all y (F(y) arrow y=x))'
                ]
                [ # Reverse conjuncts.
                  fol.parse 'exists x (F(x) and all y (F(y) arrow x=y))'
                  fol.parse 'exists x (all y (F(y) arrow x=y) and F(x))'
                ]
                [ # Reverse conjuncts and identity expression.
                  fol.parse 'exists x (F(x) and all y (F(y) arrow x=y))'
                  fol.parse 'exists x (all y (F(y) arrow y=x) and F(x))'
                ]
                [ # Reverse constituents.
                  fol.parse 'exists x all y (F(y) ↔ x=y)'
                  fol.parse 'exists x all y (x=y ↔ F(y))'
                ]
                [ # Reverse identity expression.
                  fol.parse 'exists x all y (F(y) ↔ x=y)'
                  fol.parse 'exists x all y (F(y) ↔ y=x)'
                ]
                [ # Reverse consitutents and identity expression.
                  fol.parse 'exists x all y (F(y) ↔ x=y)'
                  fol.parse 'exists x all y (y=x ↔ F(y))'
                ]
                [ fol.parse 'exists x F(x) and exists x all y ( F(y) arrow x=y )'
                  fol.parse 'exists x all y ( F(y) arrow x=y ) and exists x F(x)'
                ]
                [ fol.parse 'exists x F(x) and exists x all y ( F(y) arrow x=y )'
                  fol.parse 'exists x all y ( F(y) arrow y=x ) and exists x F(x)'
                ]
      ]
      pnf = ( (normalForm.prenexNormalForm(e) for e in pair) for pair in theF )
      pnf = ( (normalForm.sortPNFExpression(e) for e in pair) for pair in pnf )
      for pair in pnf
        expect( normalForm.arePNFExpressionsEquivalent(pair[0], pair[1]) ).to.be.true
  
  
  describe "_getVariableOrder", ->
    it "should order single variable expressions", ->
      e = fol.parse "all y all x F(x)"
      result = normalForm._getVariableOrder e
      expect(result).to.deep.equal(['x','y'])

    it "should respect differences in quantifier type", ->
      e = fol.parse "all y exists x A"
      result = normalForm._getVariableOrder e
      expect(result).to.deep.equal(['y','x'])

    it "should cope with multiple mixed quantifiers", ->
      e = fol.parse "all z all x exists y2 exists z2 exists y1 A"
      result = normalForm._getVariableOrder e
      expect(result).to.deep.equal(['x','z','y1','y2','z2'])


  describe "sortIdentityStatements", ->
    it "should sort expressions containing identities with names", ->
      e = fol.parse "A and (b=a)"
      result = normalForm.sortIdentityStatements(e)
      expectedResult = fol.parse "A and (a=b)"
      expect( util.areIdenticalExpressions(e, expectedResult) ).to.be.true

    it "should sort expressions containing identities with variables and", ->
      e = fol.parse "x=a"
      result = normalForm.sortIdentityStatements(e)
      expectedResult = fol.parse "a=x"
      expect( util.areIdenticalExpressions(e, expectedResult) ).to.be.true
      

    it "should sort expressions containing identities according to quantifier order", ->
      e = fol.parse "exists y all x ( x=y and Loves(x,y) )"
      result = normalForm.sortIdentityStatements(e)
      expectedResult = fol.parse "exists y all x ( y=x and Loves(x,y) )"
      expect( util.areIdenticalExpressions(result, expectedResult) ).to.be.true
      
    it "should sort expressions containing identities according to quantifier order (version 2)", ->
      e = fol.parse "exists y exists x x=y"
      result = normalForm.sortIdentityStatements(e)
      expectedResult = fol.parse "exists y exists x x=y"
      expect( util.areIdenticalExpressions(result, expectedResult) ).to.be.true

      
  describe "eliminateRedundancyInPNF", ->    
    it "should not alter the truth table of propositional sentences", ->
      # All conjunctions of two clauses, where a clause is a literal or a
      # disjunction of two literals (ignoring the order of the literals).
      literals = ['A', 'B', 'not A', 'not B', 'true', 'false']
      clauses = literals.slice()
      for left, idx in literals
        clauses.push("(#{left} or #{right})") for right in literals[idx..]
      problems = []
      for left in clauses
        for right in clauses
          expression = fol.parse "#{left} and #{right}"
          result = normalForm.eliminateRedundancyInPNF expression
          unless truthValues(result, PROPOSITIONAL_WORLDS) is truthValues(expression, PROPOSITIONAL_WORLDS)
            problems.push "#{left} and #{right} became #{util.expressionToString result}"
      expect(problems).to.deep.equal([])
    .timeout(60000)

    it "should transform A or (not a=a or not A)", ->
      e = fol.parse "A or (not a=a or not A)"
      result = normalForm.eliminateRedundancyInPNF(e)
      expectedResult = fol.parse "true"
      expect( util.areIdenticalExpressions(result, expectedResult) ).to.be.true
  
    it "should remove identities like y=y", ->
      e = fol.parse "∃x( F(x) and y = y )"
      result = normalForm.eliminateRedundancyInPNF(e)
      expectedResult = fol.parse "∃x F(x)"
      test = util.areIdenticalExpressions(result, expectedResult)
      if not test
        console.log "test expression = #{util.expressionToString e}"
        console.log "actual result = #{util.expressionToString result}"
        console.log "expected result = #{util.expressionToString expectedResult}"
      expect( test ).to.be.true

  
  describe "isVariableFree", ->
    it "should report that x is free", ->
      e = fol.parse "R(x,y)"
      expect( normalForm.isVariableFree('x',e) ).to.be.true
    it "should report that x is free when there's a quantifier", ->
      e = fol.parse "all y R(x,y)"
      expect( normalForm.isVariableFree('x',e) ).to.be.true
    it "should report that x is free when there's a quantifier but x isn't in its scope", ->
      e = fol.parse "all y R(x,y) and exists x F(x)"
      expect( normalForm.isVariableFree('x',e) ).to.be.true
    it "should report that x is not free when it doesn't appear", ->
      e = fol.parse "R(z,y)"
      expect( normalForm.isVariableFree('x',e) ).to.be.false
    it "should report that x is not free when it is bound", ->
      e = fol.parse "all x R(x,y)"
      expect( normalForm.isVariableFree('x',e) ).to.be.false
    it "should report that x is not free in 'exists x all y F(x)'", ->
      e = fol.parse "exists x all y F(x)"
      expect( normalForm.isVariableFree('x',e) ).to.be.false
  
  
  describe "quantifiers which bind metavariables", ->
    it "are not removed as if they bound nothing", ->
      e = fol.parse 'all τ F(τ)'
      expect(normalForm.isVariableFree('τ', e.left)).to.be.true
      expect(util.areIdenticalExpressions(normalForm.convertToPNFsimplifyAndSort(e), e)).to.be.true
      expect(normalForm.areExpressionsEquivalent(e, fol.parse('exists τ F(τ)'))).to.be.false
    it "(a name is not a free variable)", ->
      expect(normalForm.isVariableFree('a', fol.parse('F(a)'))).to.be.false

  describe "removeQuantifiersThatBindNothing", ->
    it "should remove a single quantifier", ->
      e = fol.parse "exists x A"
      result = normalForm.removeQuantifiersThatBindNothing e
      expectedResult = fol.parse 'A'
      expect( util.areIdenticalExpressions(result, expectedResult) ).to.be.true
    
    it "should remove an inner quantifier", ->
      e = fol.parse "exists x all y F(x)"
      result = normalForm.removeQuantifiersThatBindNothing e
      expectedResult = fol.parse 'exists x F(x)'
      util.delExtraneousProperties(result)
      util.delExtraneousProperties(expectedResult)
      # console.log "result = #{JSON.stringify result,null,4}"
      # console.log "result = #{util.expressionToString result}"
      expect(result).to.deep.equal(expectedResult)

    it "should remove an outer quantifier", ->
      e = fol.parse "exists x all y F(y)"
      result = normalForm.removeQuantifiersThatBindNothing e
      expectedResult = fol.parse 'all y F(y)'
      util.delExtraneousProperties(result)
      util.delExtraneousProperties(expectedResult)
      expect(result).to.deep.equal(expectedResult)

    it "should remove a middle quantifier", ->
      e = fol.parse "exists x exists y all z R(x,z)"
      result = normalForm.removeQuantifiersThatBindNothing e
      expectedResult = fol.parse 'exists x all z R(x,z)'
      util.delExtraneousProperties(result)
      util.delExtraneousProperties(expectedResult)
      expect(result).to.deep.equal(expectedResult)

    it "should remove multiple quantifiers", ->
      e = fol.parse "exists x exists y all z F(x)"
      result = normalForm.removeQuantifiersThatBindNothing e
      expectedResult = fol.parse 'exists x F(x)'
      util.delExtraneousProperties(result)
      util.delExtraneousProperties(expectedResult)
      expect(result).to.deep.equal(expectedResult)

    it "does not modify its parameter in place when the quantifier to be removed is at the root", ->
      e = fol.parse "exists x A"
      result = normalForm.removeQuantifiersThatBindNothing e
      expect( util.areIdenticalExpressions(e, result) ).to.be.false

    it "modifies expressions in place when removing an inner quantifier", ->
      e = fol.parse "B and (exists x A)"
      result = normalForm.removeQuantifiersThatBindNothing e
      util.delExtraneousProperties e
      util.delExtraneousProperties result
      expect( util.areIdenticalExpressions(e, result) ).to.be.false
  
  describe "semantics (exhaustive tests)", ->
    @timeout 60000

    describe "normal forms of propositional sentences have the same truth table", ->
      # Every sentence with letters A and B and at most one connective.
      depthOne = combine ['A', 'B']

      it "(no connectives, or one)", ->
        expect(depthOne.length).to.equal(28)
        checkNormalForms depthOne, PROPOSITIONAL_WORLDS
      it "(negations)", ->
        checkNormalForms ("not (#{s})" for s in depthOne), PROPOSITIONAL_WORLDS

      # For nested connectives, leave out components like `A and A`, and
      # `B and A` given `A and B`.  (With them, these tests take several times longer.)
      components = [
        'A', 'B', 'not A', 'not B'
        'A and B', 'A or B', 'A arrow B', 'B arrow A', 'A ↔ B'
      ]
      for connective in CONNECTIVES
        do (connective) ->
          it "(main connective #{connective})", ->
            sentences = []
            for left in components
              sentences.push("(#{left}) #{connective} (#{right})") for right in components
            expect(sentences.length).to.equal(81)
            checkNormalForms sentences, PROPOSITIONAL_WORLDS

    describe "normal forms of quantified sentences are true in the same worlds", ->
      # We check every interpretation on domains with one or two objects.
      # This will catch most mistakes but, unlike a truth table, isn't proof of equivalence.
      QUANTIFIERS = ['exists', 'all']

      it "(one quantifier)", ->
        sentences = []
        for body in combine(['F(x)', 'G(x)', 'x=a'])
          sentences.push("#{quantifier} x (#{body})") for quantifier in QUANTIFIERS
        checkNormalForms sentences, MONADIC_WORLDS

      it "(quantified sentences joined by a connective, binding the same variable)", ->
        sentences = combine ['exists x F(x)', 'all x F(x)', 'all x G(x)', 'F(a)']
        checkNormalForms sentences, MONADIC_WORLDS

      it "(two quantifiers at the front)", ->
        sentences = []
        for body in combine(['R(x,y)', 'F(x)']).concat(combine(['R(y,x)', 'x=y']))
          for first in QUANTIFIERS
            sentences.push("#{first} x #{second} y (#{body})") for second in QUANTIFIERS
        checkNormalForms sentences, RELATIONAL_WORLDS

      it "(a quantifier inside the scope of another)", ->
        sentences = []
        for first in QUANTIFIERS
          for second in QUANTIFIERS
            for connective in CONNECTIVES
              sentences.push "#{first} x (F(x) #{connective} (#{second} y R(x,y)))"
              sentences.push "#{first} x ((#{second} y R(x,y)) #{connective} F(x))"
        checkNormalForms sentences, RELATIONAL_WORLDS

      it "(an inner quantifier which binds the same variable as the outer one)", ->
        # (It matters which comes first: the outer variable may occur again after the 
        # scope of the inner quantifier has ended.)
        sentences = []
        for first in QUANTIFIERS
          for second in QUANTIFIERS
            for connective in CONNECTIVES
              sentences.push "#{first} x (F(x) #{connective} (#{second} x G(x)))"
              sentences.push "#{first} x ((#{second} x G(x)) #{connective} F(x))"
        checkNormalForms sentences, MONADIC_WORLDS

    describe "`areExpressionsEquivalent` never equates sentences which differ in truth value", ->
      it "(propositional sentences)", ->
        checkEquivalenceIsSound combine(['A', 'B']), PROPOSITIONAL_WORLDS
      it "(sentences with two quantifiers)", ->
        sentences = []
        for first in ['exists', 'all']
          for second in ['exists', 'all']
            for body in ['R(x,y)', 'R(y,x)', 'x=y', 'F(x)', 'F(y)']
              sentences.push "#{first} x #{second} y #{body}"
        checkEquivalenceIsSound sentences, RELATIONAL_WORLDS

    it "`isPNF` recognises the results of `prenexNormalForm`", ->
      sentences = combine(['A', 'B', 'true']).concat combine(['exists x F(x)', 'all x x=a'])
      problems = []
      for sentence in sentences
        pnf = normalForm.prenexNormalForm fol.parse(sentence)
        problems.push "#{sentence}: #{util.expressionToString pnf}" unless normalForm.isPNF(pnf)
      expect(problems).to.deep.equal([])

  describe "misc", ->
    it "I just want to see this", ->
      theF = [ 
        fol.parse 'exists x (F(x) and all y (F(y) arrow x=y))'
        fol.parse 'exists x all y (F(y) ↔ x=y)'
        fol.parse 'exists x F(x) and exists x all y ( F(y) arrow x=y )'
      ]
      pnf = ( normalForm.prenexNormalForm(e) for e in theF )
      for e in pnf
        normalForm.sortPNFExpression(e)
        normalForm.sortIdentityStatements(e)
        e = normalForm.eliminateRedundancyInPNF(e)
        console.log "the F : #{util.expressionToString e} "
      # throw "E"

  describe "", ->
    it "can compare quantifier expressions", ->
      b = fol.parse "∃x ( (Survivor(x) ∧ ∀y (Survivor(y) → x = y ) ) ∧ Female(x) )"
      a = fol.parse "∃x ( (Survivor(x) ∧ Female(x) ) ∧ ∀y (Survivor(y) → y = x ) )"
      res = normalForm.areExpressionsEquivalent(a,b)
      expect(res).to.be.true
      