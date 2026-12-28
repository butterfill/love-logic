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

`evaluate` throws if a name has no referent or a variable is free.
