# 可选CAD连接参考

当前任务请读 [01_给接手AI.txt](../01_给接手AI.txt)。打印现成3MF只需要Bambu Studio；需要AI自动看改机械模型时，再按实际安装的软件配置CAD MCP。EasyEDA Pro及easyeda-mcp-pro可选。

`SolidWorks_MCP_已用源码.zip`是本机既有SolidWorks MCP源码快照，来自[hjbaard/SolidWorks-MCP](https://github.com/hjbaard/SolidWorks-MCP)，基础提交为`0148718d8008a5a356bb1674746e84608a151986`，含本地连接补丁。压缩包自带README、pyproject和操作指南；需要已安装并可用的SolidWorks与Python。没有附CAD安装程序或许可证。

`config.example.toml`是示例，不会自动安装。按需合并所用段落、替换为当前机器实际路径，保留已有配置。FreeCAD段落仅是连接方式参考，需另行安装相应服务端及FreeCAD端插件；不是包内已经完整安装的环境。检查实际连通状态后再操作CAD。
