const fs = require('node:fs');
const path = require('node:path');
const { execFileSync } = require('node:child_process');

const root = path.resolve(__dirname, '..');
const sources = path.join(root, 'blood');
const output = path.join(root, '.build', 'blood');
const version = execFileSync('blood', ['--version'], { encoding: 'utf8' });
if (!version.startsWith('blood 0.0.25 ')) throw Error('Install Blood 0.0.25');

function compile(name) {
  const cwd = path.join(output, name);
  const src = path.join(sources, name);
  // Only the Wasm build needs FFI permissions. Native tests exercise the
  // identical source without any host services or exported entry points.
  const files = new Map();
  for (const entry of fs.readdirSync(src, { withFileTypes: true })) {
    const f = entry.name;
    if (!entry.isFile() || !f.endsWith('.blood') || f.endsWith('_tests.blood')) continue;
    if (f === 'package.blood' || f === 'cli.blood') continue;
    files.set(f, fs.readFileSync(path.join(src, f), 'utf8'));
  }
  files.set('package.blood', `Package {
    name: "${name}"
    version: "0.1.0"
    ffi: Ffi { symbols: ["invoke"], common: Link { ld_flags: ["--export-memory"] } }
}
`);
  const shim = fs.readFileSync(path.join(sources, 'runtime/invoke.blood'), 'utf8');
  files.set('invoke.blood', `namespace ${name}\n\n${shim}`);

  const args = ['build', name + '.invoke', '--target', 'wasm32-unknown-unknown',
    '--emit', 'cdylib', '-o', 'module.wasm'];
  const stamp = path.join(cwd, 'inputs.json');
  const inputs = JSON.stringify([version, args, [...files.keys()]]);
  if (fs.existsSync(path.join(cwd, 'module.wasm')) && fs.existsSync(stamp)
      && fs.readFileSync(stamp, 'utf8') === inputs
      && [...files].every(([file, text]) => fs.readFileSync(path.join(cwd, file), 'utf8') === text)) {
    return;
  }
  fs.rmSync(cwd, { recursive: true, force: true });
  fs.mkdirSync(cwd, { recursive: true });
  for (const [file, text] of files) fs.writeFileSync(path.join(cwd, file), text);
  execFileSync('blood', args, { cwd, stdio: 'inherit' });
  fs.writeFileSync(stamp, inputs);
}

for (const name of require('./blood-modules')) compile(name);
