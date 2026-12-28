# awfol.js Developer Guide

**awfol** is a JavaScript library for parsing, evaluating, and verifying First-Order Logic (FOL) sentences and natural deduction proofs. It supports multiple textbook dialects (such as *Language, Proof and Logic*, *forall x*, and *The Logic Book*).

## 1. Setup & Initialization

### Importing
The package is ESM only and includes TypeScript declarations.

```typescript
import { fol, proof } from '@butterfill/awfol';
```

### Setting the Dialect
Before parsing, select a dialect. (Or specify one each time: `fol.parse(text, { dialect: 'teller' })`, and likewise for `proof.parse`. It is then used for everything done with the result.) This determines the parser syntax (e.g., `&` vs `∧`), the output symbols, and the specific proof rules applied during verification.

**Available Dialects:** `lpl` (default), `forallx`, `teller`, `logicbook`.

```typescript
// Set dialect to 'Language, Proof and Logic'
fol.setDialect('lpl');

// Or 'forall x'
// fol.setDialect('forallx');
```

---

## 2. Working with FOL Sentences

The `fol` namespace handles parsing, evaluation, and AST manipulation.

### Parsing
Convert a string into an Expression object (AST).

```typescript
try {
  // Dialect-specific syntax is required here
  const expr = fol.parse('exists x (Cube(x) and Large(x))');
  
  // Convert back to string (uses dialect symbols, e.g., ∃x (Cube(x) ∧ Large(x)))
  console.log(expr.toString());
} catch (e) {
  console.error("Syntax error:", e.message);
}
```

### The Expression Object
The parsed object contains the AST structure (`type`, `left`, `right`, `quantifier`, etc.) and several utility methods attached at runtime:

| Method | Description |
| :--- | :--- |
| `.toString({ replaceSymbols: boolean })` | Returns the string representation. If `replaceSymbols` is false, keeps original ASCII input. |
| `.clone()` | Returns a deep copy of the expression. |
| `.getFreeVariableNames()` | Returns an array of variables not bound by a quantifier. |
| `.getSentenceLetters()` | Returns used sentence letters (e.g., `['P', 'Q']`). |
| `.negate()` | Returns a new expression wrapping the current one in a negation. |
| `.convertToPNFsimplifyAndSort()` | Returns a normalized Prenex Normal Form version. |

### Evaluation (Possible Worlds)
You can check if a sentence is true in a specific "Situation" (Model).

**Situation Structure:**
1.  **domain**: Array of objects (usually numbers).
2.  **names**: Map of constant names to domain objects.
3.  **predicates**: Map of predicate names to an *Extension* (an array of tuples representing truth).

```typescript
const situation = {
  domain: [1, 2, 3],
  names: {
    a: 1, 
    b: 2
  },
  predicates: {
    // "Cube" is true for object 1
    Cube: [[1]], 
    // "Larger" is true for (1, 2)
    Larger: [[1, 2]] 
  }
};

const sentence = fol.parse('Cube(a) and Larger(a, b)');
const isTrue = sentence.evaluate(situation); // true
```

---

## 3. Pattern Matching & Substitution

The library allows you to treat logic sentences as patterns using meta-variables.

*   **Expression Variables:** `φ`, `ψ`, `χ` (match any sub-formula).
*   **Term Variables:** `α`, `β`, `τ` (match names or variables like `a`, `x`).

```typescript
// Define a pattern: Double Negation
const pattern = fol.parse('not not φ');

// Define a candidate
const candidate = fol.parse('not not (A and B)');

// Check for match
const matchMap = candidate.findMatches(pattern);

if (matchMap) {
  // matchMap.φ is the expression (A and B).  It has no methods, so to display it:
  console.log("Matched content:", fol.parse('φ').applyMatches(matchMap).toString());
} else {
  console.log("Did not match pattern");
}
```

---

## 4. Proof Verification (Fitch Style)

The `proof` namespace parses and verifies Fitch-style natural deduction proofs.

### Proof Syntax
Proofs are formatted text strings.
*   **Line numbers**: `1.`, `2.` (optional, but recommended).
*   **Justifications**: Comments starting with `//` or extra whitespace.
*   **Subproofs**: Indicated by indentation or `|` bars.
*   **Dividers**: `---` separates premises from the rest of the block.

**Example Proof Text:**
```text
| A and B           // premise
|---
| A                 // and elim 1
| B                 // and elim 1
| B and A           // and intro 4,3
```

### Parsing and Verifying

```typescript
const proofText = `
1. P -> Q      // premise
2. P           // premise
3. Q           // arrow elim 1, 2
`;

// 1. Parse the proof
// NOTE: Returns a Proof object OR an error string if parsing fails.
const result = proof.parse(proofText);

if (typeof result === 'string') {
  console.error("Parse Error:", result);
} else {
  const myProof = result;

  // 2. Verify the logic
  const isValid = myProof.verify();

  if (isValid) {
    console.log("Proof is valid!");
  } else {
    console.log("Proof is invalid.");
    // Get specific error messages (e.g., "Line 3: justification incorrect")
    console.log(myProof.listErrorMessages());
  }
}
```

### Inspecting the Proof Structure
The `Proof` object is a recursive structure (Blocks contain Lines or Blocks).

*   `myProof.getPremises()`: Returns array of `fol.Expression`.
*   `myProof.getConclusion()`: Returns `fol.Expression` or `false`.
*   `myProof.getLine(n)`: Gets the line object at 1-based index `n`.

### Dialect Sensitivity
The verifier strictly enforces the rules of the active dialect.
*   **LPL**: Uses "Intro/Elim".
*   **LogicBook**: Uses "D" (Decomposition).
*   **Teller**: Uses "I/E" and specific names like `weakening`.

Call `fol.setDialect(...)` before parsing proofs, or specify the dialect: `proof.parse(text, { dialect: 'teller' })`.

---

## 5. Troubleshooting

**1. "unknown dialect ..."**
There is no dialect with that name. See the list of available dialects above.

**2. `proof.parse` returning a string**
Unlike `fol.parse` (which throws Errors), `proof.parse` returns the error message string directly on failure. Always check the type of the return value.

**3. "Variable x is not bound" during evaluation**
In `fol.evaluate`, free variables (like `Cube(x)`) cannot be evaluated directly. The formula must be a sentence (no free variables) or you must bind them manually in the logic (not exposed in high-level API).

**4. Symbol mismatches**
If `toString()` outputs `&` but you expected `∧`, check your dialect.
*   LPL: `∧`, `→`
*   forallx: `&`, `→`
*   Teller: `&`, `⊃`