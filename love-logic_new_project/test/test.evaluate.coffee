chai = require('chai')
assert = chai.assert
expect = chai.expect
evaluate = require('../evaluate').evaluate

describe 'evaluate.evaluate', ->
  it 'should evaluate "true"', ->
    res = evaluate("true", {})
    assert.equal res, true

  it 'should evaluate "false"', ->
    res = evaluate("false", {})
    assert.equal res, false

  it 'should evaluate "true & false"', ->
    res = evaluate("true & false", {})
    assert.equal res, false

  it 'should evaluate "true or false"', ->
    res = evaluate("true or false", {})
    assert.equal res, true

  it 'should evaluate "not false"', ->
    res = evaluate("not false", {})
    assert.equal res, true

  it 'should evaluate "not (true or false)"', ->
    res = evaluate("not (true or false)", {})
    assert.equal res, false

  it 'should evaluate "true arrow false"', ->
    res = evaluate("true arrow false", {})
    assert.equal res, false

  it 'should evaluate "true ↔ false"', ->
    res = evaluate("true ↔ false", {})
    assert.equal res, false

  it 'should evaluate "true ↔ true"', ->
    res = evaluate("true ↔ true", {})
    assert.equal res, true

  it 'should evaluate "true ↓ false"', ->
    result = evaluate("true ↓ false", {})
    assert.equal result, false

  it 'should evaluate "true ↑ false"', ->
    result = evaluate("true ↑ false", {})
    assert.equal result, true

  it 'should evaluate "false ↔ true"', ->
    res = evaluate("false ↔ true", {})
    assert.equal res, false

  it 'should evaluate "false ↔ false"', ->
    res = evaluate("false ↔ false", {})
    assert.equal res, true


  it 'should evaluate "A (sentence letters)"', ->
    res = evaluate("A", {A:true, B:false})
    assert.equal res, true
  
  it 'should evaluate "A and B"', ->
    res = evaluate("A and B", {A:true, B:false})
    assert.equal res, false
  
  it 'should evaluate "F(a)"', ->
    res = evaluate("F(a)", {predicates:{F:[[1],[3]]}, names:{a:1, b:2} })
    assert.equal res, true

  it 'should throw and error if given "F(b)" and b is not defined in the world', ->
    expect( -> evaluate("F(b)", {predicates:{F:[[1],[3]]}, names:{a:1}}) ).to.throw()
  
  it 'should evaluate "F(b)"', ->
    res = evaluate("F(b)", {predicates:{F:[[1],[3]]}, names:{a:1, b:2}})
    assert.equal res, false
  
  it 'should evaluate "not F(b)"', ->
    res = evaluate("not F(b)", {predicates:{F:[[1],[3]]}, names:{a:1, b:2}})
    assert.equal res, true
  
  it 'should throw and error if given "F(x)" (where x is an unbound variable)', ->
    expect( -> evaluate("F(x)", {predicates:{F:[[1],[3]]}, names:{a:1}}) ).to.throw()
  
  it 'should evaluate "R(b,c)"', ->
    res = evaluate("R(b,c)", {predicates:{R:[[1,2],[2,3]]}, names:{a:1, b:2, c:3}})
    assert.equal res, true

  it 'should evaluate "R(a,c)"', ->
    res = evaluate("R(a,c)", {predicates:{R:[[1,2],[2,3]]}, names:{a:1, b:2, c:3}})
    assert.equal res, false
  
  it 'should evaluate "some(x) F(x)"', ->
    res = evaluate("some(x) F(x)", {domain:[1,2,3], predicates:{F:[[1],[3]]}, names:{a:1, b:2}})
    assert.equal res, true

  it 'should evaluate "some(x) F(x)" (when nothing is F)', ->
    res = evaluate("some(x) F(x)", {domain:[1,2,3], predicates:{F:[]}, names:{a:1, b:2}})
    assert.equal res, false

  it 'should evaluate "all(x) F(x)"', ->
    res = evaluate("all(x) F(x)", {domain:[1,2,3], predicates:{F:[[1],[3]]}, names:{a:1, b:2}})
    assert.equal res, false

  it 'should evaluate "some(x) F(x)" (when everything is F)', ->
    res = evaluate("some(x) F(x)", {domain:[1,2,3], predicates:{F:[[1],[3],[2]]}, names:{a:1, b:2}})
    assert.equal res, true
    
  it 'should evaluate "all(x) some(y) Loves(y,x)" (when this is false)', ->
    res = evaluate("all(x) some(y) Loves(y,x)",{domain:[1,2,3], predicates:{Loves:[[1,2],[2,3]]}, names:{a:1, b:2}})
    expect(res).to.be.false
    
  it 'should evaluate "all(x) all(y) Loves(y,x)" (when this is true)', ->
    res = evaluate("all(x) all(y) Loves(y,x)", {domain:[1,2], predicates:{Loves:[[1,2],[2,1],[1,1],[2,2]]}, names:{a:1, b:2}})
    expect(res).to.be.true
  
  e2 = 'all(x) some(y) Loves(y,x)'
  it "should evaluate '#{e2}' (when this is true)", ->
    res = evaluate(e2, {domain:[1,2,3], predicates:{Loves:[[1,2],[2,3],[3,1]]}, names:{a:1, b:2}})
    expect(res).to.be.true
    
  e3 = 'all(x) (F(x) arrow G(x))'
  it "should evaluate '#{e3}' (when this is true)", ->
    res = evaluate(e3, {domain:[1,2,3], predicates:{F:[[1],[2]],G:[[1],[2],[3]]}, names:{a:1, b:2}})
    expect(res).to.be.true

  e4 = 'all(x) (F(x) arrow G(x))'
  it "should evaluate '#{e4}' (when this is false)", ->
    res = evaluate(e4, {domain:[1,2,3], predicates:{F:[[1],[2],[3]],G:[[1],[2]]}, names:{a:1, b:2}})
    expect(res).to.be.false

  e5 = 'some(x) (F(x) and G(x))'
  it "should evaluate '#{e5}' (when this is false)", ->
    res = evaluate(e5, {domain:[1,2,3], predicates:{F:[[1]],G:[[2]]}, names:{a:1, b:2}})
    expect(res).to.be.false
  
  e51 = 'not some(x) (F(x) and G(x))'
  it "should evaluate '#{e51}'", ->
    res = evaluate(e51, {domain:[1,2,3], predicates:{F:[[1]],G:[[2]]}, names:{a:1, b:2}})
    expect(res).to.be.true
  
  e6 = 'some(x) (F(x) and G(x))'
  it "should evaluate '#{e6}' (when this is true)", ->
    res = evaluate(e6, {domain:[1,2,3], predicates:{F:[[1],[2],[3]],G:[[1],[2]]}, names:{a:1, b:2}})
    expect(res).to.be.true

  e7 = 'some(x) (F(x) and (some(x) G(x)))'
  it "should evaluate '#{e7}' (tricky because nested quantifiers bind the same variable)", ->
    res = evaluate(e7, {domain:[1,2,3], predicates:{F:[[1]],G:[[2]]}, names:{a:1, b:2}})
    expect(res).to.be.true

  e8 = 'all(x) (F(x) and (some(x) G(x)))'
  it "should evaluate '#{e8}' (tricky because nested quantifiers bind the same variable)", ->
    res = evaluate(e8, {domain:[1,2,3], predicates:{F:[[1],[2],[3]],G:[[2]]}, names:{a:1, b:2}})
    expect(res).to.be.true
    
  e9 = 'a=b'
  it "should evaluate '#{e9}' (when true)", ->
    res = evaluate(e9, {domain:[1,2,3], predicates:{F:[[1],[2],[3]],G:[[2]]}, names:{a:1, b:1}})
    expect(res).to.be.true
  it "should evaluate '#{e9}' (when false)", ->
    res = evaluate(e9, {domain:[1,2,3], predicates:{F:[[1],[2],[3]],G:[[2]]}, names:{a:1, b:2}})
    expect(res).to.be.false
  
  e10 = 'all x x=x'
  it "should evaluate '#{e10}'", ->
    res = evaluate(e10, {domain:[1,2,3], predicates:{F:[[1],[2],[3]],G:[[2]]}, names:{a:1, b:1}})
    expect(res).to.be.true
  
  it "should evaluate a test case from the love logic ui", ->
    world = {"domain":[0,1,2],"predicates":{"Sad":[[0]],"White":[[0]],"Short":[[0],[1],[2]],"Narrow":[[0],[1],[2]],"Neutral":[[1]],"Yellow":[[1]],"Happy":[[2]],"Green":[[2]],"LeftOf":[[1,0],[1,2]],"RightOf":[[0,1],[2,1]],"Above":[[0,2],[1,2]],"Below":[[2,0],[2,1]],"HorizontallyAdjacent":[],"VerticallyAdjacent":[[0,2],[2,0]],"Adjacent":[[0,2],[2,0]],"WiderThan":[],"NarrowerThan":[],"TallerThan":[[0,1],[0,2]],"ShorterThan":[[1,0],[2,0]],"SameShape":[[0,0],[1,1],[1,2],[2,1],[2,2]],"SameSize":[[0,0],[1,1],[1,2],[2,1],[2,2]]},"names":{a:0}}
    res = evaluate("White(a)", world)
    expect(res).to.be.true

  it "should evaluate another test case from the love logic ui", ->
    world = {"domain":[0,1,2],"predicates":{"Sad":[[0]],"White":[[0]],"Tall":[[0]],"Short":[[0],[1],[2]],"Narrow":[[0],[1],[2]],"Neutral":[[1]],"Yellow":[[1]],"Happy":[[2]],"Green":[[2]],"LeftOf":[[1,0],[1,2]],"RightOf":[[0,1],[2,1]],"Above":[[0,2],[1,2]],"Below":[[2,0],[2,1]],"HorizontallyAdjacent":[],"VerticallyAdjacent":[[0,2],[2,0]],"Adjacent":[[0,2],[2,0]],"WiderThan":[],"NarrowerThan":[],"TallerThan":[[0,1],[0,2]],"ShorterThan":[[1,0],[2,0]],"SameShape":[[0,0],[1,1],[1,2],[2,1],[2,2]],"SameSize":[[0,0],[1,1],[1,2],[2,1],[2,2]]},"names":{}}
    res = evaluate("exists x Tall(x)", world)
    expect(res).to.be.true

  it "should throw when a variable occurs after the scope of a quantifier has ended", ->
    world = {domain:[0], predicates:{F:[[0]], G:[[0]]}}
    for sentence in ['F(x)', '(exists x F(x)) and G(x)', 'exists x F(x) and G(x)', '(all x F(x)) arrow G(x)']
      expect((-> evaluate(sentence, world)), sentence).to.throw(/variable x is not bound/)
  it "should let you use a variable again after an inner quantifier which binds it", ->
    world = {domain:[0,1], predicates:{G:[[0],[1]], F:[[0]]}}
    expect(evaluate('exists x ((all x G(x)) and F(x))', world)).to.be.true

  it "should not count longer or shorter tuples as in the extension of a predicate", ->
    world = {domain:[1,2], names:{a:1, b:2}, predicates:{F:[[1,2]], R:[[1]]}}
    expect(evaluate('F(a,b)', world)).to.be.true
    expect(evaluate('F(a)', world)).to.be.false
    expect(evaluate('R(a)', world)).to.be.true
    expect(evaluate('R(a,b)', world)).to.be.false

  it "returns a boolean for unlisted sentence letters", ->
    for sentence in ['B', 'A and B', 'B or B', 'A arrow B']
      expect(evaluate(sentence, {A:true})).to.equal(false)

  it "should treat a sentence letter which is not in the world as false in `↔`", ->
    expect(evaluate('A ↔ B', {A:false})).to.be.true
    expect(evaluate('A ↔ B', {A:true})).to.be.false

  it "uses the active dialect parser when evaluating a string", ->
    dialectManager = require '../dialect_manager/dialectManager'
    try
      dialectManager.set('teller')
      world = {domain:[1], names:{a:1}, predicates:{F:[[1]]}}
      expect(evaluate('Fa', world)).to.be.true
    finally
      dialectManager.set('lpl')

  it "returns false when predicates is omitted from the world", ->
    expect(evaluate('F(a)', {domain:[1], names:{a:1}})).to.be.false

  it 'compares tuples by their entries even when they carry metadata', ->
    tuple = [1]
    tuple.label = 'example'
    expect(evaluate('F(a)', {names:{a:1}, predicates:{F:[tuple]}})).to.be.true

  it 'compares records by own properties while distinguishing classes', ->
    class Point
    a = Object.create({label:'inherited'})
    b = {}
    expect(evaluate('a=b', {domain:[a], names:{a,b}})).to.be.true
    expect(evaluate('a=b', {domain:[a], names:{a,b:new Point()}})).to.be.false

  it 'matches cycles only when they return to corresponding records', ->
    a = {}
    a.next = a
    b = {}
    b.next = b
    world = {domain:[a], names:{a,b}, predicates:{F:[[a]]}}
    expect(evaluate('a=b', world)).to.be.true
    b.next = {next:b}
    expect(evaluate('a=b', world)).to.be.false
    expect(evaluate('F(b)', world)).to.be.false

  it 'compares nested dates by value and typed arrays by reference', ->
    bytes = new Uint8Array([1])
    a = {parts:[new Date(0), bytes]}
    b = {parts:[new Date(0), bytes]}
    world = {domain:[a], names:{a,b}, predicates:{F:[[a]]}}
    expect(evaluate('a=b', world)).to.be.true
    expect(evaluate('F(b)', world)).to.be.true
    b.parts[1] = new Uint8Array([1])
    expect(evaluate('a=b', world)).to.be.false
    expect(evaluate('F(b)', world)).to.be.false
