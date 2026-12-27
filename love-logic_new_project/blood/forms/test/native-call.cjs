// A synchronous `call` for the bridge, through the native build of cli.blood.
// Build it first: blood build forms.cli.main -o .blood/forms-cli
const path = require('path');
const { execFileSync } = require('child_process');

const root = path.resolve(__dirname, '../../..');
require(path.join(root, 'node_modules/coffeescript/register'));
const binary = path.join(__dirname, '../.blood/forms-cli');

exports.root = root;
exports.call = (request) => {
  const answer = JSON.parse(execFileSync(binary, {
    input: JSON.stringify(request), encoding: 'utf8', maxBuffer: 1 << 28,
  }));
  if (answer !== null && typeof answer === 'object' && 'error' in answer) throw new Error(answer.error);
  return answer;
};
