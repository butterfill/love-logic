import type { DialectInfo, PredicateRef, World } from './index';

export type Dialect = 'lpl' | 'teller' | 'forallx' | 'logicbook';
export interface Expression {
  type: string;
  left?: Expression | null;
  right?: Expression | null;
  name?: string;
  letter?: string;
  termlist?: Expression[];
  boundVariable?: Expression;
  [property: string]: unknown;
}

export type Input = string | Expression;
export type Bindings = Record<string, Expression>;
export interface ProofResult {
  valid: boolean;
  error?: string;
  lines: { number: string; valid: boolean; message: string }[];
}

export interface Logic {
  readonly dialect: Dialect;
  parse(source: string): Expression;
  format(input: Input): string;
  analyze(input: Input): {
    names: string[];
    letters: string[];
    predicates: PredicateRef[];
    freeVariables: string[];
    metavariables: string[];
    hasSubstitutions: boolean;
  };
  negate(input: Input): Expression;
  conjoin(left: Input, right: Input): Expression;
  identical(left: Input, right: Input): boolean;
  substitutionInstances(input: Input): Expression[];
  evaluate(input: Input, world: Partial<World>): boolean | undefined;
  normalize(input: Input): Expression;
  match(input: Input, pattern: Input): Bindings | false;
  instantiate(input: Input, bindings: Bindings): Expression;
  substitute(input: Input): Expression | null;
  checkProof(source: string, options?: { treeProof?: boolean }): ProofResult;
}

export declare function dialects(): DialectInfo[];
export declare function createLogic(dialect?: Dialect): Logic;
