import manager from '../.build/cjs/dialect_manager/dialectManager.js';
import op from '../.build/cjs/op.js';
import util from '../.build/cjs/util.js';
import evaluator from '../.build/cjs/evaluate.js';
import patterns from '../.build/cjs/match.js';
import substitutions from '../.build/cjs/substitute.js';
import forms from '../.build/cjs/normal_form.js';
import proof from '../.build/cjs/proofs/proof.js';

export const dialects = () => manager.getAllDialectNamesAndDescriptions();

// All inputs and results are data. Keep method-bearing proof objects local.
export function createLogic(dialect = 'lpl') {
  if (!dialects().some(d => d.name === dialect)) {
    throw new RangeError(`Unknown dialect: ${dialect}`);
  }

  // The proof rules and formatter consult the dialect synchronously.
  function scoped(fn) {
    const previous = manager.getCurrentDialectNameAndVersion();
    try {
      manager.set(dialect);
      return fn();
    } finally {
      manager.set(previous);
    }
  }

  const parser = scoped(() => manager.getCurrentParser());
  const parse = source => parser.parse(source);
  const read = input => typeof input === 'string' ? parse(input) : structuredClone(input);

  return Object.freeze({
    dialect,
    parse,
    format: input => scoped(() =>
      util.expressionToString(read(input), { symbols: manager.getSymbols() })),
    analyze(input) {
      const ast = read(input);
      const names = new Set();
      const letters = new Set();
      const variables = new Set();
      const predicates = new Map();
      util.walk(ast, node => {
        if (node?.type === 'name') names.add(node.name);
        if (node?.type === 'variable') variables.add(node.name);
        if (node?.type === 'sentence_letter') letters.add(node.letter);
        if (node?.type === 'predicate') {
          const arity = node.termlist.length;
          predicates.set(`${node.name}/${arity}`, {name: node.name, arity});
        }
      });
      return {
        names: [...names],
        letters: [...letters].sort(),
        predicates: [...predicates.values()],
        freeVariables: [...variables].filter(name => forms.isVariableFree(name, ast)),
        metavariables: util.listMetaVariableNamesAsList(ast),
        hasSubstitutions: util.expressionContainsSubstitutions(ast)
      };
    },
    negate: input => op.negate(read(input)),
    conjoin: (left, right) => op.conjoin(read(left), read(right)),
    identical: (left, right) => util.areIdenticalExpressions(read(left), read(right)),
    evaluate: (input, world) => evaluator.evaluate(read(input), world),
    normalize: input => scoped(() => forms.convertToPNFsimplifyAndSort(read(input))),
    match: (input, pattern) => patterns.find(read(input), read(pattern)),
    instantiate: (input, bindings) => patterns.apply(read(input), structuredClone(bindings)),
    substitute: input => substitutions.applySubstitutions(read(input)),
    substitutionInstances(input) {
      const results = [];
      patterns.doAfterApplyingSubstitutions(read(input), ast => { results.push(ast); });
      return results;
    },
    checkProof: (source, options) => scoped(() => {
      if (options?.treeProof && !manager.getTreeRules()) {
        throw new RangeError(`No tree rules for ${dialect}`);
      }
      const parsed = proof.parse(source, options);
      if (typeof parsed === 'string') return { valid: false, error: parsed, lines: [] };
      const valid = options?.treeProof ? parsed.verifyTree() : parsed.verify();
      const lines = [];
      parsed.walk({
        visit(item) {
          if (['line', 'open_branch', 'close_branch'].includes(item.type)) {
            lines.push({
              number: item.number,
              valid: item.status.verified,
              message: item.status.getMessage()
            });
          }
        }
      });
      return { valid, lines };
    })
  });
}
