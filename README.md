# 🚀 Harness — 自动化 DevOps 交付平台

> **使命**：让一人公司和小型创业团队拥有大厂级的全自动开发运维能力，零基础设施门槛，注册即用。

---

## 系统架构

```
┌─────────────────────────────────────────────────────────┐
│                    用户界面（唯一触点）                     │
│                       Multica 看板                       │
│            用自然语言提需求 · 看进度 · 批准上线              │
└─────────────────────┬───────────────────────────────────┘
                      │ API
┌─────────────────────┴───────────────────────────────────┐
│                   智能体协作层（大脑）                      │
│                                                         │
│   🧑‍💻 RD Agent     — 写代码、提 PR                       │
│   🔍 QA Agent      — AI 代码审查（结合业务需求）            │
│   🛡️ SRE Agent     — 线上异常诊断、自动派单修复             │
│   📋 PM（人类）     — 在看板上提需求、审批上线               │
│                                                         │
└─────────────────────┬───────────────────────────────────┘
                      │
┌─────────────────────┴───────────────────────────────────┐
│                   基础设施层（隐形）                       │
│                                                         │
│   GitHub Actions    — CI 测试 + CD 部署                  │
│   n8n 工作流引擎     — 事件编排（Sentry→诊断→派单→修复）    │
│   Sentry            — 线上异常捕获与告警                   │
│   PaaS 平台         — 零运维部署（Vercel/Railway/Zeabur）  │
│                                                         │
└─────────────────────────────────────────────────────────┘
```

你的核心工作不是写业务代码，而是写 **"胶水脚本、Webhook 映射和编排配置"** — 把开源组件组装成一个傻瓜式的遥控器。

---

## 阶段规划

### Phase 1：搭建"数字办公室"与基础连通（✅ 已完成）

- **阶段目标**：让非技术用户可以通过 Multica 看板提出文字需求，后台 Agent 能够自动拉取代码并提交修改。
- **核心动作**：私有化部署与权限打通。

**详细执行**：
- **部署动作**：使用 Docker Compose 私有化部署 Multica 开源版。
- **配置动作（架构师的 Prompt 注入）**：在 Multica 的后台配置中，设定好虚拟员工（Agent）的 System Prompt。把"Harness 宪法"（代码规范、技术栈要求、不要修改哪些核心架构）直接写进 Agent 的人设配置里。
- **连通动作**：将 Multica 绑定到目标代码仓库（GitHub）。

**阶段验收**：PM 在 Multica 里新建一个卡片："把首页按钮改成蓝色"。Agent 自动接单，几分钟后，仓库里出现修改了按钮颜色的 PR。

---

### Phase 2：构建"透明防线"与质量审查（✅ 已完成）

- **阶段目标**：引入机器测试和 AI 交叉审查，并且把审查结果"翻译"成非技术语言同步回 Multica 面板。
- **核心动作**：CI 流水线搭建与信息回流。

**详细执行**：
- **配置 CI 流水线**：在代码库中配置 GitHub Actions（类型检查、Lint、基础测试），这是刚性底线。
- **接入 AI 代码审查**：通过 n8n 工作流实现。AI Reviewer 不仅审查代码质量，还会**对照 Multica 中原始 Issue 的业务需求描述**进行审查，确保"代码改动与需求一致"。
- **信息回流打通**：审查结果和 CI 状态自动回写到 Multica 任务卡片评论区，PM 无需查看 GitHub。

**阶段验收**：PM 只需看 Multica 评论区，就能像看群聊一样知道代码是否及格。及格了，系统自动合并。

---

### Phase 2.5：持续部署（✅ 已完成）

- **阶段目标**：打通"合并即上线"的最后一公里。代码合入 `main` 分支后，服务自动完成重建与重启。
- **核心逻辑**：CD 与 CI 共用 GitHub Actions 工具链，通过 Self-Hosted Runner 执行部署。

**详细执行**：
- **注入 CD 流水线**：通过 `ensure_ci.sh` 在代码库中自动配置部署工作流（`deploy.yml`），监听 `main` 分支 push 事件。
- **版本校验**：CI 构建时注入 Commit SHA，部署后通过 `/version` 端点对比，确保部署的是刚合并的代码。
- **部署状态闭环**：成功或失败结果自动回传到 Multica 和 GitHub PR 评论区。

