# Cirru EDN 与类型化数据编解码

Cirru EDN 是 Calcit 原生的结构化数据交换格式。跨系统协议、配置文件与本地持久化优先使用编译期类型驱动编解码（`format-cirru-edn-as` / `try-parse-cirru-edn-as`）或封闭数据解析（`edn:parse` 配合 `try-decode-map-as`），在边界一步完成静态类型与运行时结构校验。

## 1. 编解码入口选型

| 场景 | API | 返回类型 | 目标后端 |
| --- | --- | --- | --- |
| 将闭合类型值一步序列化为无 `%` 前缀的静态标准单行 EDN | `format-cirru-edn-as val T` | `String` | Native / JS / WASI |
| 将静态标准 EDN 或历史名义存档解析为闭合类型 | `try-parse-cirru-edn-as text T` | `Result T String` | Native / JS / WASI |
| 解析未知结构的纯封闭 EDN 文本 | `edn:parse text` | `Result EdnValue String` | Native / JS / WASI |
| 将封闭 `EdnValue` 格式化为纯 EDN 文本 | `.to-edn v` / `edn:format v` | `String` | Native / JS / WASI |
| 将 `EdnValue`、`JsonValue` 或运行时 `Map` 解码为名义类型 | `try-decode-map-as val T` | `Result T String` | Native / JS / WASI |
| 将闭合类型值一步序列化为 JSON / 从 JSON 解析 | `format-json-as val T` / `try-parse-json-as text T` | `String` / `Result T String` | Native / JS / WASI |
| 将任意 Calcit 值转储为带运行时名义标签（`%{}`/`%::`）的调试快照 | `format-cirru-edn val` | `String` | Native / JS / WASI |

## 2. 字面量、集合与紧凑 Buffer 表示

Cirru EDN 支持标量（`nil`、`true`/`false`、有限数字、`|string` / `"|spaced string"`、`:tag`、`'symbol`）、不可变集合（`[]` 列表、`#{}` 集合、`{}` 映射）、紧凑二进制缓冲 `(buf cafe01)` 与语法引用 `quote`：

```cirru
let
    tags $ #{} :core :wasi
    nested $ {}
      :items $ [] 1 2 3
      :label "|demo string"
    raw-bytes $ &buffer 0xca 0xfe 0x01
  assert= 2 $ .len tags
  assert= (Option :some "|demo string") (.get nested :label)
  assert= "|buf cafe01" $ format-cirru-edn-as raw-bytes Buffer
  assert= (Result :ok raw-bytes) (try-parse-cirru-edn-as "|buf cafe01" Buffer)
```

字符串字面量支持 `\n`、`\t`、`\"` 与 `\\` 转义；语法树内部注释以 `(; ...)` 列表形式书写并在读取时忽略。`Buffer` 在 Native、JS 和 WASM/WASI 三端默认写出紧凑单叶子十六进制 `(buf cafe01)`（空缓冲为 `(buf)`），读取侧同时兼容 `(buf cafe01)`、`(buf |cafe01)` 与旧多叶子 `(buf ca fe 01)`。

## 3. 一步式静态 Cirru EDN 编解码（`format-cirru-edn-as` / `try-parse-cirru-edn-as`）

`format-cirru-edn-as` 与 `try-parse-cirru-edn-as` 共享编译期派生的 `DataShapeGraph`：

- **`defstruct`**：`format-cirru-edn-as` 写出干净的 `{}` tag-keyed Map，自动省略 `Option :none` 字段并将 `Option :some x` 直写为 `x`。`try-parse-cirru-edn-as` 同时宽读 `{}` 与历史 `%{} 'StructName` 存档（显式写出 `%{}` 时仍校验类型名匹配），自动补齐 `defstruct` 声明的字面量默认值并拒绝未知或重复字段。
- **`defenum` / `Option` / `Result`**：零载荷变体写出为 `:variant`，带载荷变体写出为 `(:: :variant p0 ...)`；读取侧同时兼容 `:variant`、`(:: :variant ...)`、`([] :variant ...)` 与历史 `(%:: 'EnumName 'variant ...)`。

```cirru
defenum LogLevel (:info) (:custom String)

defstruct EndpointConfig (:host String) (:level LogLevel) (:port Number 8080)
  :cert $ Option String
  :token Buffer

let
    cfg $ EndpointConfig :host |127.0.0.1 :level (LogLevel :custom |debug) :port 8080 :cert None :token $ &buffer 0xca 0xfe 0x01
    wire $ format-cirru-edn-as cfg EndpointConfig
    legacy "|%{} :EndpointConfig (:host |127.0.0.1) (:level (%:: :LogLevel :custom |debug)) (:token (buf ca fe 01))"
  assert= "|{} (:host |127.0.0.1) (:level (:: :custom |debug)) (:port 8080) (:token (buf cafe01))" wire
  assert= (Result :ok cfg) (try-parse-cirru-edn-as wire EndpointConfig)
  assert= (Result :ok cfg) (try-parse-cirru-edn-as legacy EndpointConfig)
```

## 4. 封闭 `EdnValue` 解析与 `try-decode-map-as`

对于外部未知结构的纯 EDN 数据，先用 `edn:parse` 解析为封闭枚举 `EdnValue`，再按模式匹配读取或交给 `try-decode-map-as` 解码为名义 `defstruct` / `defenum`（`EdnValue` 解码自定义 `defenum` 时统一支持 `:variant` 与 `([] :variant p0 ...)`）：

```cirru
defenum Role (:guest) (:member String)

defstruct Account (:id Number) (:role Role)

let
    parsed-edn $ edn:parse "|{} (:id 7) (:role ([] :member |ada))"
    decoded $ match parsed-edn
      (:ok doc) (try-decode-map-as doc Account)
      (:err err) (Result :err err)
  assert=
    Result :ok $ Account :id 7 :role $ Role :member |ada
    , decoded
```

## 5. Cirru 代码引用与 CLI 文件解析

需要在程序中处理 Cirru 语法树时，使用 `cirru-quote` 或 `.parse-cirru-list`（返回 `Result (List CirruNode) String`）：

```cirru
let
    q $ cirru-quote $ defn id (x) x
  assert= true $ .list? q
  assert= (Option :some 4)
    .map (.to-list q)
      fn (xs) (.len xs)
```

在命令行解析大型 EDN 文件或标准输入时，使用 `calcit cirru parse-edn`：

```bash
calcit cirru parse-edn --file calcit.cirru
cat calcit.cirru | calcit cirru parse-edn --file -
```

## 限制

- `edn:parse` 仅接受 `nil`、`bool`、有限 `number`、`string`、`tag`、`symbol`、`list`、`set`、`map` 这 9 种纯封闭 EDN 数据，遇到 `%{}`、`%::`、`::` 或 `quote` 时返回 `Result :err`。
- `format-cirru-edn-as` 与 `try-parse-cirru-edn-as` 在编译期以 `E_CODEC_DERIVE` 拒绝 `Dynamic`、`FfiResource` 与可变引用 `Ref`（`atom`），`format-cirru-edn-as` 同时拒绝 `Unit`、`Option (Option T)`、`Option Nil` 及同形状歧义 `Union`。
- `Map` 与 `Set` 的文本格式化顺序仅用于生成稳定的可读输出，业务代码不应将其当作有序集合契约。
- WASM/WASI 的类型化 EDN 解码要求 `Tag` 已在编译模块中出现，运行时全新的动态标识符应使用 `String` 字段。
