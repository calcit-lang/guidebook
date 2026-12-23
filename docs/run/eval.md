# Run in Eval mode

`calcit eval` 用于在命令行快速编译并求值一段 Cirru 表达式、验证静态类型推导或检查宏展开结果。

```bash
calcit eval 'println "|hello calcit"'
calcit -q eval '+ 1 2 3 4'
```

当片段包含多行代码或需要避免 Shell 引号转义时，可直接传入多行字符串，或通过 `--stdin` 从标准输入管道读取（位置代码参数与 `--stdin` 二选一）：

```bash
echo '-> (range 5) (.map inc)' | calcit -q eval --stdin

calcit -q eval '
-> (range 6)
  .map $ fn (x) (&* x x)
'
```

## 显式加载项目与外部模块（`--dep`）

`calcit eval` 默认在仅含 `calcit.core` 的独立上下文中运行。需要调用当前项目或外部模块中的定义时，通过可重复的 `--dep` 显式挂载 Snapshot 文件或模块目录（以 `/` 结尾时自动读取其中的 `calcit.cirru`）：

```bash
# 在项目根目录加载当前项目定义（不自动执行项目的 init-fn 或 reload-fn）
calcit eval --dep ./ 'app.schema/Store :states ({})'

# 等价地显式指定 Snapshot 文件
calcit eval --dep ./calcit.cirru 'app.schema/Store :states ({})'
```

注意位置参数 `calcit calcit.cirru eval '<expr>'` **不会**把该 Snapshot 自动加入 `eval` 依赖；验证项目上下文时应实际调用项目定义，而不只测试 `range` 等内置函数。

当代码片段的第一条表达式为 `ns` 时，其 `:require` 导入规则会合并进片段命名空间（`:require` 与 `:refer` 使用无前导 `[]` 的 Cirru 语法列表）：

```bash
calcit eval --dep ~/.config/calcit/modules/respo.calcit/ '
ns app.demo $ :require
  respo.util.format :refer $ hsl

hsl 200 80 50
'
```

`--dep` 负责加载模块定义，`ns ... :require` 负责在片段内引入符号缩写，被加载模块默认入口上的 `:type-slots` 也会自动继承到 `eval` 上下文。

## `calcit eval --dep ./` 与 `calcit --script` 的分工

- **一次性探查选 `calcit eval --dep ./`**：适合在开发或排错时验证单个表达式、断言类型或测试项目辅助函数，无需触发应用主入口。
- **可复用脚本选 `calcit --script`**：需要接收命令行参数、带 `#!/usr/bin/env -S calcit --script` shebang 直接执行并纳入 `query` / `edit` / `tree` / `test` 维护的工具脚本，使用 `calcit init --script tool.cirru` 创建并以 `calcit --script tool.cirru <args...>` 运行。

在 `eval` 与独立脚本中均可直接调用三端一致的宿主环境原语：`cwd`（当前工作目录）、`env-map`（环境变量 `Map String String`）、`stdin-tty?`、`stdout-tty?`（终端检测）以及 `read-stdin-line`（单行标准输入读取，EOF 返回 `Option :none`）：

```bash
calcit -q eval 'println (cwd) (stdout-tty?)'
```

## 在 Eval 中进行类型检查与名义声明

`calcit eval` 执行与正式构建一致的严格预处理和类型检查；任何类型不匹配或未消解告警都会阻断执行并返回非零退出码。类型名使用 `Number`、`String`、`List` 等大写名义标识符：

```bash
# 类型匹配，正常输出 1
calcit -q eval 'let ((x 1)) (assert-type x Number) x'

# 类型不匹配，在预处理期直接报错退出
calcit eval 'let ((x 1)) (assert-type x String) x'
```

在片段中声明临时 `defstruct`、`defenum` 或 `defunion` 时，须放在片段顶层（紧跟可选的 `ns` 之后），不能写在 `let` 或 `fn` 内部：

```bash
calcit -q eval '
defstruct Point (:x Number) (:y Number)

let
    p $ Point :x 3 :y 4
  &+ (:x p) (:y p)
'
```

## 常见语法要点与排错

- **顶层不加额外括号**：Cirru 一行本身即一次调用，写 `calcit eval 'range 3'`，不要写成 `'(range 3)'`。
- **`let` 绑定成对书写**：绑定列表必须是成对形式 `let ((x 1) (y 2)) (&+ x y)`。
- **末尾返回单个变量**：在 `let` 或 `fn` 末尾直接返回变量名或字面量时加前导逗号（如 `, acc`），避免单符号行被当作零参函数调用。
- **查看完整错误栈与内置示例**：运行报错后可检查 `.calcit/error.cirru` 获取详细栈信息；查询函数用法示例可运行：

```bash
calcit query def calcit.core/let --only examples
calcit query def calcit.core/format-cirru-edn-as --only examples
```

Markdown 文档中批量校验代码块（`calcit docs check-md`）的用法见 [CLI Options](./cli-options.md#markdown-code-checking)。

## 限制

- `calcit eval` 面向单次片段编译与执行，不支持 `-w` / `--watch` 热重载监听模式。
- 片段中的 `defstruct`、`defenum`、`defunion` 必须声明在顶层，局部作用域内的名义类型声明会报 `E_STATIC_CORE_BOUNDARY`。
- `--dep` 不会加载已退役的旧 `compact.cirru` 文件名，旧模块须先迁移为 `calcit.cirru`。
