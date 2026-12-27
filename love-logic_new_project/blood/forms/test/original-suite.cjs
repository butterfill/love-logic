// Preloaded by mocha: makes test/test.normal_form.coffee exercise the Blood port.
const path = require('path');
const { root, call } = require('./native-call.cjs');

const file = path.join(root, 'normal_form.coffee');
const original = require(file);
const port = require('../index.cjs')(call, { match: require(path.join(root, 'match.coffee')) });
const missing = Object.keys(original).filter((k) => typeof port[k] !== 'function');
const extra = Object.keys(port).filter((k) => !(k in original));
if (missing.length || extra.length) throw new Error(`exports differ: -${missing} +${extra}`);
require.cache[file].exports = port;
