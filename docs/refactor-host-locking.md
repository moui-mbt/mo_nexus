# MoNexus Host 锁模型重构方案

- 状态：提案（Proposed），未实施
- 日期：2026-12-16
- 范围：`services/host` 的并发控制
- 非目标：不改 RPC 契约、事件格式、SQLite schema、恢复语义（`silence is not exit`）
- 依据：[`architecture.md`](architecture.md) §13、[`state.mbt`](../services/host/state.mbt)、[`handlers.mbt`](../services/host/handlers.mbt)

## 0. 结论

当前 host 用**一把全局 `@async.Mutex`** 保护全部可变状态：`handle_request` 先 `acquire`，对 103 个方法 `release` 后交给各自 handler，handler 内部再按需 `acquire`/`release`。非测试代码里共有 **336 次 `state.mutex.acquire()`**，全部指向同一把锁。

这带来四个具体问题：

1. **吞吐被单点串行化**：任何两个连接的写请求都在同一把锁上排队；`host.status` 这类只读请求也会被长写请求阻塞。
2. **读-改-写跨临界区，存在 TOCTOU**：`acquire_environment_lease` 已在 2026-12-18 修复（先查后写合并为一个临界区，见 §1.2）；其他 handler 仍有同类风险。
3. **锁序只有一处注释约束**：`HostState` 的文档注释写了 `environment_mutex → mutex` 的方向和「先查后写同临界区」规则，但没有检查器；`chat.send → agent.start → task.create → team.schedule` 这类跨域调用仍有死锁可能。
4. **临界区边界靠注释维持**：`/// Caller holds state.mutex.` 出现多次，但没有编译期或测试期约束；新增 handler 很容易在锁内做 SSH/PTY/HTTP I/O。

方案核心是一句话：**按领域拆锁，任何时刻最多持有一把域锁；域锁内只允许获取叶子锁；跨域操作拆成"读快照 → 释放 → I/O → 再取目标域锁 → 校验 → 写入"。** 分 4 个阶段迁移，每阶段独立可合并、可回滚。

## 1. 现状测量

| 指标 | 数值 | 说明 |
|---|---:|---|
| `state.mutex.acquire()`（非测试） | 336 | 全部指向同一把锁 |
| `state.mutex.acquire()`（wbtest） | 80 | 测试也直接操作这把锁 |
| `handlers.mbt` 中 `release` 后分发的方法 | 103 | 其余方法在锁内直接处理 |
| `handlers.mbt` 中 `METHOD_` 分支 | 152 | 覆盖 191 条已接线方法中的大部分 |
| `environment_mutex.acquire()` | 6 | 已有的分锁先例 |

`HostState` 里被这把锁保护的字段可以归为 12 组：事件环/序号/sink/幂等缓存、机器、工作区/租约/终端、Agent 会话/转录、Bot/Chat/项目成员、Task/Run/Artifact/Decision、Team/Plan/Handoff/Review/Budget、paired runtime、Trigger、Credential、Skill、调度状态。

### 1.1 已有的分锁先例

`HostState.environment_mutex` 已经证明按域拆锁可行：

```moonbit
// Lifecycle mutations are serialized separately from `mutex` so a long
// Docker pull never blocks event fan-out or read-only RPCs.
environment_mutex : @async.Mutex
```

本方案把这个先例推广到其余域，而不是发明新机制。

### 1.2 典型缺陷

**TOCTOU（`environments.mbt`，2026-12-18 已修复）**

修复前的形态：

```moonbit
state.mutex.acquire()
let existing = state.store.find_lease(target_kind, target_id)
state.mutex.release()
match existing {
  Ok(Some(_)) => return Err(conflict)
  Ok(None) => ()
  ...
}
// ... 构造 lease ...
state.mutex.acquire()
let appended = state.append_lease_event(...)
state.mutex.release()
```

两个并发请求都可能走到 `Ok(None)`。唯一索引让第二个写入失败，但错误被映射成 `internal`，调用方无法区分"已经有人持有"和"数据库坏了"。

现在 `acquire_environment_lease` 与 `workspaces.mbt` 的 `handle_lease_acquire` 同构：`find_lease` 和 `append_lease_event` 在**同一个临界区**内完成，冲突直接返回 `@contracts.ENVIRONMENT_ERR_CONFLICT`，因此唯一索引不再是唯一拦截点：

```moonbit
state.mutex.acquire()
let existing = match state.store.find_lease(target_kind, target_id) { ... }
let outcome = match existing {
  Ok(Some(_)) => Err(conflict)
  Ok(None) => match state.append_lease_event(...) { ... }
  Err(error) => Err(error)
}
state.mutex.release()
outcome
```

同一条规则写进了 `HostState` 的文档注释：“先查后写必须在同一个临界区，释放锁再重取等于把 TOCTOU 交还给下一个 handler”。拆锁方案的其余部分仍然待实施。

**锁内 I/O 的边界靠注释**

`agents.mbt`、`tasks.mbt`、`teams.mbt` 里多处 `/// Caller holds the host mutex.`，但没有任何机制阻止新代码在锁内 `await` 一个 SSH 或 ACP 调用。

