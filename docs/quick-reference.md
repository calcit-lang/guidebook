# Calcit 速查手册 (Quick Reference)

本页汇总 Calcit `0.85.0` 高频 CLI 命令、核心语法、静态类型系统、名义数据结构、集合方法、受检编解码以及跨后端脚本与 FFI 原语。

## 1. CLI 核心命令

```bash
# 直接运行与监听热重载（默认单次运行，-w 开启监听）
calcit
calcit -w --reload-fn app.main/reload!
calcit -q calcit.cirru -- --env prod

# 单文件可执行 Snapshot 脚本（带 #!/usr/bin/env -S calcit --script shebang）
calcit init --script tool.cirru
./tool.cirru --input data.edn
calcit --script tool.cirru -- --help

# 代码片段求值与项目上下文挂载
calcit -q eval 'assert= 3 (&+ 1 2)'
calcit eval --dep ./ 'app.main/helper 42'

# 严格静态检查、Typed Core IR / JS 排查与定义级 :tests 测试回放
calcit --check-only --all-defs --include-tests
calcit --check-only --all-defs --root-cause-only --include-schemas
calcit analyze typed-ir --def app.main/step --emit-js
calcit test --require-match

# 代码生成：Typed Core JS / Perceus WASM & WASI 0.3.1 Component
calcit js --emit-path dist/
calcit wasi calcit.cirru --emit-path target/wasi-cli
calcit wasm calcit.cirru --emit-path target/wasm-core

# 结构化查询、编辑、格式化与离线文档
calcit docs agents --contract
calcit query defs app.main --signatures
calcit query context app.main/main! --format edn
calcit tree show app.main/main!
calcit edit format
calcit docs search "format-cirru-edn-as"
```

