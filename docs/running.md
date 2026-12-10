# 运行与验证

## 受控回滚演示

按 README 构建后，用另一套本地配置启动中继。脚本输入固定，两个客户端额外延迟收到的输入 66 毫秒，便于触发可重复的回滚。每端运行 480 帧，每 60 帧比较一次状态摘要。报告保存确认命中次数、回滚数及完整末帧状态。

```shell
python server/make_config.py --out local/replay --scripted --delay-ms 66
python server/relay.py --config local/replay/relay.json --ready local/replay/ready.json --report local/replay/relay-report.json --duration 120
```

两个客户端需分别启动。待两个窗口均显示验证完成，可在第三个终端比较结果。

```shell
python tools/run_demo.py --adl "/path/to/adl" --profile local/replay/player1.json --report local/replay/result1.json
python tools/run_demo.py --adl "/path/to/adl" --profile local/replay/player2.json --report local/replay/result2.json
python tools/verify_demo.py local/replay/result1.json local/replay/result2.json
```

独立演示已在两个本机 AIR 实例及真实 TCP 中继上验证。两端均完成 480 帧和 8 次状态校验，确认命中数均为 15，末帧数值状态一致。该实验检测回滚与表现确认，完整 BVN 角色和公网环境需要各自的验收。

## TLS 中继

服务端使用 Python 标准库。TLS 模式需要部署方提供服务证书和私钥。使用客户端可解析且与证书匹配的主机名。用 `--bind` 设定服务器应监听的接口，用 `--port` 设定端口。下面的名称和路径是占位符。

```shell
python server/make_config.py --out local/tls --tls --host relay.example.invalid --port 39443
python server/cloud_relay.py --config local/tls/relay.json --cert /path/to/certificate.pem --key /path/to/private-key.pem --bind LISTEN_ADDRESS --port 39443 --report local/tls/relay-report.json
```

如果演示客户端需使用部署方指定的信任根，生成玩家配置时可传 `--ca /path/to/ca.der`。该路径应能被客户端读取。每位玩家只获取自己的玩家配置。运行目录中的席位凭据、管理值及 private key 与仓库内容分开保管。

## 中继回归测试

```shell
python server/test_battle_relay.py
python server/test_relay.py --seconds 3
```

测试使用回环链路上的短时监听器，覆盖认证、房间隔离、重复席位、协议输入、回合消息以及 10 房间的节奏化转发。它们测量中继行为。AIR 客户端中的状态一致性由前述双端演示独立验证。
