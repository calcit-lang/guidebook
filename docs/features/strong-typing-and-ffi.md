# 强类型、多态与 Typed JS FFI

Calcit 以名义类型（nominal types）、trait 多态、无 `unwrap` 的显式错误处理与类型化 JS FFI 边界作为核心建模方式，让业务代码在编译期完成大部分校验，仅在外部宿主边界保留受控转换。

## 1. 名义类型：`defstruct` / `defenum` / `defunion`

- `defstruct` 在模块顶层定义带具名字段的名义结构体，通过构造器 `TypeName :field val` 直接创建。
- `defenum` 在模块顶层定义带变体标签的代数数据类型（ADT），通过 `EnumName :variant payload` 构造并用 `match` 穷尽分支。
- `defunion` 定义零包装的封闭联合类型（zero-wrapper closed union），成员值保持原样而无需额外包装盒，适合状态值、事件载荷或异构子集。

```cirru.no-run
defstruct Point (:x Number) (:y Number)

defenum Shape (:circle Number) (:rect Point)

let
    shape-score $ the (Fn Shape (-> Number))
      fn (s)
        match s
          (:circle r) (* r r)
          (:rect pt)
            + (:x pt) (:y pt)
  shape-score $ Shape :circle 3
```

封闭联合 `defunion` 可直接在类型签名中使用，并在 `match` 中按成员类型分派（常见于 Respo / Quatrefoil 的 `StateValue` 与 `DispatchTarget`）：

```cirru.no-run
defunion StateValue Bool Number String Tag $ List StateValue

defunion DispatchTarget Tag $ List Tag
```

## 2. 多态：`deftrait` / `defimpl` 与对象安全 `(Dyn T)`

行为抽象通过模块顶层的 `deftrait` 声明能力、`defstruct ... (:impls Trait)` 声明实现关系、`defimpl Type Trait` 提供具体方法实现。

对象安全的 trait 方法使用 `Self` 作为接收者类型（不额外引入自由泛型参数），因此可直接用于存在类型 `(Dyn TraitName)`，在集合或组件边界容纳异构实现：

- **Respo / Phlox / Quatrefoil**：场景节点、组件元素与状态对象通过 trait 暴露统一渲染或更新契约。
- **Corokia / Lilac-Parser**：解析器与组合子以 trait 定义输入/匹配协议，并在需要异构集合时通过 `(Dyn Parser)` 组合。

```cirru.no-run
deftrait RenderNode $ .render-text $ Fn Self (-> String)

defstruct Badge (:label String) (:impls RenderNode)

defimpl Badge RenderNode $ .render-text $ fn (self)
  str |badge: $ :label self

let
    render-all $ the (Fn (List (Dyn RenderNode)) (-> (List String)))
      fn (nodes)
        map nodes $ fn (n) (.render-text n)
  render-all $ []
```

## 3. 零 `unwrap` 的 `Option` 与 `Result`

业务代码应避免 `.unwrap` / `option:unwrap` / `result:unwrap`（在 `None` 或 `Err` 时直接 trap），优先使用显式分支与安全解构：

- `match`：显式处理 `(:some v)` / `(:none)` 或 `(:ok v)` / `(:err e)`。
- `.unwrap-or` / `.unwrap-or-else`：提供确定的默认值或惰性回退。
- `destruct-list`：返回 `ListDestruct<T>`，配合 `match` 处理 `(:some head tail)` 与 `(:none)`，避免越界索引或隐式 `nil`。

```cirru
let
    picked $ Some 42
    fallback $ .unwrap-or None 10
    head-val $ match
      destruct-list $ [] 1 2 3
      (:some x _xs) x
      (:none) 0
  +
    match picked
      (:some n) n
      (:none) 0
    + fallback head-val
```

在浏览器挂载点等必须存在的宿主入口，也应使用 `match` 搭配明确错误信息，而不是 `.unwrap`：

```cirru.no-run
ns app.example $ :require
  respo.dom :refer $ DomElement
  respo.ffi.browser :as browser

; :schema  Fn (-> DomElement) (:features :js-ffi)
defn mount-target ()
  match (browser/query-selector |.app)
    (:some el) el
    (:none) (raise "|Missing .app mount target")
```

## 4. Typed JS FFI：`:external-object`、`calcit.js/set!` 与共享宿主 Trait

在默认严格模式下，项目源码中不得在裸 `JsObject` 上直接写 `.-field` / `.!method` / `aget` / `js-get`。标准做法是为 JS 宿主对象定义 `deftrait` 并在其 FFI 元数据中声明 `:kind :external-object`（以及 `:names` 映射与 `:writable` 可写字段集合），随后在边界用 `js-cast` 或 `try-js-cast` 收窄：

```cirru.no-run
ns app.example $ :require $ js-ffi.shared :refer (JsRegExpHost)

let
    reset-and-test! $ the (Fn JsObject String (-> Bool) (:features :js-ffi))
      fn (raw text)
        let
            re $ js-cast raw JsRegExpHost
          calcit.js/set! (.-last-index re) 0
          .test re text
  , reset-and-test!
```

- 属性读取使用 `.-field`，类型化属性写入使用 `calcit.js/set! (.-field host) val`，方法调用使用 `.method`。
- 可空宿主返回值用 `(JsNullish T)` 声明，并立即通过 `js-nullish->option` 转为 `Option T`。

