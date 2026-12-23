# CLI Options

Calcit CLI 统一提供项目运行、独立 Snapshot 脚本执行、静态类型检查、测试回放、JavaScript / WASM / WASI 编译以及结构化源码查询与编辑能力。查看当前二进制支持的完整参数可使用：

```bash
calcit --help
calcit <subcommand> --help
```

## 常用顶层选项与子命令

```bash
Usage: calcit [options] [<input>] [<command>] [<args>]
```

核心顶层选项：

- `<input>`：Snapshot 源文件，默认为 `calcit.cirru`。
- `-w` / `--watch`：启用文件监听与热重载（默认行为为单次执行后退出）。
- `-q` / `--quiet`：抑制 stderr 上的运行时启动与耗时横幅，保留错误、告警与程序自身 `eprintln` 输出。
- `--script`：以独立脚本模式运行 Snapshot，自动隐含 `--quiet`，并将 `<input>` 之后的所有参数原样传给 `get-args`。
- `--entry <entry>`：选择 `calcit.cirru` 中 `:entries` 下的命名入口（默认 `default`）。
- `--check-only`：仅执行静态预处理、类型检查与目标后端 IR 校验，不运行代码或写出构建产物。
- `--all-defs` / `--keep-going` / `--include-tests` / `--summary-only` / `--root-cause-only` / `--include-schemas`：配合 `--check-only` 扩大检查范围或控制批量诊断输出。
- `--emit-path <dir>`：指定代码生成输出目录（默认为 `js-out/`）。
- `--init-fn <ns/def>` / `--reload-fn <ns/def>`：覆盖入口的启动函数或热重载回调。
- `--reload-libs`：热重载期间强制重新加载依赖库 Snapshot。
- `--watch-dir <dir>`：附加监听静态资源目录变动。
- `--disable-stack`：在错误输出中省略详细调用栈。
- `-v` / `--version`：仅输出版本号。

核心子命令：

- `init`：初始化项目 Snapshot 或带 shebang 的可执行单文件脚本（`calcit init --script`）。
- `js`：通过 Typed Core IR 生成 ES Module JavaScript 代码。
- `wasm` / `wasi`：通过 Perceus RC 后端生成 WebAssembly core module 或 WASI 0.3.1 Component。
- `test`：运行挂载在定义上的 `:tests` 测试块（支持跨后端回放）。
- `eval`：编译并单次求值 Cirru 代码片段（配合 `--dep` 加载项目或模块上下文）。
- `query` / `tree` / `edit` / `cursor` / `config`：结构化检索与原子修改 Snapshot。
- `fix` / `analyze`：编译器指导型源码迁移与静态类型/依赖分析。
- `docs` / `cirru` / `ffi`：内嵌离线文档与 Markdown 代码块校验、Cirru 语法转换、FFI 接口导出。
- `ir`：导出编译器调试用 `program-ir.cirru` 或阅读工具使用的 `--sources-only` 元数据。

## 运行模式与独立 Snapshot 脚本（`--script` / `-q` / `--` / `init --script`）

`calcit` 与 `calcit js` 默认均为**单次执行**，需要持续监听文件变更时显式传入 `-w` 或 `--watch`：

```bash
calcit
calcit -w --reload-fn app.main/reload!
```

单文件 Snapshot 可直接作为独立命令行脚本使用，同时完整保留 `query`、`edit`、`tree`、`test` 与 `--check-only` 结构化工具链能力：

```bash
# 生成带 #!/usr/bin/env -S calcit --script shebang 与可执行权限的紧凑 Snapshot 脚本
calcit init --script hello.cirru

# 直接运行可执行脚本，或显式通过 --script 运行；脚本路径后的参数全部原样传入 get-args
./hello.cirru --env prod -n 3 --help
calcit --script hello.cirru --env prod -n 3 --help

# 普通直接运行模式下，结合 -q 静默横幅并用 -- 透传参数给 get-args
calcit -q calcit.cirru -- --env prod
```

脚本运行与宿主能力要点：

- **Shebang 与权限保留**：所有 Snapshot 写回命令（`edit format`、`edit`、`tree`、`cursor`、`fix`）都会保留首行 `#!` shebang 与可执行权限位。
- **独立模块缓存解析**：无同级 `deps.cirru` 的独立 Snapshot 可在 `:modules` 中直接写版本坐标 `<owner>/<repo>@<ref>`（或 `<owner>/<repo>@<ref>/<subfile>`），直接从全局不可变缓存 `~/.config/calcit/module-caches/`（可通过 `caps download <owner>/<repo>@<ref>` 预拉取）或全局模块目录 `~/.config/calcit/modules/` 加载依赖。
- **跨后端脚本宿主原语**：Native、JavaScript 与 WASI 0.3 统一提供 `cwd`（当前工作目录 `String`）、`env-map`（环境变量 `Map String String`）、`stdin-tty?`、`stdout-tty?`（交互终端检测 `Bool`）和 `read-stdin-line`（逐行读取标准输入，遇到 EOF 返回 `Option :none`），配合 `get-args`、`get-env`、`read-stdin-text`、`quit!` 与 `FsPath` 构建跨端脚本。

