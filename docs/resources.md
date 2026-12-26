# 《霜炎传》本地资源指南

[返回首页](../README.md)　·　[逐项清单](../tools/requirements.tsv)　·　[检查与组装脚本](../tools/local_project.py)

## 两个入口

- **展示版**直接打开 [game/project.godot](../game/project.godot)。只需要从 LFS 获取模型和字体。可切换构件、运行公开测试、打包展示场景。
- **剧情版**由 `game/` 的共享模块、`runtime/` 的场景与界面、你自行准备的兼容资源共同组成。这里不提供资源包下载。没有这些文件时请使用展示版。

## 兼容包要有什么

下列路径均相对于本地资源包的 `game/`。只使用有权在本地使用、来源可信的文件。包中包含可执行的 GDScript，导入前请检查代码。

| 需要自备 | 工程用在哪里 |
| --- | --- |
| `data/part1/` 与 `data/part2/` | 两卷独立的动作、时间轴、碰撞、文本、存档字段、形状与音频数据。完整入口会切换分卷，因此需要两套 |
| `data/world3d_layouts.json` 及其他 HD-2D 映射 | 连接地形、场景、角色、武器与演出 |
| `view/sy_cutscene_cues.gd` | 与剧情逐帧对应的镜头和人物走位表 |
| `models/sy_cast_relief.glb` 与 `assets/hd2d/` | 角色、立绘、动画、地表、界面、战斗特效和声音 |

本仓库不含 SWF、ActionScript 反编译输出、台词表、角色图像或原声。公开的 [解释器](../game/src/shared/sy_actions.gd)负责执行兼容指令，没有捆绑剧情程序。工具目录里的源表读取、编译和地图处理脚本用于研究数据管线。它们各自还需要本地中间文件，不提供从 SWF 到完整游戏的一键转换。

## 先检查，再组装

假设资源包在仓库旁的 `sy-pack/game`，目标是尚不存在的 `sy-local`。在公开仓库根目录执行以下命令。检查与组装只使用 Python 3.10+ 标准库，全程离线。

```sh
python3 tools/local_project.py --pack ../sy-pack/game
python3 tools/local_project.py --pack ../sy-pack/game --out ../sy-local
godot --headless --path ../sy-local --import
godot --path ../sy-local
```

默认从上部进入。启动下部可执行 `godot --path ../sy-local -- --part2`。两卷共用 [shuangyan_hd2d.tscn](../runtime/scenes/shuangyan_hd2d.tscn)。在本地组装目录下，可以用 `godot --headless --audio-driver Dummy --script res://tests/episode_switch_test.gd` 检查两卷标题往返。

缺件时工具逐条列出路径或目录里的数量差异，退出码为 2。它检查关键文件是否非空、是否仍是 LFS 指针、所列 JSON 能否解析，以及各素材组的最低文件数。数量相同仍可能有错图、错音或版本不匹配，需要实际导入和测试。

组装过程只向新目录复制文件，跳过缓存、存档目录和编辑器元数据。它使用独立的本地用户目录，不迁移已有进度。组装后的项目、导出物和测试产生的文件请保留在仓库外。部分开发测试使用 POSIX 临时目录，跨平台运行前需调整测试路径。

## 检查公开版

不传参数的 `python3 tools/local_project.py` 只检查展示版主要文件。用 `python3 tools/local_project.py --pack game` 可观察缺少剧情包时的报告。运行资源清单工具前无须安装 Blender。

要研究建模过程，请在副本里准备 `art/` 与 `game/models/`，再用 Blender 5.3 的后台模式执行 `blender --background --factory-startup --python tools/sy_kit.py`。脚本会清空当前建模场景并重写对应的模型文件。展示版已经带有模型，日常运行不用执行这一步。
