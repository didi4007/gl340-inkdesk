# 来源与使用说明

本项目是个人 DIY 工具，与设备厂商、AIHOT 无隶属关系。仅为上述指定设备提供下载和本地使用。没有授予第三方商标、内容或原厂固件的权利。

- 接收程序的屏幕初始化和引脚定义改编自 [fanhuanji/VUSION4.2BWR_GL340](https://github.com/fanhuanji/VUSION4.2BWR_GL340/tree/58b83a019a7aae9023055360227b03d159c87781)，保留 [MIT 许可](receiver/LICENSE)。本项目增加五线有线接收、数据校验和刷新应答。
- 两个 C3 内存镜像使用 [Espressif ESP-IDF 5.5.6](https://github.com/espressif/esp-idf/tree/v5.5.6)，附 [Apache 2.0 许可](ESP-IDF-LICENSE)。参见 [ESP-IDF 的第三方组件许可](https://github.com/espressif/esp-idf/tree/v5.5.6/components)。
- 主机环境在首次运行时从上游获取 [uv](https://github.com/astral-sh/uv)、Python、[esptool](https://github.com/espressif/esptool) 和 pySerial 等依赖。各依赖按上游许可使用。
- AI 日报来自 [AIHOT](https://aihot.news/)，保留署名、原报链接和二维码。请遵守来源站点使用条款。示例图使用虚构排版文案。
