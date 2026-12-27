# Takes a `block_parser.Block` with and adds methods by which
# lines and blocks can record and store their status (e.g.
# errors concering parsing a sentence or justification, or 
# errors in verifying a rule of proof).
#
# As it stands, it is designed to be used AFTER `add_sentences` and
# `add_justification`.
#

_ = require 'lodash'

fol = require '../fol'
substitute = require '../substitute'
util = require '../util'


# Add a `.status` property to lines, which is a `LineStatus` object.
to = (block) ->
  
  walker = 
    visit : (item) ->
      return undefined unless item?.type?
      if item.type is 'block'
        item.listErrorMessages = listErrorMessages
      else
        item.status = new LineStatus(item)
        # This might seem a bit pointless, but the idea is that
        # only modules concerned with checking the proof need to
        # access `line.status`; the UI just needs to know abotu
        # `aLine.getErrorMessage()`.
        item.getErrorMessage = () ->
          return item.status.getMessage()
          
      
      return undefined  # Keep walking.
  block.walk walker

  return block
  
exports.to = to


# Added to blocks (including the whole proof), so `@` is a block.
# Lists the errors in the block and any blocks it contains.
# Only call this after verifying the proof.
listErrorMessages = () ->
  errorMessages = []
  walker = 
    visit : (item) ->
      return undefined unless item?.type in ['line', 'blank_line', 'close_branch', 'open_branch']
      if item.status.verified is false
        errorMsg = item.status.getMessage()
        if errorMsg? and errorMsg isnt ''
          errorMessages.push "#{item.number}: #{errorMsg}"
      return undefined # Keep walking
  @walk walker
  return errorMessages.join('\n')


class LineStatus
  constructor : (@line) ->
    @messages = []
    @verified = false 
    @verificationAttempted = false
    @sentenceParsed = @line.sentence?
    @justificationParsed = @line.justification?
    if @line.sentenceErrors?
      languageNames = util.getLanguageNames()
      @addMessage "the sentence you wrote (‘#{@line.sentenceText.trim()}’) is not a sentence or well-formed formula of #{languageNames.join(' or ')}."
    if @line.justificationErrors?
      # console.log @line.justificationErrors
      @addMessage "the justification you supplied (#{@line.justificationText?.trim()}) either mentions a rule you can't use here or doesn't make sense."
    if @line.type is 'line' and not @line.justification? and not @line.justificationErrors?
      @addMessage "you supplied no justification for this line."
    # These messages do not depend on verification.
    @_parsingMessages = _.clone @messages
      
  
  addMessage : (text) -> 
    # console.log "adding #{text}"
    # console.log @line
    @messages.push text
  addMessageIfNoneAlready : (text) -> 
    if @messages.length is 0
      @messages.push text
  clearMessages : () ->
    @messages = []
    @_althoughIdx = undefined
  # Remove all messages except those about parsing the line.
  resetMessages : () ->
    @clearMessages()
    @messages = _.clone @_parsingMessages
  popMessage : () ->
    if @messages.length > 0
      msg = @messages.pop()
      @_althoughIdx = undefined if @_althoughIdx is @messages.length
      return msg
    return ''
  # An 'although' message is one that describes something correct about the
  # use of the rule. (e.g. 'although your conclusion has the right form ...')
  # Further 'although' messages are joined to the first one.
  addAlthoughMessage : (text) ->
    if @_althoughIdx?
      @messages[@_althoughIdx] += ", and although #{text}"
    else
      @_althoughIdx = @messages.length
      @addMessage "although #{text}"
  getMessage : () ->
    return "" if @messages.length is 0
    # @messages = _.uniq(@messages)
    isCorrectText = ("not correct because" unless @verified) or ("correct but")
    msg = "This line is #{isCorrectText} #{@messages[0]}"
    if @messages.length > 1
      msg += " And also #{@messages[1]}"
    if @messages.length > 2
      msg += " Further, #{@messages[2]}"
    if @messages.length > 3
      msg += " And, for another thing, #{@messages[3]}"
    # (Do not use `.splice` here: getting the message must not change it.)
    msg += " And #{x}" for x in @messages[4..]
    return msg
  