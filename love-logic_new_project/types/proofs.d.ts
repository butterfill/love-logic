import type { Proof, ProofApi, TreeApi } from './index';

export declare const proof: ProofApi;
export declare const tree: TreeApi;
export declare function parseProof(text: string, options?: unknown): Proof | string;
