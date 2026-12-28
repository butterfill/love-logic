chai = require 'chai'
expect = chai.expect
_ = require 'lodash'

fol = require '../../fol'
proof = require '../proof'
tree = require '../tree_proof'

# A correct tree in which every branch is closed.
makeClosedTree = () ->
  t = tree.makeTreeProof """
    A or B    SM
    ~A        SM
    ~B        SM
  """
  t.addChild("A   ∨D 1\nX").addSib("B   ∨D 1\nX")
  return t

# A correct tree with branches of different lengths, and branches within branches.
makeOpenTree = () ->
  t = tree.makeTreeProof """
    not (A<->B)   SM
    A or B        SM
    C and D       SM
  """
  left = t.addChild "A     ~ ≡ D 1\n~B    ~ ≡ D 1"
  right = left.addSib "~A    ~ ≡ D 1\nB     ~ ≡ D 1\nC     &D 3\nD     &D 3"
  left.addChild("A     ∨D 2").addSib("B     ∨D 2")
  right.addChild("A     ∨D 2").addSib("B     ∨D 2")
  return t

# Exactly as `love-logic-server` stores it.
STORED_ANSWER = '''
  {"proofText":"A or B    SM\\n~A        SM\\n~B        SM","id":"r","depth":0,"children":[
    {"proofText":"A   ∨D 1\\nX","id":"r.c0","depth":1,"children":[]},
    {"proofText":"B   ∨D 1\\nX","id":"r.c1","depth":1,"children":[]}]}
'''

