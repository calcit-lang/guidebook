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

## 限制

- `:external-object` trait 只描述宿主成员契约，运行时仍依赖宿主对象满足对应属性与方法签名。
- `(Dyn T)` 仅适用于对象安全的 trait 方法（方法仅量化 `Self`，不返回裸 `Self` 或引入额外自由泛型参数）。
