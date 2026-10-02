# EasyEDA MCP只读连接核收与PCB停点

用户追加后要求先收尾机械，25键PCB作为后续独立扩展。本记录不代表电路/制板验收。

- `easyeda_health_check`：status=ok，version/extension_version=1.0.1，node=v24.18.0，profile=full，stdio，bridge_connected=true，extension_version_mismatch=false、registry_mismatch=false。
- `easyeda_bridge_status`：connected=true，active_port=49620，dev_mode=false。bridge_version=1.0.0是桥协议字段，不能单凭它认定extension1.0.1不匹配；健康检查已单独返回false mismatch。
- 只读端口检查：127.0.0.1:49620 LISTEN，PID7268，node.exe；命令指向 `E:/AI_codex_workspace/AI_CAD/MCP/easyeda-mcp-pro-runtime/node_modules/easyeda-mcp-pro/dist/index.js`。
- 配置只读核对 `C:/Users/sanduo/.codex/config.toml` 对应easyeda-mcp-pro，command/args同上，BRIDGE_HOST127.0.0.1、BRIDGE_PORT49620。未输出凭据、改配置、启动第二实例、终止其它会话或改变共享权限。

在用户较早授权“设计完机械再做适合PCB”之后，当前原生工程为null、文档为主页tab_page1，创建了新的空草稿 `FPGA-Piano25-Scan-v001`，UUID `1447f17a273241109956b25caca2e4a9`。打开此草稿，未覆盖已有工程。尝试 `DMT_Board.createBoard([])` 的受控API调用15秒超时，随后的工程树data=[]，未重试。少量库检索可用，但搜索结果不代表选型、焊盘或原理图已验证。

用户最新要求先收尾后，未再进行PCB写入。下次先health_check/bridge_status，只在端口归属清楚的已连接实例操作；复核草稿是否仍为空、创建板子是否需原生对话框，不重复创建项目。双触点规格未锁定，候选五块相同60×50mm带槽无源扫描板，扫描/力度均在FPGA内，接口先COM/A/B短线外接，不加MCU。暂无PCB/ERC/DRC/Gerber，未下单。

API调用依据：[创建工程](https://prodocs.lceda.cn/cn/api/reference/pro-api.dmt_project.createproject.html)、[打开工程及未保存数据警告](https://prodocs.lceda.cn/cn/api/reference/pro-api.dmt_project.openproject.html)、[创建板子](https://prodocs.lceda.cn/cn/api/reference/pro-api.dmt_board.createboard.html)。
