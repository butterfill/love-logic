# Evaluation

Find out whether a sentence is true in a world.

```coffee doctest
fol = require './fol'
fol.setDialect 'lpl'
world =
  domain: [1,2]
  names: {a:1, b:2}
  predicates:
    P: [[1]]
    R: [[1,2]]
console.log "exists: #{fol.parse('exists x P(x)').evaluate world}"   #=> exists: true
console.log "all: #{fol.parse('all x P(x)').evaluate world}"   #=> all: false
console.log "relation: #{fol.parse('R(a,b)').evaluate world}"   #=> relation: true
```

A world has:
- `domain`: a list of objects
- `names`: which object each name refers to
- `predicates`: the extension of each predicate, as a list of tuples (even for predicates with one place, so `P: [[1],[2]]`)

Evaluation short-circuits. It throws if it reaches a name with no referent or a free variable.

Use simple IDs for domain elements when possible. The same comparison applies to identity, membership in the domain and the entries of predicate tuples. Arrays and plain records compare by content, ignoring symbol keys. A Node Buffer compares like a Uint8Array. Two distinct JavaScript maps or sets represent different objects even when they have identical entries.
