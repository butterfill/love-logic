import type { Proof, ProofApi, ProofParseOptions, TreeApi } from './index';

export declare const proof: ProofApi;
export declare const tree: TreeApi;
export declare function parseProof(text: string, options?: ProofParseOptions): Proof | string;
