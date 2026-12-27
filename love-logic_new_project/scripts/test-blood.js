// Run the same tests with relative imports resolving to the replacement modules.
const fs = require('node:fs');
const { execFileSync } = require('node:child_process');
const cwd = '.build/cjs';
for (const dir of ['test', 'proofs/test', 'parser/test']) {
  fs.cpSync(dir, cwd + '/' + dir, { recursive: true });
}
fs.copyFileSync('.mocharc.json', cwd + '/.mocharc.json');
execFileSync(process.execPath, [require.resolve('mocha/bin/mocha.js'), '--reporter', 'dot',
  ...process.argv.slice(2)], {cwd, stdio: 'inherit'});
