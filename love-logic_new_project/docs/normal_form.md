# Prenex normal form

Convert a sentence to prenex normal form, simplify it and put its parts in a standard order.

```coffee doctest
fol = require './fol'
fol.setDialect 'lpl'
write = (text) -> fol.parse(text).convertToPNFsimplifyAndSort().toString()
console.log write('not (A or not B)')
console.log write('B and not A') is write('not (A or not B)')   #=> true
console.log write('not exists x F(x)') is write('all y not F(y)')   #=> true
```

- All connectives other than `not`, `and` and `or` are replaced.
- Each quantifier is given its own variable. Free variables keep their names.
- Sentences with the same normal form are equivalent. But equivalent sentences can have different normal forms, such as `A` and `A or (A and B)`.