## 2. 目标模型

### 2.1 锁域划分

| 锁 | 保护的状态 | 典型操作 | 是否允许 I/O |
|---|---|---|---|
| `machines` | 机器投影、探测状态 | `machine.add/probe/remove/list` | 否（探测在锁外） |
| `workspaces` | workspace/worktree/lease 投影、`terminals` | `workspace.*`、`worktree.*`、`lease.*`、`terminal.*` | 否 |
| `agents` | `agent_sessions`、`agent_transcripts`、`chat_runtime_sessions`、`runtime_agent_launchers` | `agent.*`、`chat.send` 的会话段 | 否（ACP 读写走进程自己的锁） |
| `bots` | Bot/Chat/ChatMessage/ProjectMembership 投影 | `bot.*`、`chat.*`、`project.membership.*` | 否 |
| `tasks` | Task/Run/Artifact/Decision 投影 | `task.*`、`run.*`、`artifact.*`、`decision.*` | 否 |
| `teams` | Team/Plan/Handoff/Review/Budget 投影 | `team.*`、`plan.*`、`handoff.*`、`review.*`、`budget.*` | 否 |
| `runtime` | `runtime_primary`、`runtime_policy_snapshot`、`runtime_server`、`runtime_machines`、`runtimes` | `runtime.*`、runtime 机器上的 `agent.start` | 否（TLS 读写走 transport 自己的锁） |
| `triggers` | `trigger_buckets`、`webhook_inflight`、`webhook_audit` | `trigger.*`、`/hooks/*` | 否 |
| `credentials` | `credential_proxies`、`credential_cooldowns`、`credential_ports` | `credential.*` | 否 |
| `skills` | `skill_keys`、`skill_capabilities`、`skill_waiters`、`skill_rate` | `skill.*` | 否 |
| `scheduler` | `dispatching`、`team_scheduling`、`schedule_blocked`、`budget_warned`、`budget_halted` | 调度器单次 pass | 否 |
| `environments` | `environment_mutex` 已保护的字段 | `environment.*` | 否（Docker 在锁外） |
| `events`（叶子） | `next_seq`、`ring`、`sinks` | `append_event`、`publish`、`replay_after` | 否 |
| `idempotency`（叶子） | `cache` | 请求响应缓存 | 否 |

### 2.2 锁规则

1. **单域锁**：任何时刻最多持有一把域锁。
2. **叶子锁**：域锁内只允许获取 `events` / `idempotency`；叶子锁不得反向获取域锁。
3. **禁止嵌套域锁**：需要两个域的数据时，先读一个域的快照，释放，再取另一个域。
4. **锁内不做 I/O**：SSH、PTY、ACP、HTTP、Docker、文件读写全部在锁外；SQLite 读写保留在锁内，因为它与事件追加必须原子，且是本地同步调用。
5. **事件在域锁内追加**：`append_event` 在域锁内完成"持久化 + 入环 + 扇出"；`sink.send` 是 `try_put`，非阻塞，不会在锁内等待慢客户端。
6. **写路径带版本校验**：每个域维护 `version : Ref[Int64]`，两阶段写捕获读时的版本，写前重新校验；不匹配时重试一次或返回 `conflict`。

### 2.3 两阶段写

```moonbit
// 1) 读快照（持域锁）
state.locks.tasks.acquire()
let snapshot = state.store.get_task(task_id)
let version = state.task_version.val
state.locks.tasks.release()

// 2) I/O（不持锁）
let verified = run_verifier(snapshot)

// 3) 校验 + 写入（重新持域锁）
state.locks.tasks.acquire()
if state.task_version.val != version {
  state.locks.tasks.release()
  return Err(conflict)
}
let appended = state.append_task_event(...)
state.task_version.val = state.task_version.val + 1
state.locks.tasks.release()
```

### 2.4 幂等缓存

当前 `cache : Map[String, String]` 在内存里，host 重启后丢失，重试可能重复执行副作用（README 已列为已知限制）。目标：

- 独立 `idempotency` 叶子锁；
- 落 SQLite 表 `idempotency(client_request_id TEXT PRIMARY KEY, response TEXT NOT NULL, created_at TEXT NOT NULL)`；
- 响应超过 64 KiB 时只存 `sha256` + `oversize` 标记，命中后重新执行并返回新响应；
- 启动时按 `created_at` 清理超过 24 小时的记录。

## 3. 代码草图

### 3.1 `HostLocks`

```moonbit
pub struct HostLocks {
  machines : @async.Mutex
  workspaces : @async.Mutex
  agents : @async.Mutex
  bots : @async.Mutex
  tasks : @async.Mutex
  teams : @async.Mutex
  runtime : @async.Mutex
  triggers : @async.Mutex
  credentials : @async.Mutex
  skills : @async.Mutex
  scheduler : @async.Mutex
  environments : @async.Mutex
  events : @async.Mutex
  idempotency : @async.Mutex
}

pub fn HostLocks::new() -> HostLocks {
  {
    machines: @async.Mutex::new(),
    // ...
  }
}
```

