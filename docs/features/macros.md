# Macros

Calcit macros transform syntax trees before preprocessing and static analysis. A `defmacro` returns lists, symbols, and literals that form the expanded Calcit code:

## Quick Recipes

- **Define**: `defmacro my-macro (x) ...`
- **Template**: `quasiquote $ if ~x ~y ~z`
- **Splice**: `~@xs` to unpack a list into the template
- **Fresh Symbols**: `gensym |name` or `with-gensyms (a b) ...`
- **Local Bindings**: `&let (v ~item) ...`

```cirru
defmacro noted (x0 & xs)
  if (empty? xs) x0
    last xs
```

A normal way to use macro is to use `quasiquote` paired with `~x` and `~@xs` to insert one or a span of items. Also notice that `~x` is internally expanded to `(~ x)`, so you can also use `(~ x)` and `(~@ xs)` as well:

```cirru.no-check
defmacro unless (condition & body)
  quasiquote $ if ~condition &unit (do ~@body)
```

To create new variables inside macro definitions, use `(gensym)` or `(gensym |name)`:

```cirru.no-check
defmacro double-eval-safe (expr)
  &let
    v (gensym |v)
    quasiquote
      &let (~v ~expr)
        &+ ~v ~v
```

For macros that need multiple fresh symbols, use `with-gensyms` from `calcit.core`:

```cirru
defmacro swap! (a b)
  with-gensyms (tmp)
    quasiquote
      let ((~tmp ~a))
        reset! ~a ~b
        reset! ~b ~tmp
```

Macro behavior follows Calcit syntax-tree, namespace, hygiene, and type-checking rules; inspect expansions rather than assuming another language's macro semantics.

### Macros and Static Analysis

Macros expand before type checking, so generated code is validated:

```cirru.no-check
defmacro assert-positive (x)
  quasiquote
    if (< ~x 0)
      raise "|Value must be positive"
      ~x

; After expansion, type checking applies to generated code
; :schema -> quote $ Fn Number (-> Number)
defn process (n)
  assert-positive n  ; Macro expands, then type-checked
```

### Built-in Expressiveness Macros

- **`let?` / `let-some?`**: Early-return pipelines for `Result<T, E>` and `Option<T>` (expand to Static Core `match` + `&let`).
- **`for-fold` / `for-list`**: Pure tail-recursive reduction and list comprehensions with `(:range ...)`, sequence iteration, `:let`, `:when`, `:while`, and destructuring.
- **`let` / `fn` destructuring**: Native `([] a b)` tuple/list and `({} field1 field2)` struct destructuring.
- **`the`**: Unified value, closure `(the (Fn ...) $ fn ...)`, and async `(the Async $ fn () ...)` type annotation.
- **`match` vs `cond`**: Use `match` for enum, nested, `(:when guard)`, and literal (`:tag`, `|str`, `number`, `bool`, `_`) dispatch; use `cond` only for multi-predicate/range boolean conditions.

**Important**: Macro-generated functions (like loop's `f%`) are automatically excluded from certain static checks (e.g., recur arity) to avoid false positives. Functions with `%`, `$`, or `__` prefix are treated as compiler-generated.

### Best Practices

- **Use gensym for local variables**: Prevents name collision
- **Keep macros simple**: Complex logic belongs in functions
- **Document macro behavior**: Include usage examples
- **Test macro expansion**: Use `macroexpand-all` to verify output
- **Avoid side effects**: Macros should only transform syntax

### Debug Macros

Use `macroexpand-all` for debugging:

```
$ calcit eval 'println $ format-to-cirru $ macroexpand-all $ quote $ let ((a 1) (b 2)) (+ a b)'

&let (a 1)
  &let (b 2)
    + a b

```

`format-to-cirru` and `format-to-lisp` are 2 custom code formatters:

```
$ calcit eval 'println $ format-to-lisp $ macroexpand-all $ quote $ let ((a 1) (b 2)) (+ a b)'

(&let (a 1) (&let (b 2) (+ a b)))
```

`macroexpand`, `macroexpand-1`, and `macroexpand-all` also print the expansion chain on stderr when nested macros are involved (for example `m1 -> m2 -> m3`). This is useful when a call site expands through helper macros before reaching final syntax.

The syntax `macroexpand` only expand syntax tree once:

```
$ calcit eval 'println $ format-to-cirru $ macroexpand $ quote $ let ((a 1) (b 2)) (+ a b)'

&let (a 1)
  let
      b 2
    + a b
```