### `calcit-lang/js-ffi 0.2.58` 共享宿主 Trait

常见浏览器与 JS 运行时宿主无需在每个项目中重复声明，可直接复用 `calcit-lang/js-ffi` `0.2.58` 提供的共享 trait：

| Trait | 所属命名空间 | 用途 |
| --- | --- | --- |
| `JsReflectHost` | `js-ffi.shared` | `Reflect.get` / `Reflect.set` 等反射边界（配合 `js-ffi.shared/reflect-host`） |
| `JsRegExpHost` | `js-ffi.shared` | JS `RegExp` 的 `:source` / `:flags` / `:global` / `:last-index` 与 `.test` / `.exec` |
| `JsWeakMapHost` | `js-ffi.shared` | JS `WeakMap` 的 `.get` / `.set` / `.has` / `.delete` |
| `Canvas2DContextHost` | `js-ffi.browser` | HTML Canvas 2D 上下文属性（`:fill-style` / `:stroke-style` / `:line-width` 等）与绘图方法（`.save!` / `.restore!` 等） |

## 5. Calcit `0.85.0` 表达力特性

Calcit `0.85.0` 在不削弱静态类型与 Static Core 闭合审计的前提下，补齐了四项高频表层表达力特性：

### 5.1 统一泛型闭包标注：`(the (Fn ... (:generics ...)) $ fn ...)`

顶层定义通过 `:schema` 声明签名；局部闭包优先依赖双向类型推导，需要显式标注（包括携带 `:generics` 词法类型参数的泛型闭包）时，统一使用 `the` 包裹 `fn`，不再需要内嵌 `fn-type`：

```cirru
let
    id $ the (Fn T (-> T) (:generics T))
      fn (x) x
    pair-with $ the (Fn A B (-> (Tuple A B)) (:generics A B))
      fn (a b) ([] a b)
  assert= 42 (id 42)
  assert= |ok (id |ok)
  assert= ([] :k 1) (pair-with :k 1)
```

### 5.2 嵌套 `match` 模式与 `(:when guard)` 守卫

`match` 支持直接在分支模式中嵌套解构内部 `defenum` / `Option` / `Result`，并可在模式与分支体之间附带 `(:when pred)` 布尔守卫；带守卫的分支不会遮蔽后续无守卫兜底分支的穷尽性检查：

```cirru
defenum FetchOutcome (:ok (Option Number)) (:err String)

let
    describe $ the (Fn FetchOutcome (-> String))
      fn (out)
        match out
          (:ok (:some n)) (:when (> n 10)) (str |high: n)
          (:ok (:some n)) (str |low: n)
          (:ok (:none)) |empty
          (:err msg) (str |err: msg)
  assert= |high:25 (describe (FetchOutcome :ok (Some 25)))
  assert= |low:3 (describe (FetchOutcome :ok (Some 3)))
  assert= |empty (describe (FetchOutcome :ok None))
  assert= |err:timeout (describe (FetchOutcome :err |timeout))
```

### 5.3 `let` 与 `fn` 的 `[]` / `{}` 结构化解构

在 `let` 绑定左侧和 `fn` 参数列表中，可以直接使用 `([] ...)` 按位置解构定长元组/列表，使用 `({} field1 field2)` 按字段名解构静态已知的 `defstruct`：

```cirru
defstruct User (:name String) (:age Number)

let
    ([] first-v second-v) ([] 10 20)
    ({} name age) (User :name |Ada :age 36)
    sum-pair $ the (Fn (Tuple Number Number) (-> Number))
      fn (([] x y)) (&+ x y)
    format-user $ the (Fn User (-> String))
      fn (({} name age)) (str name |: age)
  assert= 30 (&+ first-v second-v)
  assert= |Ada:36 (str name |: age)
  assert= 30 (sum-pair ([] 12 18))
  assert= |Ada:36 (format-user (User :name |Ada :age 36))
```

### 5.4 纯归约与列表推导宏：`for-fold` 与 `for-list`

`for-fold` 与 `for-list` 在编译期展开为不可变尾递归 `loop`/`recur` 与 `foldl`，支持单/多累加器、`(:range n)` / `(:range start end)` / `(:range start end step)`、序列迭代 `(x xs)`、`(:let ...)`、`(:when pred)`、`(:while pred)` 以及多层嵌套：

```cirru
let
    stats $ for-fold ((sum 0) (cnt 0)) ((i (:range 1 6)) (:when (> i 2)))
      [] (&+ sum i) (&+ cnt 1)
    evens $ for-list ((i (:range 0 8)) (:when (= 0 (&number:rem i 2))))
      , i
    sums $ for-list ((x ([] 1 2)) (y ([] 10 20)))
      &+ x y
  assert= ([] 12 3) stats
  assert= ([] 0 2 4 6) evens
  assert= ([] 11 21 12 22) sums
```

## 限制

- `:external-object` trait 只描述宿主成员契约，运行时仍依赖宿主对象满足对应属性与方法签名。
- `(Dyn T)` 仅适用于对象安全的 trait 方法（方法仅量化 `Self`，不返回裸 `Self` 或引入额外自由泛型参数）。