**阶段验收**：PR 合并后 5 分钟内服务自动重建，`/version` 端点可确认新版本已上线。

---

### Phase 3：多智能体自愈闭环（✅ 已完成）

- **阶段目标**：为线上服务植入"痛觉神经"（Sentry），通过事件驱动让 **SRE 智能体** 诊断异常并**自动派单给 RD 智能体**修复，实现"报错 → 诊断 → 修复 → 上线"全自动闭环。
- **核心动作**：Sentry 接入 + n8n 事件流转 + Agent 自动派发。

**已实现的完整链路**：

```
线上异常 → Sentry 捕获 → n8n 轮询拉取
    → LLM(SRE角色) 诊断生成修复指导
    → 自动创建 GitHub Issue（带 bug/SRE-Agent 标签）
    → 自动创建 Multica Issue（assignee = RD Agent）
    → RD Agent 自动接单、编码、提交 PR
    → AI Review（对照业务需求审查）→ Auto Merge → 自动部署
```

**关键设计决策**：
- **Agent ID 环境变量化**：`DEFAULT_AGENT_ID` 通过 `.env` 配置，不硬编码在工作流中，确保系统可移植。
- **Git Fetch 强校验**：Daemon 在创建工作分支前，`git fetch` 失败会中断任务（而非静默继续），从根源杜绝 PR 合并冲突。
- **Workspace ID 环境变量化**：`DEFAULT_WORKSPACE_ID` 同样外置配置，支持多用户独立部署。

**阶段验收**：故意抛出一个异常，3 分钟后 SRE 智能体在 Multica 建立工单，RD 智能体接单修复，自动合入并发布新版本。全程人工只需围观。

---

### Phase 4：MVP SaaS 化（🚧 当前阶段）

- **阶段目标**：将 Harness 从"交付软件包"进化为"提供云端服务"。用户注册即用，零配置零运维，支持按需计费。
- **核心矛盾**：当前的单租户 Docker Compose 模式无法规模化。每新增一个用户就要指导一次环境搭建，这不是订阅，是外包。

**架构升级**：

```
┌──────────── 云端（Harness 官方统一管理）────────────┐
│                                                    │
│   Multica Backend（多租户 SaaS）                    │
│   Multica Frontend                                 │
│   n8n 工作流引擎（预置工作流，用户无需导入 JSON）      │
│   PostgreSQL · 用户管理 · 计费系统                    │
│                                                    │
└──────────────────────┬─────────────────────────────┘
                       │ API
           ┌───────────┴───────────┐
           │                       │
     ┌─────┴─────┐          ┌─────┴─────┐
     │ 云端 Agent  │          │ 本地 Daemon │
     │ (默认模式)  │          │ (高级用户)   │
     │ 零配置     │          │ 代码不离本地  │
     └───────────┘          └───────────┘
```

**详细执行**：

1. **控制面云端化**：
   - 统一部署多租户 Multica + n8n 到云服务器。
   - 用户注册登录即获得专属 Workspace 和 Agent 组。
   - n8n 工作流（PR Review、Sentry SRE）预置在系统中，用户无需任何配置。

2. **执行面双模式**：
   - **云端模式（默认）**：Harness 官方提供共享 Runner 池和 Agent 运行时，用户零配置。
   - **本地模式（可选）**：注重代码安全的用户可下载轻量 Daemon，连接到云端控制面，Agent 在本地执行代码操作。

3. **用户 Onboarding 流程**：
   - 注册 → GitHub OAuth 授权 → 选择 Agent → 开始使用。
   - 全程 < 5 分钟，不需要懂 Docker、Linux、SSH。

4. **计费基础设施**：
   - 按 Agent 执行次数 / LLM Token 消耗量计费。
   - 提供免费试用额度。

**阶段验收**：外部用户注册 Harness 账号，绑定 GitHub，在 Multica 提需求。Agent 完成开发、通过审查、自动合并。全程用户不接触任何基础设施概念。

