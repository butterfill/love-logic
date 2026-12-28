/**
 * `copi` has a parser and symbols but no rules of proof, so proofs cannot be checked in it.
 */
export type DialectName = 'lpl' | 'teller' | 'copi' | 'forallx' | 'logicbook' | (string & {});

export interface DialectNameAndVersion {
  name: DialectName;
  /** A number unless a string was given to `setDialect`. */
  version: string | number;
}

export interface DialectOption {
  /**
   * Use this dialect whatever the current one is, both now and whenever the result is written
   * or checked. Without it, the current dialect is used each time. Throws if there is no such
   * dialect.
   */
  dialect?: DialectName | DialectNameAndVersion;
}

export interface DialectInfo {
  name: DialectName;
  description: string;
  textbook: string;
}

export interface Symbols {
  [name: string]: string | boolean | undefined;
}

export interface ExpressionStringifyOptions {
  /**
   * Use the dialect's symbols. If `false`, use the symbols the expression was
   * written with. Defaults to `true`.
   */
  replaceSymbols?: boolean;
  /**
   * Use these symbols instead of the dialect's.
   */
  symbols?: Symbols;
}

/** A possible situation. Sentence letters are keys of the world itself: `{ A: true }`. */
export interface World {
  /** Without a domain, every universal is true and every existential and identity false. */
  domain?: unknown[];
  names?: Record<string, unknown>;
  /** Each extension is a list of tuples. A missing predicate is true of nothing. */
  predicates?: Record<string, unknown[][]>;
  /** The truth value of a sentence letter. A missing letter is false. */
  [sentenceLetter: string]: unknown;
}

export interface PredicateRef {
  name: string;
  arity: number;
}

export type SentenceType =
  | 'sentence_letter'
  | 'value'
  | 'predicate'
  | 'identity'
  | 'not'
  | 'and'
  | 'or'
  | 'arrow'
  | 'double_arrow'
  | 'nand'
  | 'nor'
  | 'universal_quantifier'
  | 'existential_quantifier'
  /** Matches any sentence, as `φ` does. */
  | 'expression_variable'
  /** `[a]` on its own, as the premise of a subproof. */
  | 'box';

export type TermType =
  | 'name'
  | 'variable'
  /** `a^` in Teller's notation. */
  | 'name_hat'
  /** Matches any term, as `α` and `τ` do. */
  | 'term_metavariable'
  /** Matches only a `name_hat`. */
  | 'term_metavariable_hat';

/** The parts of an expression. Which are present depends on `type`. */
export interface ExpressionParts<Part> {
  type: SentenceType | TermType | 'substitution';
  /** Operand of `not`, scope of a quantifier or left operand of a connective. */
  left?: Part | null;
  /** Right operand of a connective. */
  right?: Part | null;
  boundVariable?: Part;
  /** The terms of a `predicate` or `identity`. */
  termlist?: Part[];
  /** Name of a `predicate` or a term. */
  name?: string;
  /** Of a `sentence_letter` or `expression_variable`. */
  letter?: string;
  /** Of a `value` (`true` or `false`). */
  value?: boolean;
  /** The box in `[a]F(a)`. */
  box?: Part;
  /** The term in a `box`. */
  term?: Part;
  /** Substitutions written after an expression but not applied, as in `φ[α-->β]`. */
  substitutions?: Part[];
  /** Of a `substitution`. */
  from?: Part;
  /** Of a `substitution`. `null` in `φ[α-->null]`, which requires that `α` not occur. */
  to?: Part | null;
  /** The operator as it was written. Ignored when comparing expressions; not cloned. */
  symbol?: string;
  /** Position in the text. Ignored when comparing expressions; not cloned. */
  location?: { first_line: number; last_line: number; first_column: number; last_column: number };
}

/** An expression without methods. */
export interface ExpressionData extends ExpressionParts<ExpressionData> {}

/** What each metavariable stands for. The values have no methods. */
export interface MatchMap {
  [metavariable: string]: ExpressionData;
}

export interface MetaVariableNames {
  inExpression: string[];
  inBox: string[];
  inSub: { left: string[]; right: string[] };
}

/**
 * A parsed sentence, or a part of one: every part has these methods.
 * None of the methods changes the expression except `delExtraneousProperties` and
 * (depending on what `fn` does) `walk`.
 */
