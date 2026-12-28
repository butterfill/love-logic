# Tree proofs (also called truth trees or semantic tableaux).
#
# NB: This is part of the public API of the package, where it is exported as `tree`.
# Nothing else in this library uses it, but `love-logic-server` depends on it for
# creating, checking and storing answers to tree exercises.  Do not remove it.
#
# This module is about the proofs only: it must not depend on a browser.  How to
# display and edit tree proofs is up to the application.  (There used to be a version
# which did this too: see `ui_components/tree_proof/tree.coffee`.)
#
# A `treeProof` is a node: some lines of proof, plus a list of the branches (which are also
# nodes) that start where those lines end.  Use it like:
# ```
#     fol.setDialect('logicbook')
#     treeProof = tree.makeTreeProof('A & ~A   SM')
#     treeProof.addChild(...)     # ... and `.addSib(...)` on the result.
#     {isCorrect, errorMessages} = treeProof.verify()
# ```
#
# To store a tree proof, use `treeProof.toBareTreeProof()`.  This is plain data:
# `{proofText, id, depth, children}`.  To use it again, call `decorateTreeProof` on it.
# NB: students’ answers have been stored in this format since 2016, so it must not change.
#
# Verifying requires a dialect which has rules for trees (see `treeRules` in `dialectManager`).

proof = require './proof'
{anythingOtherThanABranchOccursAfterABranch} = require './add_verification'
dialectManager = require '../dialect_manager/dialectManager'


# Add methods to `treeProof` and all the nodes below it.
# `treeProof` can be a bare tree proof.  It is modified in place, and returned.
# Use `o.dialect` to specify a dialect.  Without it, the current dialect is always used.
decorateTreeProof = (treeProof, o) ->
  dialect = dialectManager.getDialect(o.dialect) if o?.dialect?
  decorateNodes(treeProof, undefined, dialect)
  setIdsAndDepths(treeProof)
  return treeProof
exports.decorateTreeProof = decorateTreeProof

decorateNodes = (node, parent, dialect) ->
  node.children ?= []
  node.parent = parent if parent?
  # (Each node has this because it may be removed from the tree.)
  node.dialect = dialect if dialect?
  Object.assign node, treeProofMethods
  decorateNodes(c, node, dialect) for c in node.children
  return node


# Create a tree proof with just one node.  (On `o`, see `decorateTreeProof`.)
makeTreeProof = (rootProofText, o) ->
  return decorateTreeProof {proofText:rootProofText.trim(), children:[]}, o
exports.makeTreeProof = makeTreeProof


# The root has the id `r`, its first child is `r.c0`, the second child
# of its first child is `r.c0.c1`, and so on.
setIdsAndDepths = (node, id='r', depth=0) ->
  node.id = id
  node.depth = depth
  setIdsAndDepths(c, "#{id}.c#{idx}", depth+1) for c, idx in node.children
  return undefined


