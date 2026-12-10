# BVN_online

BVN_online 公开 BVN 3.8.8.5 联机项目的回滚实现。ActionScript 客户端维护确定性战斗状态、预测远端输入并在输入到达后重演。Python 服务端负责两席位配对和消息转发，战斗胜负及一致性由客户端计算。

仓库包含实际的回滚核心、BVN 接入层、可独立运行的无素材演示，以及 TCP 和 TLS 中继。原版游戏、反编译源码、角色和地图资源由各自的权利方管理。演示使用本仓库的回滚核心，运行所需的编译器和 AIR SDK 需单独取得。

## 项目结构

| 目录 | 职责 |
| --- | --- |
| [client/core](client/core) | 输入历史、预测、回滚窗口、隔帧快照、状态摘要和确认后表现日志 |
| [client/bvn-adapter](client/bvn-adapter) | 对局驱动、角色与实体快照、MovieClip 时间轴、对战大厅和结算的 BVN 接入层 |
| [client/demo](client/demo) | 使用相同回滚核心的独立 AIR 演示 |
| [server](server) | Python 房间中继、TLS 监听、运行配置生成和测试 |
| [tools](tools) | 演示构建、双席启动、结果核验及发布内容审计 |

## 本机运行

准备 Python 3.11 或以上版本、Java 17、Apache Flex 4.16.1，以及包含 `airglobal.swc` 和 `adl` 的 AIR SDK。以下命令从仓库根目录执行。Windows 下可将命令里的 `adl` 路径指向 `adl.exe`。

```shell
python tools/build_demo.py --flex-sdk "/path/to/flex" --airglobal "/path/to/airglobal.swc"
python server/make_config.py --out local/demo
python server/relay.py --config local/demo/relay.json --ready local/demo/ready.json --report local/demo/relay-report.json --duration 600
```

保持中继运行，另开两个终端分别启动 P1 与 P2。每个窗口可用 A／D 或方向键移动，J 攻击，Esc 退出。启动脚本给两个实例分配不同的 AIR 应用 ID。

```shell
python tools/run_demo.py --adl "/path/to/adl" --profile local/demo/player1.json
python tools/run_demo.py --adl "/path/to/adl" --profile local/demo/player2.json
```

`make_config.py` 生成新的房间凭据。玩家仅需各自的 `player1.json` 或 `player2.json`，服务端的 `relay.json` 留在本地。运行配置、证书、日志和编译产物使用 Git 忽略目录。TLS 部署和演示复测见[运行与验证](docs/running.md)。

## 回滚实现

[回滚机制](docs/rollback.md)说明帧编号、预测输入、隔帧快照、确认边界、可重演的实体和副作用。[BVN 接入说明](docs/bvn-adapter.md)给出接入完整游戏需要提供的引擎钩子及客户端与中继的交互。

本仓库代码与文档采用 [MIT 许可证](LICENSE)。
