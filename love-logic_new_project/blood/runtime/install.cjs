const fs = require('node:fs');
const path = require('node:path');
const esbuild = require('esbuild');

module.exports = function install(cjs, modules) {
  function write(file, code) {
    fs.mkdirSync(path.dirname(path.join(cjs, file)), { recursive: true });
    fs.writeFileSync(path.join(cjs, file + '.js'), code + '\n');
  }

  for (const name of modules) {
    esbuild.buildSync({
      stdin: {
        contents: `
          const call = require('./blood/runtime/runtime.cjs')(require('./.build/blood/${name}/module.wasm'));
          module.exports = deps => require('./blood/${name}/index.cjs')(call, deps);
        `,
        resolveDir: path.resolve(__dirname, '../..')
      },
      bundle: true,
      loader: { '.wasm': 'binary' },
      platform: 'neutral',
      format: 'cjs',
      outfile: path.join(cjs, name + '-wasm.js')
    });
  }

  write('syntax', "module.exports = require('./syntax-wasm')()");
  for (const dialect of ['awFOL', 'copiFOL', 'tellerFOL', 'logicbookFOL', 'forallxFOL']) {
    write('parser/' + dialect, `
      const syntax = require('../syntax');
      exports.parse = text => syntax.parse(text, '${dialect}');
      exports.parser = { parse: exports.parse };
    `);
  }
  write('evaluate', `
    const engine = require('./semantics-wasm')();
    const parser = require('./dialect_manager/dialectManager').getCurrentParser();
    exports.evaluate = (input, world) =>
      engine.evaluate(typeof input === 'string' ? parser.parse(input) : input, world);
  `);
  write('patterns', "module.exports = require('./patterns-wasm')()");
  write('match', "module.exports = require('./patterns').match");
  write('substitute', "module.exports = require('./patterns').substitute");
  write('normal_form', "module.exports = require('./forms-wasm')({ match: require('./match') })");
  const file = path.join(cjs, 'proofs/block_parser.js');
  fs.appendFileSync(file, "\nObject.assign(exports, require('../blocks-wasm')({ Block }));\n");
  write('proofs/rule', "module.exports = require('../deduction-wasm')({ fol: require('../fol') })");
};