Markdown 代码块校验（`calcit docs check-md`）与模式说明见 [CLI Options](./run/cli-options.md#markdown-code-checking)。

## 2. 基础语法、泛型 `the`、解构、纯归约与尾递归

`0.85.0` 统一了闭包与泛型标注 `(the (Fn ... (:generics ...)) $ fn ...)`，在 `let` / `fn` 中原生支持元组/列表 `([] ...)` 与结构体 `({} ...)` 解构，并提供编译期展开为尾递归的纯归约推导宏 `for-fold` 与 `for-list`；单值分派（枚举、嵌套、`(:when guard)`、字面量）统一使用 `match`，`cond` 仅用于多谓词/区间布尔条件：

```cirru
defstruct Point (:x Number) (:y Number)

let
    double $ the (Fn Number (-> Number))
      fn (x) (&* x 2)
    identity-fn $ the (Fn T (-> T) (:generics T))
      fn (x) x
    ([] a b) ([] 10 20)
    ({} x y) (Point :x 3 :y 4)
    manhattan $ the (Fn Point (-> Number))
      fn (({} x y)) (&+ x y)
    sum-even $ for-fold (acc 0) ((i (:range 0 6)) (:when (= 0 (&number:rem i 2))))
      &+ acc (double i)
    squares $ for-list ((i (:range 1 5)))
      &* i i
    fact $ the (Fn Number (-> Number))
      fn (n)
        loop
            k n
            acc 1
          if (<= k 1) acc $ recur (&- k 1) (&* acc k)
  assert= |ok (identity-fn |ok)
  assert= 30 (&+ a b)
  assert= 7 (&+ x y)
  assert= 7 (manhattan (Point :x 3 :y 4))
  assert= 12 sum-even
  assert= ([] 1 4 9 16) squares
  assert= 120 $ fact 5
```

## 3. 类型系统、名义结构与效应标注

| 类别 | 写法示例 | 说明 |
| --- | --- | --- |
| 基础与精确宽度标量 | `Bool`、`Number`、`Int32`、`UInt16`、`Float64`、`String`、`Tag`、`Buffer`、`Unit` | 无返回值使用 `Unit`（值 `&unit`），缺失值使用 `Option T` |
| 名义与复合容器 | `Endpoint`、`Option String`、`Result User String`、`List T`、`BufList T`、`Map Tag Number`、`Set Tag`、`Tuple Tag Number` | 名义类型统一在命名空间顶层以 `defstruct`、`defenum`、`defunion` 声明，使用直接构造器 |
| 函数、泛型与 Trait 约束 | `Fn (List T) (Fn T (-> U)) (-> (List U)) (:generics T U) (:where (T ToString))` | 顶层定义写在 `:schema`，局部闭包优先依赖双向推导，显式标注使用 `(the (Fn ...) $ fn ...)`（异步闭包可用 `(the Async $ fn () ...)`）；可选尾参数声明为 `Option T` |
| 多态擦除与效应边界 | `(Dyn ToString)`、`Any`、`(:features :state :io :js-ffi :pass)`、`(:open :decode)` | 显式追踪可变状态、宿主 I/O、JS 互操作及受审开放解码边界 |

```cirru
defstruct Endpoint (:host String) (:port Number 8080) (:tls? Bool false)
  :token $ Option String

defenum Health (:up (Option Number)) (:down String)

let
    ep $ Endpoint :host |127.0.0.1 :token $ Some |secret
    ep2 $ struct-with ep (:port 443) (:tls? true)
    check $ the (Fn Health (-> (Result Number String)))
      fn (h)
        match h
          (:up (:some latency)) (:when (< latency 100)) (Result :ok latency)
          (:up (:some _slow)) (Result :err |slow)
          (:up (:none)) (Result :err |no-sample)
          (:down reason) (Result :err reason)
  assert= 443 $ :port ep2
  assert= (Option :some |secret) (:token ep2)
  assert= 15 $ .unwrap-or
    check $ Health :up (Some 15)
    , -1
  assert= (Result :err |slow)
    check $ Health :up (Some 250)
  assert= (Result :err |no-sample)
    check $ Health :up None
```

## 4. 不可变集合、字符串与引用操作

| 类型 | 构造 | 常用读取与判断 | 常用转换与更新 |
| --- | --- | --- | --- |
| `List T` | `[] 1 2`、`range 5` | `.get i`、`.first`、`.last`、`.len`、`.empty?`、`.includes? v` | `.append v`、`prepend`、`assoc`、`.concat`、`.map`、`.filter`、`filter-map`、`.find-map`、`.chunks`、`.zip`、`.enumerate`、`.distinct`、`.fold`、`sort` |
| `Map K V` | `{} (:a 1)` | `.get k`、`.get-or k d`、`.contains-key? k`、`.len` | `.assoc k v`、`.dissoc k`、`merge`、`.merge-with`、`.map-values`、`.filter-values`、`.pick`、`.omit`、`filter-map-kv`、`keys` |
| `Set T` | `#{} :a :b` | `.includes? v`、`.len`、`.subset?`、`.superset?`、`.disjoint?` | `.include v`、`.exclude v`、`union`、`intersection`、`difference`、`.symmetric-difference` |
| `String` | `\|text`、`"\|a b"` | `.len`、`.includes? sub`、`.find-index sub`、`starts-with?`、`ends-with?` | `str`、`.trim`、`.split`、`.split-once`、`.repeat`、`.strip-prefix`、`.strip-suffix`、`&str:slice`、`&str:replace`、`parse-float` |
| `Ref T` | `atom v`、`defref` | `deref r`（或 `@r`） | `reset! r v`、`swap! r f` |

```cirru
let
    xs $ .append ([] 1 2 2 3) 4
    m $ ->
      {} (:a 1) (:b 2) (:c 3)
      .pick $ [] :a :c
      .map-values $ fn (v) (&* v 10)
    s $ .symmetric-difference (#{} :x :y) (#{} :y :z)
  assert= ([] 1 2 3 4) (.distinct xs)
  assert=
    {} (:a 10) (:c 30)
    , m
  assert= (#{} :x :z) s
```

## 5. Cirru EDN 与 JSON 类型化编解码

- **静态 Cirru EDN 一步往返**：`format-cirru-edn-as val T` 输出无 `%` 前缀的 `{}` / `::` / `(buf cafe01)` 标准单行 EDN，`try-parse-cirru-edn-as text T` 同时宽读静态写法与历史 `%{}` / `%::` 存档。
- **封闭外部值与动态解码**：未知结构文本使用 `edn:parse`（`Result EdnValue String`）或 `json:parse`（`Result JsonValue String`），再经 `try-decode-map-as` 解码为名义 `defstruct` / `defenum`。
- **强类型 JSON 一步往返**：`format-json-as val T` 与 `try-parse-json-as text T`。

```cirru
defenum JobState (:queued) (:done Number)

defstruct JobRecord (:id String) (:state JobState) (:digest Buffer)

let
    rec $ JobRecord :id |build-1 :state (JobState :done 42) :digest $ &buffer 0xca 0xfe 0x01
    edn-wire $ format-cirru-edn-as rec JobRecord
    json-list $ format-json-as ([] 10 20) (List Number)
  assert= "|{} (:digest (buf cafe01)) (:id |build-1) (:state (:: :done 42))" edn-wire
  assert= (Result :ok rec) (try-parse-cirru-edn-as edn-wire JobRecord)
  assert=
    Result :ok $ [] 10 20
    try-parse-json-as json-list $ List Number
```

## 6. 脚本宿主原语与跨后端 FFI 入口

- **三端脚本与 CLI 原语（Native / JS / WASI 0.3）**：`get-args`、`get-env`、`env-map`、`cwd`、`stdin-tty?`、`stdout-tty?`、`read-stdin-line`、`read-stdin-text`、`println` / `eprintln`、`quit!`、`unix-time-ms`、`monotonic-time-ms`、`wait-ms`、`secure-random-bytes` 以及 `FsPath`（`.read-text`、`.write-text!`、`.read-bytes`、`.write-bytes!`、`.read-dir`、`.walk-dir`）。
- **JavaScript FFI（`:features :js-ffi`）**：`defexternal`、`defexternal-union`、`js-cast` / `try-js-cast`、`to-js-dict`（配合 `calcit.core/JsDictScalar`）、`JsPromise T` + `calcit.js/js-await`、`try-js`、`JsNullish T` + `js-nullish->option`。
- **WASM / WASI Component 与 Native FFI**：WIT 组件边界使用 `defwasm-import` / `defwasm-export`；Native Rust 动态库边界使用 `&call-dylib-edn` 与异步 `NativeAsyncCapability`（`&call-dylib-edn-fn` / `ffi:task`）。

## 限制

- 用户代码禁止书写 `Nil` 类型注解、裸 `nil` 表达式、动态 `%{}` / `%::` 构造及用户侧 `defn` / `fn` 变长参数 `& args`。
- `format-cirru-edn-as` 与 `try-parse-cirru-edn-as` 不支持序列化可变引用 `Ref`（`atom`），持久化时应先解引用为纯值类型并在加载边界重新包装。
- `calcit wasm` 与 `calcit wasi` 要求入口可达定义全部通过 Static Core 闭合类型审计。
