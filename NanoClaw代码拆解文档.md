# NanoClaw 代码拆解文档（面向编程小白）

> 特别说明：这是一份专门为编程小白准备的超详细代码拆解文档，我会用最通俗的语言解释每一部分，不会讲复杂的专业术语，让你一看就懂！

## 📚 目录
1. [NanoClaw是什么？](#1)
2. [项目整体结构](#2)
3. [核心文件逐行讲解](#3)
4. [工作原理大白话](#4)
5. [我也能修改它吗？](#5)
6. [常见问题解答](#6)

---

<a id="1"></a>
## 1. NanoClaw是什么？
NanoClaw是一个**个人AI助手**，就像是你手机里的Siri，但比Siri更强大、更安全、更懂你。

### 它能帮你做什么？
- ✅ 可以在微信、WhatsApp、Telegram等聊天软件里和你对话
- ✅ 能帮你自动做重复的事情（比如每天早上给你发新闻）
- ✅ 可以访问你的文件帮你处理工作
- ✅ 支持多个AI机器人一起干活，复杂任务分工合作
- ✅ 最重要的是：它非常安全，不会泄露你的隐私

### 它和其他AI助手有什么不一样？
- **特别小**：整个项目只有不到1万行代码，普通人也能看懂
- **特别安全**：AI机器人在"隔离盒子"里运行，不会乱动你电脑里的东西
- **特别好改**：你想让它有什么新功能，直接告诉AI就能帮你改
- **完全属于你**：所有代码都在你自己电脑上，数据不会传到别人服务器

---

<a id="2"></a>
## 2. 项目整体结构
下载完代码后你会看到这些文件夹和文件，我给你一个个解释：

```
nanoclaw/
├── 📂 assets/          # 放图片、Logo这些素材
├── 📂 config-examples/ # 配置文件例子
├── 📂 container/       # 隔离盒子（AI机器人就在这里面跑）
├── 📂 docs/            # 开发文档（小白可以先不用看）
├── 📂 groups/          # 每个群聊的独立记忆
│   ├── global/         # 全局配置
│   └── main/           # 你自己的私人聊天记忆
├── 📂 scripts/         # 各种小工具脚本
├── 📂 setup/           # 安装程序代码
├── 📂 skills-engine/   # 技能引擎（教AI怎么干活的）
├── 📂 src/             # 核心源代码（最重要！）
├── 📄 README.md        # 英文说明文档
├── 📄 README_zh.md     # 中文说明文档
├── 📄 package.json     # 项目依赖配置（告诉电脑需要装什么软件）
└── 📄 setup.sh         # 一键安装脚本
```

### 小白需要记住的重点：
- **你不需要看懂所有文件**，90%的文件你一辈子都不用碰
- 日常使用你只需要知道：
  - `groups/` 文件夹存着所有聊天记录和记忆
  - `src/` 文件夹是核心功能，想改功能就找这里
  - 运行 `setup.sh` 就能一键安装好

---

<a id="3"></a>
## 3. 核心文件逐行讲解
我会把最核心的3个文件拆解开，用大白话给你讲明白。

### 3.1 入口文件：`src/index.ts`
这个文件就像是**项目的总指挥**，所有功能都从这里开始运行。

#### 它主要做这几件事：
```typescript
// 1. 加载各种需要的工具
import fs from 'fs';          // 读文件的工具
import path from 'path';      // 处理文件路径的工具
// ...还有其他工具
```

```typescript
// 2. 定义全局变量
let lastTimestamp = '';       // 记录上次收到消息的时间
let sessions = {};            // 记录和每个群的会话
let registeredGroups = {};    // 记录有哪些群可以用机器人
```

```typescript
// 3. 主函数：程序从这里开始运行
async function main(): Promise<void> {
  // 第一步：确保隔离盒子（Docker）已经启动
  ensureContainerSystemRunning();
  
  // 第二步：初始化数据库（用来存聊天记录）
  initDatabase();
  
  // 第三步：加载之前保存的状态（上次退出时的进度）
  loadState();
  
  // 第四步：启动代理服务（让AI能安全访问网络）
  const proxyServer = await startCredentialProxy();
  
  // 第五步：连接所有聊天渠道（微信、Telegram等）
  for (const channelName of getRegisteredChannelNames()) {
    const channel = factory(channelOpts);
    channels.push(channel);
    await channel.connect();
  }
  
  // 第六步：启动各种功能模块
  startSchedulerLoop();    // 启动定时任务（比如每天发新闻）
  startIpcWatcher();       // 启动进程间通信（各个模块之间传话用）
  startMessageLoop();      // 启动消息循环（等着收你的消息）
}
```

#### 大白话解释：
这个文件就像餐馆的店长：
1. 开门前先检查各种设备是不是正常
2. 把昨天的账本拿出来
3. 让各个部门（前台、后厨、服务员）都准备好
4. 开门营业，等着客人来

---

### 3.2 容器运行器：`src/container-runner.ts`
这个文件是**安全管理员**，负责管理AI机器人的运行环境，保证它不会乱来。

#### 核心功能：
```typescript
// 运行容器里的AI机器人
export async function runContainerAgent(
  group: RegisteredGroup,  // 哪个群的消息
  options: AgentOptions,   // 运行参数
  registerProcess: (proc: ChildProcess, name: string) => void,
  onOutput?: (output: ContainerOutput) => Promise<void>,
): Promise<ContainerResult> {
  // 1. 准备容器的配置
  const mounts = getMountsForGroup(group);  // 给AI开放哪些文件夹权限
  const env = getEnvForGroup(group);        // 环境变量配置
  
  // 2. 启动容器（就像是把AI关进一个单独的房间）
  const container = await runContainer({
    image: 'nanoclaw-agent',
    mounts: mounts,
    env: env,
    command: ['node', 'agent.js'],
  });
  
  // 3. 把问题发给AI
  container.stdin.write(JSON.stringify(options) + '\n');
  
  // 4. 等着AI返回结果
  let result = '';
  container.stdout.on('data', (data) => {
    result += data.toString();
    onOutput?.(parseOutput(data));  // 把结果实时返回给你
  });
  
  // 5. AI回答完了，关闭容器
  await waitForContainerExit(container);
  
  return { status: 'success', result: result };
}
```

#### 大白话解释：
这个文件就像是监狱的狱警：
1. 每次要让AI干活时，先给它准备一个单独的牢房
2. 只给它需要的东西（比如允许它看某个文件夹），其他地方都不让碰
3. 把你的问题从牢房门缝塞进去
4. AI在里面写答案，写完从门缝递出来
5. 干完活就把牢房锁上，防止AI乱跑

这样就算AI出问题了，也影响不到你电脑里的其他东西。

---

### 3.3 消息路由器：`src/router.ts`
这个文件是**前台接待**，负责接收你的消息，处理完再把回答发还给你。

#### 核心功能：
```typescript
// 把收到的消息格式化成AI能看懂的样子
export function formatMessages(
  messages: NewMessage[],
  timezone: string,
): string {
  let formatted = '';
  
  // 把每条消息都转成自然语言格式
  for (const msg of messages) {
    const time = formatTime(msg.timestamp, timezone);
    const sender = msg.is_from_me ? '我' : msg.sender_name;
    formatted += `[${time}] ${sender}: ${msg.content}\n`;
  }
  
  // 加上系统提示，告诉AI怎么回答
  formatted += `\n你是${ASSISTANT_NAME}，请根据上面的对话回答问题。`;
  
  return formatted;
}

// 把AI的回答发还给你
export async function sendMessage(
  channel: Channel,
  chatJid: string,
  text: string,
): Promise<void> {
  // 处理AI的回答，去掉多余的内容
  const cleanedText = text.replace(/<internal>.*?<\/internal>/g, '').trim();
  
  if (cleanedText) {
    // 通过对应的聊天渠道发出去
    await channel.sendMessage(chatJid, cleanedText);
  }
}
```

#### 大白话解释：
这个文件就像是翻译官：
1. 你说的中文，它翻译成AI能看懂的格式
2. AI说的机器语言，它翻译成你能看懂的中文
3. 知道该把消息发到哪个群，不会发错地方

---

<a id="4"></a>
## 4. 工作原理大白话
我用一个生活中的例子给你讲明白NanoClaw是怎么工作的：

### 场景：你在微信里问它"今天天气怎么样？"
```mermaid
graph LR
A[你发消息：今天天气怎么样？] --> B[微信渠道收到消息]
B --> C[数据库把消息存起来]
C --> D[消息循环发现有新消息]
D --> E[容器管理器启动一个隔离盒子]
E --> F[把问题传给盒子里的AI]
F --> G[AI联网查天气，生成回答]
G --> H[容器管理器把回答拿出来]
H --> I[消息路由器把回答发给微信]
I --> J[你收到回答：今天晴，25度]
```

### 整个过程分7步：
1. **收消息**：你发的消息被微信渠道收到
2. **存消息**：消息被存在本地数据库里，不会上传
3. **找AI**：系统发现有新消息，准备让AI处理
4. **开盒子**：启动一个隔离容器，把AI放进去
5. **处理问题**：AI在盒子里查天气，生成回答
6. **拿结果**：系统把AI的回答从盒子里拿出来
7. **发回答**：把回答通过微信发还给你

---

<a id="5"></a>
## 5. 我也能修改它吗？
当然可以！而且特别简单，你不需要会编程，只要会说话就行。

### 举几个例子：
#### 例子1：想改触发词
> 你现在默认是喊 `@Andy` 才会回答，我想改成喊 `@小助手`

你只要说："把触发词改成@小助手"，AI就会自动帮你改代码，不用你动手。

#### 例子2：想加新功能
> 我想让它每天早上8点给我发天气预报

你只要说："每天早上8点给我发天气预报"，AI就会自动帮你加定时任务。

#### 例子3：想改回答风格
> 我想让你回答得更幽默一点

你只要说："以后回答要更幽默"，AI就会自动修改系统提示词。

### 为什么这么神奇？
因为NanoClaw本身就是AI写的，它自己能看懂自己的代码，也能修改自己的代码。你想要什么功能，直接告诉它就行，它会帮你改好。

---

<a id="6"></a>
## 6. 常见问题解答

### Q1：我完全不会编程，能用上这个吗？
**A：完全可以！** 安装的时候只要运行 `./setup.sh` 然后按照提示点就行，用的时候就像和普通AI聊天一样，不需要懂代码。

### Q2：它会不会偷看我电脑里的其他文件？
**A：绝对不会！** AI运行在隔离容器里，你不让它看的文件夹它完全看不到，就像被关在一个房间里，只能看到你给它的东西。

### Q3：我能在自己电脑上运行吗？
**A：可以**，只要你电脑是Mac或者Linux系统，有Node.js 20+和Docker就行。Windows用户可以用WSL。

### Q4：它需要联网吗？
**A：需要连网调用AI大模型**，但你的所有数据都存在本地，不会传到其他服务器。你也可以用本地大模型，这样完全不用联网。

### Q5：和ChatGPT有什么区别？
**A：**
- ChatGPT的数据都存在OpenAI的服务器上，NanoClaw的数据都在你自己电脑上
- ChatGPT不能访问你本地的文件，NanoClaw可以（在你允许的情况下）
- ChatGPT不能帮你自动做本地的任务，NanoClaw可以
- ChatGPT是通用的，NanoClaw可以完全按照你的需求定制

---

## 🎉 恭喜你！
现在你已经完全搞懂NanoClaw的工作原理了！是不是比你想象的简单？

下一份文档我会给你讲：[怎么安装和使用NanoClaw]，如果需要的话告诉我~
