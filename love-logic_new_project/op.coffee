# operations : e.g. negate a sentence

dialectManager = require('./dialect_manager/dialectManager')
parser = dialectManager.getParser('awFOL')

negate = (e) ->
  res = parser.parse 'not A'
  res.left = e
  return res
exports.negate = negate