describe "tree_proof", ->
  previousDialect = undefined
  before () ->
    previousDialect = fol.getCurrentDialectNameAndVersion()
    fol.setDialect('logicbook')
  after () ->
    fol.setDialect(previousDialect)

  it "does not need a browser", ->
    expect(typeof window).to.equal('undefined')
    expect(typeof $).to.equal('undefined')
    t = makeClosedTree().setProofText('A   SM')
    expect(t.proofText).to.equal('A   SM')
    t.clear()
    expect(t.toBareTreeProof()).to.deep.equal({proofText:'', id:'r', depth:0, children:[]})

  describe "stored answers", ->
    it "can be read and checked", ->
      t = tree.decorateTreeProof JSON.parse(STORED_ANSWER)
      expect(t.verify()).to.deep.equal({isCorrect:true, errorMessages:''})
    it "are written in the same format", ->
      expect(makeClosedTree().toBareTreeProof()).to.deep.equal(JSON.parse(STORED_ANSWER))
    it "are unchanged by reading and writing them", ->
      t = tree.decorateTreeProof JSON.parse(STORED_ANSWER)
      expect(t.toBareTreeProof()).to.deep.equal(JSON.parse(STORED_ANSWER))

  describe "verify", ->
    it "accepts correct trees", ->
      expect(makeOpenTree().verify()).to.deep.equal({isCorrect:true, errorMessages:''})
    it "works for `lpl` too", ->
      fol.setDialect('lpl')
      try
        t = tree.makeTreeProof "A ∧ ¬A   Premise\nA   ∧D 1\n¬A   ∧D 1\nX"
        expect(t.verify()).to.deep.equal({isCorrect:true, errorMessages:''})
      finally
        fol.setDialect('logicbook')
    it "does not silently check trees using natural deduction rules", ->
      fol.setDialect('forallx')
      try
        result = tree.makeTreeProof("A   Premise").verify()
        expect(result.isCorrect).to.be.false
        expect(result.errorMessages).to.contain("tree rules")
        # The same goes for the methods of a parsed proof.
        p = proof.parse("not not Fa\n---\nFa   DN 1")
        expect(p.verify()).to.be.true
        expect(p.verifyTree()).to.be.false
        expect(p.listErrorMessages()).to.contain("no rules for tree proofs")
        expect(p.getLine(3).verifyTree()).to.be.false
      finally
        fol.setDialect('logicbook')
    it "does not interfere with checking other proofs afterwards", ->
      fol.setDialect('lpl')
      try
        expect(makeClosedTree().verify().isCorrect).to.be.true
        p = proof.parse "|\n|---\n|| [a]    Premise\n||---\n|| a=a    = Intro\n| ∀x x=x   ∀ Intro 3-5"
        expect(p.verify()).to.be.true
      finally
        fol.setDialect('logicbook')
    it "explains mistakes", ->
      t = makeClosedTree()
      t.children[0].setProofText("C   ∨D 1\nX")
      {isCorrect, errorMessages} = t.verify()
      expect(isCorrect).to.be.false
      expect(errorMessages).to.match(/^4: This line is not correct/)
    it "rejects trees which are marked open but have not been completed", ->
      t = tree.fromSequent """
        1 | A ∨ B        SM
        2 | A → ¬B        SM
        3 | B → ¬A        SM
        4 || A      ∨D 1
        5 || ¬B     →D 4, 2
        6 || O
          |
        4 || B      ∨D 1
        5 || ¬A     →D 4, 2
        6 || O
      """
      expect(t.verify().isCorrect).to.be.false

  describe "line numbers", ->
    it "continue from the longest branch above", ->
      t = makeOpenTree()
      [left, right] = t.children
      expect([left.getFirstLineNumber(), left.getLastLineNumber()]).to.deep.equal([4,5])
      expect([right.getFirstLineNumber(), right.getLastLineNumber()]).to.deep.equal([4,7])
      expect(left.children[0].getFirstLineNumber()).to.equal(8)
      expect(right.children[1].getFirstLineNumber()).to.equal(8)

    it "numbers deep branches without revisiting every combination of siblings", ->
      node = tree.makeTreeProof('A')
      for i in [1..24]
        node = node.addChild("B\nC").addSib("D")
      expect(node.getFirstLineNumber()).to.equal(48)

  describe "toSequent and fromSequent", ->
    it "writes branches as subproofs", ->
      expect(makeClosedTree().toSequent().split('\n').map((x) -> x.trim())).to.deep.equal [
        '1 | A or B    SM', '2 | ~A        SM', '3 | ~B        SM'
        '4 || A   ∨D 1', '5 || X', '|'
        '4 || B   ∨D 1', '5 || X', '|'
      ]
    it "gets back to the same structure", ->
      t = tree.fromSequent(makeOpenTree().toSequent())
      expect(t.children.length).to.equal(2)
      expect(c.children.length for c in t.children).to.deep.equal([2,2])
      expect(t.verify().isCorrect).to.be.true
    it "works with `proof.parse` and `convertProofToTreeProof`", ->
      p = proof.parse(makeOpenTree().toSequent(), {treeProof:true})
      expect(p.verifyTree()).to.be.true
      expect(tree.convertProofToTreeProof(p).verify().isCorrect).to.be.true
    it "rejects lines after a branch instead of moving them above it", ->
      expect(tree.fromSequent("1 | A\n2 || B\n3 | C")).to.match(/after branching/)
    it "returns a message if the text cannot be parsed", ->
      expect(tree.fromSequent("A\n    B\n  C")).to.be.a('string')

  describe "convertToSymbols", ->
    it "returns a new tree which uses the symbols of the current dialect", ->
      t = makeOpenTree()
      newTree = t.convertToSymbols()
      expect(newTree.proofText).to.contain('A ∨ B')
      expect(t.proofText).to.contain('A or B')
      expect(newTree.verify().isCorrect).to.be.true
      expect(n.depth for id, n of newTree.getNodeLocator()).to.not.include(undefined)

  describe "branches", ->
    it "distinguishes closed, open and unfinished branches", ->
      test = (t) -> [t.areAllBranchesClosed(), t.areAllBranchesClosedOrOpen(), t.hasOpenBranch()]
      t = makeClosedTree()
      expect(test(t)).to.deep.equal([true, true, false])
      t.children[1].setProofText('B   ∨D 1\nO')
      expect(test(t)).to.deep.equal([false, true, true])
      t.children[1].setProofText('B   ∨D 1')
      expect(test(t)).to.deep.equal([false, false, false])

  describe "adding and removing nodes", ->
    it "keeps ids unique, and matching the positions of nodes", ->
      t = makeOpenTree()
      expect(_.keys(t.getNodeLocator()).sort()).to.deep.equal(
        ['r', 'r.c0', 'r.c0.c0', 'r.c0.c1', 'r.c1', 'r.c1.c0', 'r.c1.c1'])
      right = t.children[1]
      expect(t.children[0].remove()).to.equal(t)
      expect(right.id).to.equal('r.c0')
      expect(right.children[1].id).to.equal('r.c0.c1')
      expect(right.addSib('C').id).to.equal('r.c1')
    it "detaches subtrees when removed or cleared", ->
      t = makeOpenTree()
      [left, right] = t.children
      left.remove()
      t.clear()
      for node in [left, right]
        expect(node.parent).to.be.undefined
        expect(node.getFirstLineNumber()).to.equal(1)
        expect(node.children[0].id).to.equal('r.c0')
        expect(node.addSib.bind(node, 'C')).to.throw(/root/)
    it "does not allow removing, or adding siblings to, the root", ->
      expect(() -> makeClosedTree().remove()).to.throw(/root/)
      expect(() -> makeClosedTree().addSib('A')).to.throw(/root/)

  it "lists the premises", ->
    expect(e.toString() for e in makeClosedTree().getPremises()).to.deep.equal(['A ∨ B', '~A', '~B'])

  describe "areDistinctProofs", ->
    it "compares proofs, ignoring indentation", ->
      expect(tree.areDistinctProofs(makeClosedTree(), makeClosedTree())).to.be.false
      expect(tree.areDistinctProofs(makeClosedTree(), makeOpenTree())).to.be.true
      expect(tree.areDistinctProofs({proofText:'  A', children:[]}, {proofText:'A', children:[]})).to.be.false
    it "copes with missing proofs", ->
      expect(tree.areDistinctProofs(makeClosedTree(), undefined)).to.be.true
      expect(tree.areDistinctProofs(undefined, undefined)).to.be.false
    it "does not modify bare tree proofs", ->
      bare = JSON.parse(STORED_ANSWER)
      tree.areDistinctProofs(bare, makeOpenTree())
      expect(bare).to.deep.equal(JSON.parse(STORED_ANSWER))
