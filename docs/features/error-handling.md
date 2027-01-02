# Error Handling

Calcit models recoverable errors explicitly with `Result<T, E>`, `Option<T>`, `match`, and early-return `let?` / `let-some?` pipelines (user-side `try` was retired in `0.65.0`; JS host exceptions are caught at `:js-ffi` boundaries with `try-js`). `raise` is reserved for unrecoverable traps.

## Quick Recipes

- **Return Result**: `Result :ok value` / `Result :err |reason`
- **Early-return Pipeline**: `let? ((x (step1)) (y (step2 x))) (Result :ok y)`
- **Pattern Match**: `match res ((:ok v) ...) ((:err e) ...)`
- **Unrecoverable Trap**: `raise |unreachable`

## Returning `Result` and Composing with `let?`

```cirru
let
    safe-div $ the (Fn Number Number (-> (Result Number String)))
      fn (a b)
        if (= b 0)
          Result :err |division-by-zero
          Result :ok (/ a b)
    compute $ the (Fn Number Number (-> (Result Number String)))
      fn (a b)
        let?
            q $ safe-div a b
          Result :ok (&+ q 1)
  assert= (Result :ok 6) (compute 10 2)
  assert= (Result :err |division-by-zero) (compute 10 0)
```

## Validating with `let?` Guards (`:when`)

```cirru
let
    validate-age $ the (Fn Number (-> (Result Number Tag)))
      fn (n)
        let?
            :when (>= n 0) :negative-age
            :when (<= n 150) :unrealistic-age
          Result :ok n
  assert= (Result :ok 25) (validate-age 25)
  assert= (Result :err :negative-age) (validate-age -5)
  assert= (Result :err :unrealistic-age) (validate-age 200)
```

## Using Custom Enums for Typed Results

Instead of exceptions, idiom Calcit code often uses a `Result` enum to represent success/failure without throwing:

```cirru
defenum AppResult (:ok Number) (:err String)

let
    safe-compute $ the (Fn Number (-> AppResult))
      fn (x)
        if (> x 0)
          AppResult :ok (* x 10)
          AppResult :err |negative-input
    handle $ the (Fn AppResult (-> String))
      fn (r)
        match r
          (:ok v) (str-spaced |result: v)
          (:err msg) (str-spaced |failed: msg)
  assert= "|result: 50" (handle (safe-compute 5))
  assert= "|failed: negative-input" (handle (safe-compute -1))
```

This pattern avoids exceptions entirely and keeps error handling explicit in the type system.

## Assertions

`assert` and `assert=` raise errors during preprocessing/testing:

```cirru.no-check
; assert a condition is true
assert (> x 0) |expected-positive

; assert two values are equal
assert= (+ 1 2) 3
```

`assert-type` checks type at preprocessing time:

```cirru.no-check
; assert x is a number before using it
assert-type x :number
```

## Notes

- `raise` accepts any value that can be converted to a string. String literals and tags work best.
- Raising maps or complex data structures may produce unexpected results — use the Result enum pattern for structured error data.
- `try` always produces a value: either the result of the body, or the result of the handler.
- `assert` / `assert=` are for development-time invariants. They generate warnings (not runtime errors) during static analysis.

## See Also

- [Enums](enums.md) — Result/Option patterns for typed error handling
- [Static Analysis](static-analysis.md) — `assert-type`, type hints
- [Common Patterns](common-patterns.md) — defensive programming examples