---

### Phase 5：完整 DevOps 闭环与 Serverless 部署（🔮 终极形态）

- **阶段目标**：彻底消灭"服务器"概念，覆盖完整 DevOps 生命周期。以**开箱即用的 SaaS 订阅制**交付 Harness，同时规避提供物理算力带来的极高维护成本。
- **核心逻辑**：Harness 托管大脑（控制面），Serverless PaaS 托管用户应用（执行面）。

**详细执行**：

1. **部署引擎升级（Serverless PaaS 对接）**：
   - 废弃 Self-Hosted Runner + `docker compose up` 的本地部署方式。
   - Agent 的 CI/CD 技能升级为对接第三方 Serverless 平台（Vercel、Railway、Zeabur）。
   - 用户授权绑定其 PaaS 账号，PR 合并后自动构建镜像并分配公网 HTTPS 域名。

2. **环境管理**：
   - 支持 staging / production 环境隔离。
   - PR 创建时自动生成预览环境，合并后销毁。

3. **完整可观测性**：
   - 集成日志聚合（结构化日志 → 云端查看）。
   - 性能监控与告警（响应时间、错误率等）。
   - SRE Agent 可基于全量可观测数据进行更精准的诊断。

4. **异常监控无缝衔接**：
   - Agent 自动在应用中注入 Sentry DSN（由 SaaS 统一分发）。
   - PaaS 平台上的崩溃直接推送到 n8n 中枢，触发 SRE 自愈。

**阶段验收**：新用户注册 → 绑定 GitHub + Vercel → 用自然语言提需求 → Agent 完成开发并合并 → Vercel 自动上线返回公网 URL → 线上异常自动修复。全程用户不需要懂什么是 Linux、Docker 和 SSH。

---

## 当前进度与 DevOps 能力覆盖率

| DevOps 环节 | 状态 | 实现方式 |
|-------------|------|---------|
| 需求管理 | ✅ | Multica Issue 看板 |
| 开发 | ✅ | RD Agent 自动编码 |
| 代码审查 | ✅ | n8n PR Reviewer（结合业务需求） |
| CI 测试 | ✅ | GitHub Actions（本地 Runner） |
| CD 部署 | ✅ | GitHub Actions → Docker Compose |
| 监控告警 | ✅ | Sentry → n8n 事件编排 |
| 自动修复 | ✅ | SRE Agent 诊断 → RD Agent 修复 |
| 云端 SaaS | 🚧 | Phase 4 规划中 |
| Serverless 部署 | 🔮 | Phase 5 规划中 |
| 环境管理 | 🔮 | Phase 5 规划中 |
| 完整可观测性 | 🔮 | Phase 5 规划中 |

---

## 快速启动（本地开发模式）

```bash
# 1. 克隆项目
git clone <repo-url> && cd ship

# 2. 配置环境变量
cp .env.example .env
# 编辑 .env，填入必要的 API Key 和 Token

# 3. 一键启动全栈
docker compose up -d --build

# 4. 访问服务
# Multica 前端:  http://localhost:3000
# Multica API:   http://localhost:8080
# n8n 工作流:    http://localhost:5678
```

### 关键环境变量说明

| 变量 | 用途 | 获取方式 |
|------|------|---------|
| `OPENAI_API_KEY` | LLM 驱动 Agent 和审查 | 从 LLM 服务商获取 |
| `GITHUB_TOKEN` | GitHub API 操作 | GitHub Settings → Developer settings → PAT |
| `MULTICA_API_TOKEN` | n8n 与 Multica 通信 | Multica 后台生成 |
| `DEFAULT_AGENT_ID` | 自动派单的目标 Agent | Multica 后台创建 Agent 后获取 |
| `DEFAULT_WORKSPACE_ID` | 当前工作空间 | Multica 后台查看 |
| `SENTRY_AUTH_TOKEN` | Sentry 异常数据拉取 | Sentry Settings → API Keys |
| `GITHUB_RUNNER_TOKEN` | 本地 CI Runner 认证 | GitHub 仓库 → Settings → Actions → Runners |
