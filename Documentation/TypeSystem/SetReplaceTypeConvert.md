# SetReplaceTypeConvert

**`SetReplaceTypeConvert`** allows one to convert one [type](/Documentation/Types/README.md) (of, e.g.,
[`Multihistory`](/Documentation/Types/Multihistory/README.md)) into another:

```wl
SetReplaceTypeConvert[newType][object]
```

For example, one can convert an
[`AtomicStateSystem` multihistory](/Documentation/Types/Multihistory/AtomicStateSystem0.md) to a
[`TokenEventSystem` multihistory](/Documentation/Types/Multihistory/TokenEventSystem0.md):

<img src="/Documentation/Images/AtomicStateToTokenEventMultihistory.png"
     width="429.0"
     alt="
       In[] := SetReplaceTypeConvert[TokenEventSystem] @ Multihistory[... AtomicStateSystem v0 ...]
       Out[] = Multihistory[... TokenEventSystem v0 ...]
     ">

To convert to a specific version of a type, one can use the full type specification:

<img src="/Documentation/Images/AtomicStateToTokenEventMultihistoryVersioned.png"
     width="603.0"
     alt="
       In[] := SetReplaceTypeConvert[
         SetReplaceType[TokenEventSystem, 0]
       ] @ Multihistory[... AtomicStateSystem v0 ...]
       Out[] = Multihistory[... TokenEventSystem v0 ...]
     ">
