_ = require 'lodash'

util = require 'util'

chai = require 'chai'
expect = chai.expect

blockParser = require '../block_parser'
addLineNumbers = require '../add_line_numbers'
addJustification = require '../add_justification'
addSentences = require '../add_sentences'
addStatus = require '../add_status'
proof = require '../proof'

_parse = (proofText) ->
  block = blockParser.parse proofText
  addLineNumbers.to block
  addJustification.to block
  addSentences.to block
  addStatus.to block
  return block


describe "add_status", ->
  describe "`.getErrorMessage`", ->
    it "adds an error message to each line", ->
      theProof = _parse '''
        A
        B
        ---
        A and B   // and intro: 1,2
      '''
      for n in [1..4] 
        aLine = theProof.getLine(n)
        expect(_.isString(aLine.getErrorMessage())).to.be.true
    it "adds a status object to each line", ->
      theProof = _parse '''
        A
        B
        ---
        A and B   // and intro: 1,2
      '''
      for n in [1,2,4] 
        aLine = theProof.getLine(n)
        expect(aLine.status.verified).to.be.false
        expect(aLine.status.sentenceParsed).to.be.true
    it "allows a block to list all error messages", ->
      theProof = proof.parse '''
        1. A
        2. ---
        3. | B
        4. | ---
        5. | C      // reit 1
        6. D        // reit 1
      '''
      theProof.verify()
      wholeProof = theProof.listErrorMessages()
      expect(wholeProof.split('\n').length).to.equal(2)
      expect(wholeProof).to.match(/^5: .*\n6: /)
      # Each subproof can list just its own error messages:
      subproof = theProof.getChildren()[0]
      expect(subproof.listErrorMessages()).to.match(/^5: .*$/)
  
  describe "LineStatus", ->
    it ".addMessage allows you to add a message to a line", ->
      theProof = _parse '''
        A
        B
        ---
        A and B   // and intro: 1,2
      '''
      aLine = theProof.getLine(1)
      nofMsg = aLine.status.messages.length
      aLine.status.addMessage('aarrgh')
      expect(aLine.status.messages.length).to.equal(nofMsg+1)
      expect(aLine.getErrorMessage().search('aarrgh')).not.to.equal(-1)
    it "doesn't conflate messages for different proofs", ->
      proofText = '''
        A
        B
        ---
        A and B   // and intro: 1,2
      '''
      proof1 = _parse proofText
      proof2 = _parse proofText
      aLine1 = proof1.getLine(1)
      aLine1.status.addMessage('aarrgh')
      aLine2 = proof2.getLine(1)
      expect(aLine1.status.messages.length).to.equal(1)
      expect(aLine2.status.messages.length).to.equal(0)
      
    it ".popMessage allows you to remove the last message added to a line", ->
      theProof = _parse '''
        C
        B
        ---
        A and B   // or intro: 1,2
      '''
      aLine = theProof.getLine(1)
      aLine.status.addMessage('aarrgh')
      expect(aLine.status.messages.length).to.equal(1)
      aLine.status.popMessage()
      expect(aLine.status.messages.length).to.equal(0)
      expect(aLine.getErrorMessage().search('aarrgh')).to.equal(-1)
      
    it ".addAlthoughMessage allows you to add an although message to a line", ->
      aLine = _parse('A').getLine(1)
      aLine.status.addMessage('first')
      nofMsg = aLine.status.messages.length
      aLine.status.addAlthoughMessage('x')
      expect(aLine.status.messages.length).to.equal(nofMsg+1)
      expect(aLine.getErrorMessage()).to.contain('although x')
    it ".addAlthoughMessage joins further although messages to the first", ->
      aLine = _parse('A').getLine(1)
      aLine.status.clearMessages()
      aLine.status.addAlthoughMessage('x')
      aLine.status.addAlthoughMessage('y')
      expect(aLine.status.messages).to.deep.equal(['although x, and although y'])
      # Start again once the message has gone:
      aLine.status.popMessage()
      aLine.status.addAlthoughMessage('z')
      expect(aLine.status.messages).to.deep.equal(['although z'])
    it ".getMessage does not change the messages", ->
      aLine = _parse('A').getLine(1)
      aLine.status.addMessage("message #{n}") for n in [1..7]
      first = aLine.status.getMessage()
      expect(first).to.contain('message 7')
      expect(aLine.status.getMessage()).to.equal(first)
    it ".getMessage allows you to get a composite message about a line", ->
      theProof = _parse '''
        C
        B
        ---
        A and B   // or intro: 1,2
      '''
      aLine = theProof.getLine(1)
      aLine.status.addMessage('aarrgh')
      aLine.status.addMessage('fffddddh')
      expect(aLine.status.getMessage().search('aarrgh')).not.to.equal(-1)
      expect(aLine.status.getMessage().search('fffddddh')).not.to.equal(-1)


  describe "constructing error messages", ->
    it "adds a message when a line has  a syntax error", ->
      theProof = _parse '''
        1. A      // premise
        2. &*^$&_)&*^  // premise
      '''
      line = theProof.getLine(2)
      expect(line.status.verified).to.be.false
      expect(line.status.getMessage().search('sentence')).not.to.equal(-1)
    it "adds a message when a line has no justification", ->
      theProof = _parse '''
        1. A      // premise
        2. A and B  
      '''
      line = theProof.getLine(2)
      expect(line.status.verified).to.be.false
      expect(line.status.getMessage().search('justification')).not.to.equal(-1)
    it "adds a message when a line has faulty justification", ->
      theProof = _parse '''
        1. A      // premise
        2. A and B  // alii asdyiuy
      '''
      line = theProof.getLine(2)
      expect(line.status.verified).to.be.false
      console.log line.status.getMessage()
      expect(line.status.getMessage().search('justification')).not.to.equal(-1)


