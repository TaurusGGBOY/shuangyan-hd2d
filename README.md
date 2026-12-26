![霜炎传 · 霜岭、云桥与火色飞檐。为本仓库创作的仙侠题图](docs/cover.webp)

<h1 align="center">霜炎传　上卷 · 下卷</h1>
<p align="center"><b>千禧年的 Flash 仙侠 RPG　 ❄　 Godot 4.8 HD-2D 重制工程</b></p>
<p align="center"><a href="game/src/shared/sy_stage.gd">上卷与下卷</a>　✧　<a href="game/gallery.gd">云上器物谱</a>　✧　<a href="docs/resources.md">自备资源</a>　✧　<a href="docs/credits.md">鸣谢</a></p>

当年在浏览器里玩汗青的《霜炎传》，上部结束后，还有一个问题要留到下部才知道答案。存下来的进度，下次打开还能不能接上？

这个爱好者项目把上下部放进同一套 Godot 工程。旧时间轴仍按自己的节奏走，镜头、天气、人物动作和水面由三维场景来画。**公开版可直接参观 43 件场景构件，测试帧跳转与地形。** 两卷的剧情、原始 Flash 文件和配音不在下载内容中。

## ❄　上卷停在哪一帧

一段对白停住时，画面里的水还在流。这里有两套时钟。

- **剧情时钟**由[舞台](game/src/shared/sy_stage.gd)推进。上部每秒 12 帧，下部 13 帧。[指令解释器](game/src/shared/sy_actions.gd)维护每个影片剪辑的局部变量，处理按键、跳帧和父子层级。
- **画面时钟**由[场景预览器](runtime/view/environment_preview.gd)更新。[地形构建器](game/view/sy_map_builder_3d.gd)把地块拼成台阶与水岸，[天气](game/view/weather.gd)和[战斗镜头](runtime/view/sy_battle_director.gd)独立更新。

## ✦　云上器物谱

<img align="left" width="48%" src="docs/gallery.webp" alt="Godot 实拍，水面转台上的石拱桥">

从一座石拱桥开始。转到侧面看桥洞，再翻到廊亭、铸炉和渡船。桥面有多宽、台阶有多高，都能从模型上直接看出来。

<kbd>←</kbd> <kbd>→</kbd> 翻页　 <kbd>空格</kbd> 暂停或继续　 <kbd>Esc</kbd> 离开

左图为公开版实拍。顶部是原创概念题图。[构件脚本](tools/sy_kit.py)里可以找到屋顶的曲线和每根柱子的位置。

<br clear="all">

### 点亮水面

安装 Git、Git LFS、Godot **4.8** 和 Python **3.10+**。以下示例假定引擎命令为 `godot`。

```sh
git clone https://github.com/TaurusGGBOY/shuangyan-hd2d.git
cd shuangyan-hd2d
git lfs install --local
git lfs pull
python3 tools/local_project.py
godot --headless --path game --import
godot --path game
```

也可以用编辑器打开 [game/project.godot](game/project.godot)，等资源导入完成后按 <kbd>F5</kbd>。模型和字体由 LFS 提供，缺件时先在仓库根目录重新执行 `git lfs pull`。

<details>
<summary><b>跑一段两帧的小测试，或把器物谱打成 PCK</b></summary>

```sh
python3 tools/inspect_mesh.py
godot --headless --path game --script res://verify.gd
mkdir -p dist
godot --headless --path game --export-pack Gallery ../dist/gallery.pck
godot --main-pack dist/gallery.pck
```

[公开测试](game/verify.gd)让变量从 7 变成 10，再回到第一帧，检查它是否恢复为 7。还会逐一检查模型、翻页、暂停、水位和台阶。PCK 需用 Godot 运行，只含展示工程。

</details>

## ✧　下卷接住什么

[存档模块](game/src/shared/save_store.gd)区分普通进度与通关记录。下部读入上部记录时，按字段筛选可继承的内容。要追踪这个过程，可以从[继承测试](runtime/tests/inherit_test.gd)开始，再读[上下部切换测试](runtime/tests/episode_switch_test.gd)。

[两卷共用的主场景](runtime/scenes/shuangyan_hd2d.tscn)与 [29 份测试及辅助脚本](runtime/tests)保存在 `runtime/`。要进入剧情，需要另备有权使用的两卷兼容数据、演出走位模块和视听素材。只有 SWF 无法启动。详见[离线检查、组装和分卷启动](docs/resources.md)。

## ❖　留一封信

欢迎用自制的小时间轴、按键序列或地形样例提交改进。反馈问题时请标出上部或下部、引擎版本、复现步骤和实际结果。请勿上传原版文件、反编译输出、角色素材、存档和声音样本。

原作《霜炎传》上、下部作者为**汗青**。本仓库是 TaurusGGBOY 维护的非官方爱好者项目，源码公开供技术研究、学习交流与怀旧，维护者不以此盈利。原作及第三方权益归各自权利人，本项目不代表官方授权或关联。代码和美术未附统一开源许可证。字体、引擎与工具各自的说明见[许可与来源](docs/credits.md)。

<p align="center">❄　　　上卷收霜　　·　　下卷燃灯　　　✦</p>
