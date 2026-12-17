# Properties

Properties allow one to extract data from [`Multihistory`](/Documentation/Types/Multihistory/README.md) objects:

- [`TokenEventGraph`](TokenEventGraph.md) &mdash; the graph of all tokens and events

A property can be used either as an operator, `Property[args][multihistory]`, or as a function,
`Property[multihistory, args]`.

The list of properties can be obtained with
[`$SetReplaceProperties`](/Documentation/TypeSystem/$SetReplaceProperties.md).