`HostState` 用 `locks : HostLocks` 替换 `mutex` 与 `environment_mutex`。

### 3.2 叶子锁 helper

MoonBit 没有 `defer`/RAII，helper 必须在异常路径也释放：

```moonbit
async fn[U] with_leaf_lock(
  lock : @async.Mutex,
  f : () -> U,
) -> U {
  lock.acquire()
  let result = try {
    f()
  } catch {
    err => {
      lock.release()
      raise err
    }
  }
  lock.release()
  result
}
```

域锁不提供通用 helper：域锁的临界区必须显式写出，便于 review 和后续加版本校验。

### 3.3 调试期锁序检查

```moonbit
// 仅 debug 构建启用；用 task-local 集合记录当前持有的域锁。
fn assert_can_acquire(domain : LockDomain) -> Unit {
  let held = current_held_locks()
  if held.length() > 0 {
    fail("nested domain lock: \{held} -> \{domain}")
  }
}
```

`LockDomain` 是 `enum`，`current_held_locks` 用 `@async` 的 task-local 存储（若不可用，退化为 `Ref[Array[LockDomain]]` + 单线程测试）。

## 4. 迁移阶段

### Phase 1：引入 `HostLocks`，行为不变

- 新增 `HostLocks`，所有域锁先指向同一把 `all` 锁；
- `HostState.mutex` 改为 `state.locks.all`，机械替换 337 处；
- 新增 `scripts/check_host_locks.sh`：统计 `state.mutex` 直接引用数，必须为 0。

验收：`moon build --target native $(bash scripts/native_packages.sh)`、`moon test --target native services/host`、`bash scripts/check_rpc_coverage.sh`。

回滚：单 commit，`git revert` 即可。

### Phase 2：按域拆分

- 按 §2.1 把 `all` 替换为具体域锁；
- 每个域加 `version : Ref[Int64]`；
- 把 `acquire_environment_lease` 改成两阶段写，冲突返回 `conflict`；
- 把 `/// Caller holds state.mutex.` 注释替换为 `/// Caller holds state.locks.<domain>.`。

验收：现有 931 个测试全绿；新增 `services/host/lock_concurrency_wbtest.mbt`，覆盖：
- 两个并发 `lease.acquire` 只有一个成功，另一个返回 `conflict`；
- 并发 `chat.send` 与 `agent.stop` 不丢事件；
- 并发 `team.schedule` 与 `budget.top_up` 不超预算。

### Phase 3：移除 `all`，启用锁序检查

- 删除 `all`；
- debug 构建启用 §3.3 检查器；
- 新增 `scripts/check_host_locks.sh` 的第二条规则：非测试代码中 `state.locks.<domain>.acquire()` 与 `release()` 必须成对出现（按函数统计）。

验收：`moon test --target native services/host` 在 debug 下无 `nested domain lock` 失败。

### Phase 4：观测与压测

- 每个域锁记录 `wait_ms_total` / `wait_count`，通过 `host.status` 暴露（新增字段，向后兼容）；
- `services/smoke-harness` 增加 `--concurrency 64` 模式：并发发 `machine.list`、`workspace.open`、`chat.send`、`task.create`，断言无死锁、P99 有界；
- CI 增加一个 60 秒压测 job（可 nightly）。

## 5. 验收标准

| 项 | 标准 |
|---|---|
| 功能回归 | 931 个测试全绿 |
| 契约 | `check_rpc_coverage.sh` 仍报 191 |
| 并发正确性 | 新增并发 wbtest 全绿，无 `nested domain lock` |
| 吞吐 | 64 并发下 `host.status` P99 < 50 ms（本机基线） |
| 可观测 | `host.status` 暴露每域 `wait_ms_total` / `wait_count` |
| 崩溃安全 | 幂等缓存重启后仍命中（Phase 4 可选） |

## 6. 风险与缓解

| 风险 | 缓解 |
|---|---|
| 拆锁引入死锁 | 单域锁规则 + debug 检查器 + 并发 wbtest |
| 事件顺序错乱 | 事件仍在域锁内追加；`next_seq` 只由 `events` 叶子锁保护 |
| 两阶段写丢更新 | 版本校验 + 冲突返回 + 单次重试 |
| 拆锁后状态不一致 | 每个域只由一把锁保护；跨域只通过事件/投影同步 |
| 迁移期间两套锁并存 | Phase 1 的 `all` 只是别名，Phase 3 删除；不允许长期并存 |
| 性能反而下降 | Phase 4 压测对比；若域锁数量过多，可把 `triggers`/`skills`/`credentials` 合并为 `extensions` |

## 7. 工作量估算

| 阶段 | 改动 | 估算 |
|---|---|---|
| Phase 1 | 机械替换 + 脚本 | 0.5 天 |
| Phase 2 | 12 个域 + 版本校验 + 并发测试 | 3–4 天 |
| Phase 3 | 删除 `all` + 检查器 | 1 天 |
| Phase 4 | 指标 + 压测 + CI | 1–2 天 |

总计约 **6–8 人天**，可分 4 个 PR 合并。
