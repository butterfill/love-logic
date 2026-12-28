// Generates the parsers from their grammars.
// With `--check`, changes nothing but fails if a parser does not match its grammar.
const fs = require('fs');
const os = require('os');
const path = require('path');
const { execFileSync } = require('child_process');

const rootDir = path.resolve(__dirname, '..');
const jison = require.resolve('jison/lib/cli.js');
const checkOnly = process.argv.includes('--check');

const parsers = fs
  .readdirSync(path.join(rootDir, 'parser'))
  .filter((name) => name.endsWith('.jison'))
  .map((name) => ({
    grammar: [`parser/${name}`],
    output: `parser/${name.replace(/\.jison$/, '.js')}`
  }));
parsers.push({
  grammar: ['proofs/justification_parser.y', 'proofs/justification_parser.l'],
  output: 'proofs/justification_parser.js'
});

const tempDir = fs.mkdtempSync(path.join(os.tmpdir(), 'awfol-parsers-'));
try {
  for (const { grammar, output } of parsers) {
    // (jison takes the name of the parser from the name of the file.)
    const tempFile = path.join(tempDir, path.basename(output));
    execFileSync(process.execPath, [jison, ...grammar, '-o', tempFile], {
      cwd: rootDir,
      stdio: 'inherit'
    });
    const generated = fs.readFileSync(tempFile, 'utf8');
    const outputPath = path.join(rootDir, output);
    if (!checkOnly) {
      fs.writeFileSync(outputPath, generated);
    } else if (!fs.existsSync(outputPath) || fs.readFileSync(outputPath, 'utf8') !== generated) {
      console.error(`${output} does not match ${grammar.join(' and ')}. Run \`npm run build:parsers\`.`);
      process.exitCode = 1;
    }
  }
} finally {
  fs.rmSync(tempDir, { recursive: true, force: true });
}