export interface DecoratedExpression extends ExpressionParts<DecoratedExpression> {
  /**
   * Call `fn` on every part, innermost first, ending with this expression. Returns this
   * expression. `fn` receives `null` for the `null` in `φ[α-->null]`.
   */
  walk(fn: (part: DecoratedExpression | null) => unknown): DecoratedExpression;
  /** Removes methods, symbols and locations from this expression, in place. */
  delExtraneousProperties(): ExpressionData;
  /** Ignores how the expressions were written (symbols, brackets, location). */
  isIdenticalTo(otherExpression: ExpressionData): boolean;
  clone(): DecoratedExpression;
  toString(options?: ExpressionStringifyOptions): string;
  listMetaVariableNames(): MetaVariableNames;
  listMetaVariableNamesAsList(): string[];
  /**
   * If this expression is an instance of `pattern`, returns what the metavariables stand for
   * (`{}` if there are none). Otherwise returns `false`. Substitutions in `pattern` are
   * optional: `F(a)` and `F(b)` both match `F(a)[a-->b]`.
   * @param matches What some metavariables already stand for. Not modified.
   */
  findMatches(pattern: ExpressionData, matches?: MatchMap): MatchMap | false;
  /** Replaces metavariables. Those missing from `matches` are left as they are. */
  applyMatches(matches: MatchMap): DecoratedExpression;
  /** Returns `null` if `[α-->null]` applies to something in which `α` occurs. */
  applySubstitutions(): DecoratedExpression | null;
  containsSubstitutions(): boolean;
  /** Every result of applying or not applying each substitution. */
  getAllSubstitutionInstances(): DecoratedExpression[];
  /** May contain duplicates. */
  getNames(): string[];
  getPredicates(): PredicateRef[];
  /** Sorted. May contain duplicates. */
  getSentenceLetters(): string[];
  getFreeVariableNames(): string[];
  /** The new expression contains this one (not a clone of it). */
  negate(): DecoratedExpression;
  convertToPNFsimplifyAndSort(): DecoratedExpression;
  /**
   * Both must already be in prenex normal form (see `convertToPNFsimplifyAndSort`).
   * `false` does not show that they are not logically equivalent.
   */
  isPNFExpressionEquivalent(other: ExpressionData): boolean;
  /** Throws on reaching an undefined name or free variable. Evaluation short-circuits. */
  evaluate(world: World): boolean;
}

export interface ProofStatus {
  /** `false` until the line has been verified. */
  verified: boolean;
  /** Empty if there is nothing to say. */
  getMessage(): string;
}

export interface ProofLine {
  type: 'line' | 'blank_line' | 'divider' | 'close_branch' | 'open_branch';
  /** Label used for citations, assigned by position if omitted. May include non-digits. */
  number: string;
  /** Position in the text, counting from 1. */
  lineNumberInSource: number;
  /** The block this line belongs to. */
  parent: Proof;
  /** Missing if this is not a `line`, or if the sentence cannot be parsed. */
  sentence?: DecoratedExpression;
  /** Why the sentence cannot be parsed. */
  sentenceErrors?: string;
  status: ProofStatus;
  /** Checks this step only. Cited steps need not verify. Always true for blanks and dividers. */
  verify(): boolean;
  /** Same as `status.getMessage()`. */
  getErrorMessage(): string;
  /** Not available on blank lines and dividers. */
  getRuleName?(): string;
  /** Not available on blank lines and dividers. */
  isPremise?(): boolean;
}

/** A proof, or a subproof within it. */
export interface Proof {
  type: 'block';
  content: (ProofLine | Proof)[];
  /** Missing for the whole proof. */
  parent?: Proof;
  /**
   * Uses the rules of the dialect given when parsing. If none was given, uses the current
   * dialect, which may have changed since. Checks the steps as a natural deduction,
   * even when parsed with treeProof. Does not check for a particular premise or goal.
   */
  verify(): boolean;
  /** Only call this after `verify`. (Before that, most mistakes are not listed.) */
  listErrorMessages(): string;
  /**
   * `lineNumber` is the position within this block, counting from 1, not the label in the
   * proof. Throws if there is no such line.
   */
  getLine(lineNumber: number): ProofLine;
  /** Leaves out premises which cannot be parsed. */
  getPremises(): DecoratedExpression[];
  /** `false` unless the last item is a line with a sentence which can be parsed. */
  getConclusion(): DecoratedExpression | false;
  /** The subproofs directly within this one. */
  getChildren(): Proof[];
  toString(options?: { treeProof?: boolean; numberLines?: boolean }): string;
  /** Writes and parses the proof, so returns an error message string if that fails. */
  clone(options?: ProofParseOptions): Proof | string;
  detachChildren(): { children: Proof[]; childlessProof: Proof };
}

export interface ProofParseOptions extends DialectOption {
  /** Allows duplicate labels. For tree verification use TreeProof.verify(). */
  treeProof?: boolean;
}

/** A parser generated by jison. */
export interface Parser {
  parse(text: string): unknown;
}

