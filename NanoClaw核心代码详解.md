# NanoClaw 核心代码详解（面向想深入了解的用户）

> 这份文档适合想深入了解NanoClaw工作原理，甚至想自己动手改代码的用户。我会把核心模块的代码拆解开，一行一行给你讲明白。

## 📚 目录
1. [数据库模块：`src/db.ts`](#1)
2. [容器运行时：`src/container-runtime.ts`](#2)
3. [任务调度器：`src/task-scheduler.ts`](#3)
4. [技能引擎：`skills-engine/` 模块](#4)
5. [进阶修改指南](#5)

---

<a id="1"></a>
## 1. 数据库模块：`src/db.ts`
这个模块是NanoClaw的"记忆库"，所有聊天记录、配置、任务都存在这里。它用的是SQLite，一个轻量级的文件数据库，不需要单独安装服务。

### 1.1 核心表结构
```typescript
// 初始化数据库
export function initDatabase(): void {
  const db = getDb();
  
  // 消息表：存所有聊天记录
  db.exec(`
    CREATE TABLE IF NOT EXISTS messages (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      chat_jid TEXT NOT NULL,
      sender TEXT NOT NULL,
      sender_name TEXT,
      content TEXT NOT NULL,
      timestamp TEXT NOT NULL,
      is_from_me INTEGER DEFAULT 0,
      is_bot_message INTEGER DEFAULT 0,
      UNIQUE(chat_jid, timestamp, sender)
    )
  `);

  // 群组表：存有哪些群可以用机器人
  db.exec(`
    CREATE TABLE IF NOT EXISTS registered_groups (
      jid TEXT PRIMARY KEY,
      name TEXT NOT NULL,
      folder TEXT NOT NULL,
      is_main INTEGER DEFAULT 0,
      requires_trigger INTEGER DEFAULT 1,
      created_at TEXT DEFAULT CURRENT_TIMESTAMP
    )
  `);

  // 任务表：存定时任务
  db.exec(`
    CREATE TABLE IF NOT EXISTS tasks (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      group_folder TEXT NOT NULL,
      prompt TEXT NOT NULL,
      schedule_type TEXT NOT NULL, -- cron/interval
      schedule_value TEXT NOT NULL,
      status TEXT DEFAULT 'active',
      next_run TEXT,
      last_run TEXT,
      created_at TEXT DEFAULT CURRENT_TIMESTAMP
    )
  `);

  // 会话表：存和每个群的会话ID
  db.exec(`
    CREATE TABLE IF NOT EXISTS sessions (
      folder TEXT PRIMARY KEY,
      session_id TEXT NOT NULL,
      updated_at TEXT DEFAULT CURRENT_TIMESTAMP
    )
  `);
}
```

#### 表结构说明：
- **messages表**：就像你的微信聊天记录，每条消息存在这里
- **registered_groups表**：相当于通讯录，记录哪些群/人可以用机器人
- **tasks表**：待办事项清单，记录所有定时任务
- **sessions表**：记录和每个群的会话，保持对话上下文

### 1.2 常用数据库操作
```typescript
// 存新消息
export function storeMessage(msg: NewMessage): void {
  const db = getDb();
  const stmt = db.prepare(`
    INSERT OR IGNORE INTO messages 
    (chat_jid, sender, sender_name, content, timestamp, is_from_me, is_bot_message)
    VALUES (?, ?, ?, ?, ?, ?, ?)
  `);
  stmt.run(
    msg.chat_jid,
    msg.sender,
    msg.sender_name || '',
    msg.content,
    msg.timestamp,
    msg.is_from_me ? 1 : 0,
    msg.is_bot_message ? 1 : 0,
  );
}

// 获取新消息
export function getNewMessages(
  jids: string[],
  sinceTimestamp: string,
  assistantName: string,
): { messages: NewMessage[]; newTimestamp: string } {
  const db = getDb();
  const placeholders = jids.map(() => '?').join(',');
  const stmt = db.prepare(`
    SELECT * FROM messages
    WHERE chat_jid IN (${placeholders})
      AND timestamp > ?
      AND is_bot_message = 0
      AND content NOT LIKE '@' || ? || ' %'
    ORDER BY timestamp ASC
  `);
  
  const messages = stmt.all([...jids, sinceTimestamp, assistantName]) as NewMessage[];
  const newTimestamp = messages.length > 0 
    ? messages[messages.length - 1].timestamp 
    : sinceTimestamp;
  
  return { messages, newTimestamp };
}
```

#### 大白话解释：
这些函数就像是数据库的管理员：
- `storeMessage`：新来的消息让它存到数据库里
- `getNewMessages`：你要拿新消息的时候，它帮你从数据库里查出来
- 所有操作都做了防重复处理，不会存重复的消息

---

<a id="2"></a>
## 2. 容器运行时：`src/container-runtime.ts`
这个模块是"隔离盒子"的管理员，负责管理Docker或者Apple Container。

### 2.1 核心功能
```typescript
// 确保容器运行时正在运行
export function ensureContainerRuntimeRunning(): void {
  if (process.platform === 'darwin') {
    // Mac系统检查Docker或者Apple Container
    try {
      execSync('docker info', { stdio: 'ignore' });
      logger.info('Docker runtime found');
      return;
    } catch {
      try {
        execSync('container info', { stdio: 'ignore' });
        logger.info('Apple Container runtime found');
        return;
      } catch {
        logger.fatal('No container runtime found. Install Docker or Apple Container.');
        process.exit(1);
      }
    }
  } else {
    // Linux系统只检查Docker
    try {
      execSync('docker info', { stdio: 'ignore' });
      logger.info('Docker runtime found');
    } catch {
      logger.fatal('Docker is not running. Please start Docker.');
      process.exit(1);
    }
  }
}

// 构建Agent镜像
export async function buildAgentImage(): Promise<void> {
  logger.info('Building agent container image...');
  
  // 复制需要的文件到构建上下文
  const buildDir = await makeTempDir();
  fs.copyFileSync(path.join(CONTAINER_DIR, 'agent-runner', 'package.json'), path.join(buildDir, 'package.json'));
  fs.copyFileSync(path.join(CONTAINER_DIR, 'agent-runner', 'package-lock.json'), path.join(buildDir, 'package-lock.json'));
  fs.copyFileSync(path.join(CONTAINER_DIR, 'agent-runner', 'tsconfig.json'), path.join(buildDir, 'tsconfig.json'));
  fs.cpSync(path.join(CONTAINER_DIR, 'agent-runner', 'src'), path.join(buildDir, 'src'), { recursive: true });
  fs.copyFileSync(path.join(CONTAINER_DIR, 'Dockerfile'), path.join(buildDir, 'Dockerfile'));
  
  // 执行docker build
  execSync(`docker build -t nanoclaw-agent ${buildDir}`, { stdio: 'inherit' });
  
  // 清理临时文件
  fs.rmSync(buildDir, { recursive: true, force: true });
  logger.info('Agent image built successfully');
}
```

### 2.2 容器安全机制
```typescript
// 生成容器的挂载配置
export function getMountsForGroup(group: RegisteredGroup): Mount[] {
  const mounts: Mount[] = [];
  
  // 挂载群的文件夹
  const groupFolder = resolveGroupFolderPath(group.folder);
  mounts.push({
    source: groupFolder,
    target: '/workspace',
    readOnly: false,
  });
  
  // 挂载全局技能文件夹（只读，防止AI修改技能）
  mounts.push({
    source: SKILLS_DIR,
    target: '/skills',
    readOnly: true,
  });
  
  // 挂载允许的其他文件夹（在mount-allowlist.json里配置）
  const allowlist = loadMountAllowlist();
  for (const mount of allowlist.allowedMounts) {
    if (mount.groups.includes('*') || mount.groups.includes(group.folder)) {
      mounts.push({
        source: mount.source,
        target: mount.target || mount.source,
        readOnly: mount.readOnly !== false,
      });
    }
  }
  
  return mounts;
}
```

#### 安全设计说明：
1. **默认只读**：系统文件夹默认都是只读的，AI只能看不能改
2. **白名单机制**：只有在`mount-allowlist.json`里配置的文件夹才能被挂载
3. **最小权限**：每个群只能访问自己的文件夹和明确允许的文件夹
4. **隔离网络**：容器里的网络请求都会经过代理，防止泄露API密钥

---

<a id="3"></a>
## 3. 任务调度器：`src/task-scheduler.ts`
这个模块是"闹钟管理员"，负责所有定时任务的执行。

### 3.1 核心调度逻辑
```typescript
// 启动调度器循环
export function startSchedulerLoop(opts: SchedulerOptions): void {
  logger.info('Task scheduler started');
  
  // 每分钟检查一次有没有要执行的任务
  setInterval(async () => {
    const now = new Date();
    const tasks = getAllTasks().filter(t => t.status === 'active');
    
    for (const task of tasks) {
      // 检查是不是到了执行时间
      if (shouldRunTask(task, now)) {
        logger.info({ taskId: task.id, prompt: task.prompt }, 'Running scheduled task');
        
        try {
          // 找到对应的群
          const group = Object.values(opts.registeredGroups()).find(g => g.folder === task.group_folder);
          if (!group) {
            logger.warn({ taskId: task.id }, 'Group not found for task, disabling');
            updateTaskStatus(task.id, 'disabled');
            continue;
          }
          
          // 在容器里运行任务
          const sessionId = opts.getSessions()[group.folder];
          const result = await runContainerAgent(group, {
            prompt: task.prompt,
            sessionId,
            groupFolder: group.folder,
            isMain: group.isMain === true,
            assistantName: ASSISTANT_NAME,
          }, opts.onProcess);
          
          // 如果有输出，发消息通知
          if (result.result && typeof result.result === 'string') {
            const text = result.result.replace(/<internal>[\s\S]*?<\/internal>/g, '').trim();
            if (text) {
              await opts.sendMessage(getGroupJid(group.folder), text);
            }
          }
          
          // 更新下次执行时间
          updateTaskNextRun(task.id, calculateNextRun(task));
        } catch (err) {
          logger.error({ taskId: task.id, err }, 'Scheduled task failed');
        }
      }
    }
  }, 60 * 1000); // 每分钟跑一次
}

// 判断任务是否该执行了
function shouldRunTask(task: Task, now: Date): boolean {
  if (!task.next_run) return false;
  
  const nextRun = new Date(task.next_run);
  return nextRun <= now;
}

// 计算下次执行时间
function calculateNextRun(task: Task): string {
  if (task.schedule_type === 'cron') {
    // 解析cron表达式，计算下次运行时间
    const interval = cronParser.parseExpression(task.schedule_value);
    return interval.next().toISOString();
  } else if (task.schedule_type === 'interval') {
    // 间隔执行，比如每小时一次
    const [value, unit] = task.schedule_value.split(' ');
    const nextRun = new Date();
    if (unit === 'minutes') nextRun.setMinutes(nextRun.getMinutes() + parseInt(value));
    if (unit === 'hours') nextRun.setHours(nextRun.getHours() + parseInt(value));
    if (unit === 'days') nextRun.setDate(nextRun.getDate() + parseInt(value));
    return nextRun.toISOString();
  }
  return '';
}
```

#### 工作原理：
1. **定时检查**：每分钟唤醒一次，看看有没有任务到点了
2. **执行任务**：到点的任务就放到容器里运行
3. **结果通知**：任务运行完有结果的话，发消息告诉你
4. **更新时间**：计算好下次执行时间，存到数据库里

支持两种调度方式：
- **cron表达式**：比如 `0 8 * * 1-5` 表示周一到周五早上8点
- **间隔执行**：比如 `1 hours` 表示每小时一次，`30 minutes` 每30分钟一次

---

<a id="4"></a>
## 4. 技能引擎：`skills-engine/` 模块
这个模块是NanoClaw的"学习能力"核心，让它可以学会新技能。

### 4.1 技能是什么？
技能就是一个包含`SKILL.md`文件的文件夹，里面写着怎么实现某个功能。比如`add-telegram`技能就是教它怎么接入Telegram。

一个典型的技能结构：
```
add-telegram/
├── SKILL.md    # 技能说明，告诉AI怎么实现这个功能
├── examples/   # 例子代码
└── tests/      # 测试用例
```

### 4.2 核心技能应用逻辑
```typescript
// 应用一个技能
export async function applySkill(
  skillName: string,
  groupFolder: string,
  params: Record<string, any> = {},
): Promise<ApplyResult> {
  logger.info({ skillName, groupFolder }, 'Applying skill');
  
  // 1. 读取技能的SKILL.md文件
  const skillPath = path.join(SKILLS_DIR, skillName);
  const skillMd = fs.readFileSync(path.join(skillPath, 'SKILL.md'), 'utf8');
  
  // 2. 解析技能里的步骤
  const steps = parseSkillSteps(skillMd);
  
  // 3. 把参数填充到步骤里
  const filledSteps = fillParams(steps, params);
  
  // 4. 一步步执行
  const results: StepResult[] = [];
  for (const step of filledSteps) {
    logger.info({ step: step.name }, 'Executing skill step');
    
    try {
      const result = await executeStep(step, groupFolder);
      results.push({ step: step.name, status: 'success', result });
    } catch (err) {
      logger.error({ step: step.name, err }, 'Skill step failed');
      results.push({ step: step.name, status: 'error', error: String(err) });
      return {
        status: 'failed',
        skillName,
        results,
        error: `Step "${step.name}" failed: ${err}`,
      };
    }
  }
  
  // 5. 更新技能锁文件，记录已经安装了这个技能
  updateSkillLock(skillName, params);
  
  logger.info({ skillName }, 'Skill applied successfully');
  return {
    status: 'success',
    skillName,
    results,
  };
}
```

#### 技能运行过程：
1. **读说明书**：先看这个技能的`SKILL.md`，知道要做哪些步骤
2. **填参数**：把用户给的参数（比如Telegram的Token）填到步骤里
3. **一步步做**：按照说明一步步执行，修改代码、配置环境
4. **记录下来**：装完了记录一下，以后知道已经装过这个技能了

---

<a id="5"></a>
## 5. 进阶修改指南
如果你想自己动手改代码，这里给你几个简单的修改例子：

### 5.1 修改默认触发词
打开`src/config.ts`，找到：
```typescript
export const ASSISTANT_NAME = 'Andy';
export const TRIGGER_PATTERN = new RegExp(`^@${ASSISTANT_NAME}\\b`, 'i');
```
把`Andy`改成你想要的名字就行，比如改成`小助手`。

### 5.2 修改默认回复风格
打开`src/router.ts`，找到`formatMessages`函数，在最后面：
```typescript
formatted += `\n你是${ASSISTANT_NAME}，请根据上面的对话回答问题。`;
```
改成你想要的提示，比如：
```typescript
formatted += `\n你是幽默风趣的小助手，回答要简洁有趣，多用表情符号。`;
```

### 5.3 添加新的定时任务类型
打开`src/task-scheduler.ts`，在`calculateNextRun`函数里加新的类型：
```typescript
if (task.schedule_type === 'weekly') {
  // 自定义的每周执行类型
  const [dayOfWeek, hour] = task.schedule_value.split(' ');
  const nextRun = new Date();
  nextRun.setDate(nextRun.getDate() + (parseInt(dayOfWeek) - nextRun.getDay() + 7) % 7);
  nextRun.setHours(parseInt(hour), 0, 0, 0);
  return nextRun.toISOString();
}
```

### 5.4 注意事项
1. 改代码前先备份整个文件夹，改坏了可以恢复
2. 改完代码要重启服务才能生效：`npm run build && npm run start`
3. 尽量不要改核心模块的代码，推荐用技能的方式添加新功能
4. 如果改出问题了，运行 `/debug` 让AI帮你修复

---

## 🎉 恭喜！
现在你已经是NanoClaw专家了！你可以：
- 看懂所有核心代码
- 自己动手修改基础功能
- 开发自己的技能

如果想开发更复杂的功能，可以看`docs/`文件夹里的官方文档，或者直接问我~ 😊