## 静态检查与定义级测试（`--check-only` / `test`）

严格类型诊断（包括未特化的动态方法分派与函数参数数量校验）默认始终开启：

```bash
# 检查当前入口可达闭包
calcit --check-only

# 检查项目全部命名空间定义及其挂载的 :tests 代码块
calcit --check-only --all-defs --include-tests

# 折叠下游级联错误，仅聚焦根因并附带相关定义签名
calcit --check-only --all-defs --root-cause-only --include-schemas

# 运行定义挂载的 :tests，并要求至少命中一条测试（防止过滤拼写错误导致零测试通过）
calcit test --require-match
calcit test app.main/parse-args --backend native --require-match
calcit test --backend all --entry default --require-match
```

## Snapshot 规范化（`calcit edit format`）

`calcit edit format` 以规范格式写回 `calcit.cirru` 并按单一事实来源收敛冗余配置：

- 当入口已声明 `:target` 且其运行模式与默认推导一致（`:browser` / `:node` → `:js`，`:native` / `:wasm` → `:native`）时，自动省略冗余 `:mode`。
- 当同级存在 `deps.cirru` 时，自动从入口 `:modules` 中精简已被 `:dependencies` 覆盖的外部模块项，保留本地 `./*.cirru`、自定义子入口、仅在 `:dev-dependencies` 中声明的模块以及带 `@` 的版本坐标。

## JS Codegen Options

`calcit js`（以及 `:mode :js` 或 `:target :browser` / `:node` 入口）通过统一的 Typed Core IR 生成 ES Module `.mjs` 文件：

```bash
# 输出到默认 js-out/ 或自定义目录
calcit js
calcit js --emit-path dist/

# 监听模式持续编译 JS
calcit js -w --emit-path dist/

# 仅执行完整的 Typed Core JS 边界校验与代码生成预演，不写磁盘文件
calcit calcit.cirru js --check-only --all-defs
```

## WASM 与 WASI 编译（`calcit wasm` / `calcit wasi`）

`calcit wasm` 与 `calcit wasi` 共享 Perceus 引用计数线性内存后端：

- `calcit wasm`：生成面向浏览器或嵌入式宿主的独立 core module（支持 `--boundary component` 输出供组件工具链封装的 Canonical ABI 核心模块）。
- `calcit wasi`：默认生成 WASI 0.3.1 `wasi:cli/command` Component（亦支持 `--world http` HTTP 服务组件、`--world realtime` 有状态实时组件，以及显式 `--boundary native` WASI Preview 1 模块）。

```bash
# 仅验证 WASM / WASI 目标静态核心与代码生成约束
calcit wasi calcit.cirru --check-only

# 生成 WASI 0.3.1 CLI 组件（写出目录或通过 -o 指定单文件路径）
calcit wasi calcit.cirru --emit-path target/wasi-cli
calcit wasi calcit.cirru -o target/wasi-cli/program.wasm

# 生成纯计算 WASM core module
calcit wasm calcit.cirru --emit-path target/wasm-core
```

## Markdown code checking

使用 `calcit docs check-md` 验证 Markdown 文档中的围栏 Cirru 代码块，并使用 `calcit docs format-md` 统一格式化代码块：

```bash
calcit docs check-md README.md --failures-only
calcit docs check-md README.md --snapshot calcit.cirru --dep ./ --dep ~/.config/calcit/modules/respo.calcit/
calcit docs format-md README.md --check
```

支持的围栏代码块模式：

- `cirru`：解析 + 静态预处理 + 实际求值运行（推荐默认模式）。
- `cirru.no-run`：解析 + 静态预处理与类型检查，不执行运行期宿主调用。
- `cirru.no-check`：仅做 Cirru 语法解析，用于示意性片段。
- `cirru.edn`：按 Cirru EDN 数据解析，用于展示配置或 schema 数据片段。

## 限制

- `calcit js` 要求可达定义满足 JS 目标与 `:js-ffi` 边界约束，拒绝 `defwasm-import` 及未收窄的底层原语。
- `calcit wasm` 与 `calcit wasi` 仅接受通过 Static Core 审计的闭合类型程序，包含开放 `Dynamic` 或 `:js-ffi` 边界的定义会在编译期报错。
- 经 `0.77.0+` 执行 `calcit edit format` 单一事实来源收敛后的 Snapshot 需要 Calcit `>= 0.76.0` 读取。
- `calcit ir` 仅用于编译器内部调试与只读源码元数据导出，不作为业务项目的运行或验收目标。