export interface FolApi {
  /**
   * Parse a sentence using the current dialect unless a dialect (or a parser) is supplied.
   * Throws on parse failure.
   */
  parse(text: string, options?: DialectOption | Parser): DecoratedExpression;
  /**
   * Parse with the built-in system parser (`awFOL`), regardless of the dialect, which only
   * affects how the expression is written. Throws on parse failure.
   */
  parseUsingSystemParser(text: string, options?: DialectOption): DecoratedExpression;
  /**
   * Change the global dialect used by parsing, stringification, and proof checking.
   * All the package's entry points share it. Throws if there is no such dialect
   * (or version), leaving the current one unchanged.
   */
  setDialect(name: DialectName | DialectNameAndVersion, version?: string | number): void;
  getCurrentDialectNameAndVersion(): DialectNameAndVersion;
  /** Lists only dialects in which proofs can be checked. */
  getAllDialectNamesAndDescriptions(): DialectInfo[];
  /** Throws if there is no such dialect. */
  getTextbookForDialect(name?: DialectName): string | undefined;
  getLanguageNames(): string[];
  getPredLanguageName(): string;
  /**
   * Get the active symbol table, or a named symbol table if provided.
   */
  getSymbols(): Symbols;
  getSymbols(name?: string): Symbols | undefined;
  symbols: Record<string, Symbols>;
  /**
   * Internal compatibility hook retained for older consumers.
   * It is reachable at runtime but not part of the stable public API.
   */
  _dialectManager?: unknown;
}

export interface ProofApi {
  /**
   * Parse proof text. Returns a decorated proof object on success, or an error message string
   * when the proof cannot be parsed. (A sentence or justification which cannot be parsed is
   * not an error here: it is reported when the proof is verified.)
   */
  parse(text: string, options?: ProofParseOptions): Proof | string;
}

/**
 * A tree proof as plain data. Use this for storing tree proofs.
 * Students' answers are stored in this format, so it must not change.
 */
export interface BareTreeProof {
  proofText: string;
  id?: string;
  depth?: number;
  children: BareTreeProof[];
}

/**
 * A node of a tree proof: some lines, plus the branches which start where they end.
 */
export interface TreeProof {
  proofText: string;
  id: string;
  depth: number;
  children: TreeProof[];
  parent?: TreeProof;
  /** Add a branch below this node. Returns the new node. */
  addChild(proofText: string): TreeProof;
  /** Add a branch alongside this node. Returns the new node. Throws at the root. */
  addSib(proofText: string): TreeProof;
  /** The children of this node's parent, including this node. */
  getSibs(): TreeProof[];
  /** Remove this node. Returns its parent. Throws at the root. */
  remove(): TreeProof;
  setProofText(proofText: string): TreeProof;
  clear(): TreeProof;
  /** Call `fn` on every node, children first. */
  walk(fn: (node: TreeProof) => unknown): void;
  getNodeLocator(): Record<string, TreeProof>;
  toBareTreeProof(): BareTreeProof;
  getFirstLineNumber(): number;
  getLastLineNumber(): number;
  /** The proof as text, with branches written as subproofs. */
  toSequent(): string;
  /** The parsed proof, or an error message string when it cannot be parsed. */
  toProofObject(): Proof | string;
  /** Checks steps so far, including any branch markers. Requires lpl or logicbook. */
  verify(): { isCorrect: boolean; errorMessages: string };
  /** A new tree proof using its dialect's symbols, or an error message string. */
  convertToSymbols(): TreeProof | string;
  /** The branch queries inspect markers only. Also check verify().isCorrect. */
  areAllBranchesClosed(): boolean;
  areAllBranchesClosedOrOpen(): boolean;
  hasOpenBranch(): boolean;
  getPremises(): DecoratedExpression[];
}

export interface TreeApi {
  /** Create a tree proof with one node. */
  makeTreeProof(proofText: string, options?: DialectOption): TreeProof;
  /**
   * Add methods to a bare tree proof. Modifies its argument in place and returns it.
   * The dialect is not stored in a bare tree proof, so needs to be given again here.
   */
  decorateTreeProof(treeProof: BareTreeProof, options?: DialectOption): TreeProof;
  /** Create a tree proof from text with branches written as subproofs. */
  fromSequent(text: string, options?: DialectOption): TreeProof | string;
  /** Convert a proof which was parsed with `{treeProof: true}`. */
  convertProofToTreeProof(proof: Proof): TreeProof;
  /** Does not modify its arguments. */
  areDistinctProofs(first?: BareTreeProof | null, second?: BareTreeProof | null): boolean;
}

export declare const fol: FolApi;
export declare const proof: ProofApi;
export declare const tree: TreeApi;
export declare const symbols: Record<string, Symbols>;

export declare function parse(text: string, options?: DialectOption | Parser): DecoratedExpression;
export declare function parseUsingSystemParser(text: string, options?: DialectOption): DecoratedExpression;
export declare function setDialect(name: DialectName | DialectNameAndVersion, version?: string | number): void;
export declare function getCurrentDialectNameAndVersion(): DialectNameAndVersion;
export declare function getAllDialectNamesAndDescriptions(): DialectInfo[];
export declare function getTextbookForDialect(name?: DialectName): string | undefined;
export declare function getLanguageNames(): string[];
export declare function getPredLanguageName(): string;
export declare function parseProof(text: string, options?: ProofParseOptions): Proof | string;
