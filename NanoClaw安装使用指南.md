# NanoClaw 安装使用指南（面向编程小白）

> 特别说明：这是一份保姆级安装指南，我会一步步教你怎么装怎么用，哪怕你从来没写过代码也能学会！

## 📚 目录
1. [安装前准备](#1)
2. [一键安装步骤](#2)
3. [常用功能使用教程](#3)
4. [自定义设置教程](#4)
5. [常见问题解决](#5)

---

<a id="1"></a>
## 1. 安装前准备
你只需要准备这几样东西，没有的话我会教你怎么装：

### 1.1 系统要求
- ✅ Mac电脑（macOS 12+）或者 Linux 系统（Ubuntu 20.04+）
- ❌ Windows系统需要先装WSL（Windows Subsystem for Linux），不会装的话可以问我
- 至少4G内存，10G空闲硬盘空间

### 1.2 需要安装的软件
#### 1.2.1 安装 Node.js
Node.js是运行JavaScript的环境，就像你手机上的iOS/Android系统。

**Mac安装方法：**
打开终端（按F4，搜索"终端"），输入：
```bash
brew install node@20
```
如果没有brew的话，先输入这个装brew：
```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
```

**Linux安装方法：**
打开终端，输入：
```bash
curl -fsSL https://deb.nodesource.com/setup_20.x | sudo -E bash -
sudo apt-get install -y nodejs
```

**验证是否安装成功：**
终端输入：
```bash
node -v
```
如果显示 `v20.x.x` 就说明装好了。

#### 1.2.2 安装 Docker
Docker就是我们之前说的"隔离盒子"，用来安全地运行AI。

**Mac安装方法：**
直接去官网下载：https://www.docker.com/products/docker-desktop/
下载完拖到应用程序里就行，打开一次让它运行。

**Linux安装方法：**
终端输入：
```bash
sudo apt-get update
sudo apt-get install -y docker.io
sudo systemctl start docker
sudo systemctl enable docker
sudo usermod -aG docker $USER
```
装完重启一下电脑。

**验证是否安装成功：**
终端输入：
```bash
docker -v
```
如果显示版本号就说明装好了。

#### 1.2.3 安装 Claude Code
Claude Code是Anthropic官方的命令行工具，是NanoClaw的"大脑"。

安装方法：
去官网下载：https://claude.ai/download
按照提示安装就行，装完终端输入 `claude` 能运行就可以。

---

<a id="2"></a>
## 2. 一键安装步骤
所有准备工作做好后，安装NanoClaw只需要3步！

### 步骤1：下载代码
打开终端，输入：
```bash
git clone https://github.com/qwibitai/nanoclaw.git
cd nanoclaw
```

### 步骤2：启动安装程序
输入：
```bash
claude
```
然后Claude Code会启动，在Claude的提示符里输入：
```
/setup
```

### 步骤3：按照提示操作
Claude会一步步引导你完成安装：
1. 会问你要Anthropic的API Key（去 https://console.anthropic.com/ 申请）
2. 会问你想绑定哪个聊天渠道（微信、WhatsApp、Telegram等）
3. 会自动配置容器、数据库等
4. 全部配置完会自动启动服务

### 恭喜！安装完成了！
安装完你就可以在你选择的聊天软件里和它对话了，默认触发词是 `@Andy`（可以改）。

---

<a id="3"></a>
## 3. 常用功能使用教程
### 3.1 基础对话
在你绑定的聊天软件里，直接@它就可以对话：
```
@Andy 今天北京天气怎么样？
@Andy 帮我写一份年终总结
@Andy 给我讲个笑话
```

### 3.2 定时任务（最实用的功能！）
你可以让它定时帮你做事情，就像雇了个小助理：

#### 例子1：每天早上发天气预报
```
@Andy 每天早上8点，给我发北京的天气预报，包括温度、风力、是否下雨
```

#### 例子2：每周总结工作
```
@Andy 每周五下午6点，查看我Documents/工作目录下的所有文档，帮我总结这周完成了哪些工作
```

#### 例子3：监控网站状态
```
@Andy 每30分钟检查一次我的网站 https://example.com 是否能正常访问，如果打不开立刻告诉我
```

#### 查看所有定时任务
```
@Andy 列出所有的定时任务
```

#### 暂停/删除任务
```
@Andy 暂停天气预报的任务
@Andy 删除每周总结的任务
```

### 3.3 让它帮你处理本地文件
你可以允许它访问你电脑上的文件夹，让它帮你处理文件：

#### 例子1：整理下载文件夹
```
@Andy 帮我整理Downloads文件夹，把图片放到Images文件夹，文档放到Documents文件夹，安装包放到Installers文件夹
```

#### 例子2：分析销售数据
```
@Andy 查看我Documents/销售数据.xlsx文件，帮我分析这个月哪个产品卖得最好，利润最高
```

#### 例子3：自动写文档
```
@Andy 读取我项目里的所有代码文件，帮我生成一份README文档
```

### 3.4 多群聊管理
如果你把它加到多个群里，每个群的记忆是完全隔离的，不会串台：
- A群说的话B群完全不知道
- 每个群可以设置不同的功能
- 你可以在私人聊天里管理所有群

---

<a id="4"></a>
## 4. 自定义设置教程
NanoClaw最大的优点就是可以完全按照你的喜好定制，而且不用写代码，直接说就行！

### 4.1 修改基本设置
#### 例子1：改名字/触发词
```
@Andy 把你的名字改成小助手，以后我喊@小助手你再回答
```

#### 例子2：改回答风格
```
@Andy 以后回答要简洁一点，不要说多余的话
@Andy 回答的时候要幽默一点，多用点表情
@Andy 回答要专业严谨，像正式的工作报告
```

#### 例子3：设置默认行为
```
@Andy 以后我问你问题，你要先给结论，再解释原因
@Andy 每次回答完都问我还有没有其他需要
```

### 4.2 添加新的聊天渠道
你可以让它同时在多个聊天软件里工作：
```
/add-whatsapp  # 添加WhatsApp渠道
/add-telegram  # 添加Telegram渠道
/add-discord   # 添加Discord渠道
/add-gmail     # 添加Gmail渠道
```
输入对应的命令后，Claude会引导你完成配置。

### 4.3 安装技能
NanoClaw有很多现成的"技能"，就像给手机装APP一样：
```
/add-github    # 加GitHub功能，可以帮你管理代码仓库
/add-calendar  # 加日历功能，可以帮你安排会议
/add-todo      # 加待办事项功能
```

### 4.4 高级自定义（想改什么直接说）
只要你能想到的，都可以让它改：
- "帮我加个功能，有人@我的时候自动回复我在忙"
- "以后收到带附件的邮件，自动保存到我指定的文件夹"
- "每周一自动帮我生成上周的工作报告，发给我的领导"
- "如果我的服务器CPU超过80%，立刻给我发微信提醒"

它会自动修改代码实现你要的功能，不用你动手！

---

<a id="5"></a>
## 5. 常见问题解决

### Q1：安装失败了怎么办？
**A：** 不用慌，直接在Claude里输入 `/debug`，它会自动检查哪里出了问题，帮你修复。99%的问题它都能自己解决。

### Q2：机器人不回复我怎么办？
按顺序检查：
1. 看看NanoClaw服务是不是在运行
2. 检查你是不是@了正确的触发词
3. 看看网络是不是正常
4. 实在不行就重启服务：终端输入 `npm run start`

### Q3：怎么更新到最新版本？
```bash
cd nanoclaw
git pull
claude
/setup
```
它会自动帮你升级到最新版本，不会丢失你的配置和数据。

### Q4：怎么备份数据？
直接把整个 `nanoclaw` 文件夹复制一份就行，所有数据、配置、聊天记录都在里面。

### Q5：忘记Anthropic API Key了怎么办？
去 https://console.anthropic.com/ 重新生成一个，然后在 `.env` 文件里修改 `ANTHROPIC_AUTH_TOKEN` 就行。

### Q6：我想换个大模型用可以吗？
**A：可以**，支持任何兼容Anthropic API格式的模型，比如：
- 本地运行的模型（用Ollama）
- 百度文心一言
- 阿里通义千问
- 腾讯混元
- 字节豆包

只要在 `.env` 文件里配置：
```bash
ANTHROPIC_BASE_URL=https://你的模型API地址
ANTHROPIC_AUTH_TOKEN=你的模型API密钥
```

---

## 🎉 你已经完全学会了！
现在你有了一个完全属于你自己的AI助手，它可以帮你做太多事情了，慢慢探索吧！

如果遇到搞不定的问题，直接问我就行~ 😊