treeProofMethods =

  # Add a branch below this node.  Returns the new node.
  addChild : (childProofText) ->
    child = decorateNodes {proofText:childProofText.trim(), children:[]}, @, @dialect
    @children.push(child)
    setIdsAndDepths(child, "#{@id}.c#{@children.length - 1}", @depth + 1)
    return child

  # Add a branch alongside this node.  Returns the new node.
  addSib : (sibProofText) ->
    throw new Error "You cannot add a sibling to the root of a tree proof." unless @parent?
    return @parent.addChild(sibProofText)

  # All the children of this node’s parent (so this node is included).
  getSibs : () ->
    return [@] unless @parent?
    return @parent.children

  # Returns the parent of the node removed.
  remove : () ->
    throw new Error "You cannot remove the root of a tree proof." unless @parent?
    parent = @parent
    idx = parent.children.indexOf(@)
    parent.children.splice(idx,1) unless idx is -1
    setIdsAndDepths(parent, parent.id, parent.depth)
    delete @parent
    setIdsAndDepths(@)
    return parent

  setProofText : (txt) ->
    @proofText = txt
    return @

  clear : () ->
    for child in @children
      delete child.parent
      setIdsAndDepths(child)
    @children = []
    @proofText = ""
    return @

  # Call `fn` on every node, children first.
  walk : (fn) ->
    c.walk(fn) for c in @children
    fn(@)
    return undefined

  # A map from ids to nodes.
  getNodeLocator : () ->
    nodeLocator = {}
    @walk (node) -> nodeLocator[node.id] = node
    return nodeLocator

  # Plain data, for storing the tree proof.
  toBareTreeProof : () ->
    return {
      @proofText
      @id
      @depth
      children : (c.toBareTreeProof() for c in @children)
    }

  # Lines are numbered by their distance from the top of the tree, so lines in different
  # branches can have the same number.  The number of the first line of a node is one more
  # than the largest number used in its parent or any of its parent’s siblings.
  getFirstLineNumber : () ->
    return 1 unless @parent?
    # Siblings share a starting line. Recompute it only once per level.
    longest = Math.max((sib.proofText.split('\n').length for sib in @parent.getSibs())...)
    return @parent.getFirstLineNumber() + longest
  getLastLineNumber : () ->
    return @getFirstLineNumber() + @proofText.split('\n').length - 1

  _getLinesAndNumbers : () ->
    firstLineNumber = @getFirstLineNumber()
    proofLines = for line, idx in @proofText.split('\n')
      {indentation:'|', number:firstLineNumber+idx, text:line.trim()}
    for child in @children
      childLines = child._getLinesAndNumbers()
      priorIndentation = childLines[0].indentation
      for line in childLines
        line.indentation += '|'
        proofLines.push(line)
      proofLines.push({indentation:priorIndentation, number:' ', text:''})
    return proofLines

  # Write the proof with branches as subproofs (this is what `proof.parse` needs).
  toSequent : () ->
    lines = ("#{l.number} #{l.indentation} #{l.text}" for l in @_getLinesAndNumbers())
    return lines.join('\n').trim()

  # Like `proof.parse`, this returns a string explaining the error if parsing fails.
  toProofObject : () ->
    return proof.parse(@toSequent(), {treeProof:true, @dialect})

  verify : () ->
    # Without tree rules the underlying verifier falls back to natural deduction.
    unless dialectManager.getDialect(@dialect).getTreeRules()?
      return {isCorrect:false, errorMessages:"Tree proofs require a dialect with tree rules (logicbook or lpl)."}
    theProof = @toProofObject()
    return {isCorrect:false, errorMessages:theProof} if typeof theProof is 'string'
    isCorrect = theProof.verifyTree()
    return {isCorrect, errorMessages:theProof.listErrorMessages()}

  # Returns a new tree proof written with the symbols of its dialect, or
  # a string explaining why the proof could not be parsed.
  convertToSymbols : () ->
    return fromSequent(@toSequent(), {@dialect})

  areAllBranchesClosed : () ->
    theProof = @toProofObject()
    return false if typeof theProof is 'string'
    return theProof.areAllBranchesClosed()
  areAllBranchesClosedOrOpen : () ->
    theProof = @toProofObject()
    return false if typeof theProof is 'string'
    return theProof.areAllBranchesClosedOrOpen()
  hasOpenBranch : () ->
    theProof = @toProofObject()
    return false if typeof theProof is 'string'
    return theProof.hasOpenBranch()

  # A list of sentences.
  getPremises : () ->
    theProof = @toProofObject()
    return [] if typeof theProof is 'string'
    return theProof.getPremises()


# Convert a proof (parsed with the option `treeProof:true`) to a tree proof.
convertProofToTreeProof = (theProof) ->
  return decorateTreeProof convertProofToNodes(theProof), {dialect:theProof.getRoot().dialect}
exports.convertProofToTreeProof = convertProofToTreeProof

convertProofToNodes = (theProof) ->
  {childlessProof, children} = theProof.detachChildren()
  proofText = childlessProof.removeBlankAndDividerLines().toString({treeProof:true, numberLines:false})
  return {
    proofText : (x.trim() for x in proofText.split('\n')).join('\n')
    children : (convertProofToNodes(c) for c in children)
  }


# Create a tree proof from text written with branches as subproofs (see `.toSequent`).
# Like `proof.parse`, this returns a string explaining the error if parsing fails.
# (On `o`, see `decorateTreeProof`.)
fromSequent = (sequentText, o) ->
  theProof = proof.parse(sequentText, {treeProof:true, dialect:o?.dialect})
  return theProof if typeof theProof is 'string'
  # Detaching the branches would silently move later lines above them.
  if anythingOtherThanABranchOccursAfterABranch(theProof)
    return "A tree proof cannot continue at the same level after branching."
  return convertProofToTreeProof(theProof)
exports.fromSequent = fromSequent


# Do two tree proofs differ (ignoring indentation)?  They can be bare tree proofs,
# and are not modified.
areDistinctProofs = (t1, t2) ->
  return false if t1 is t2
  return true unless t1? and t2?
  return decorateTreeProof(copyNodes(t1)).toSequent() isnt decorateTreeProof(copyNodes(t2)).toSequent()
exports.areDistinctProofs = areDistinctProofs

copyNodes = (node) ->
  return {proofText:node.proofText, children:(copyNodes(c) for c in node.children ? [])}
