# 候车区与东端售票亭

进入月台后，初始视角右手边的长椅上摊着书和《The Liminal Post》。旁边的圆桌上放着咖啡和封蜡信，行李箱后面是靠在导览柱上的红伞。转身往东端走，经过两盏路灯和钟塔，就能看到售票处。窗台正对轨道，西侧贴着月湖海报。

按 P 可同时切换陈设、售票亭暖灯和新增碰撞。F5、F6、F7 分别切换晴昼、暮光和星夜。桥下镜头不叠加镜头光晕和景深，开场机位保持静止。

## 领取东线乘车券

点底栏「购票」或按 F，会短暂切到东端窗口。步行到柜台前，面对售票口点击鼠标左键，也能在原地取票。印票器送出一张开往月湖的纪念车票。将鼠标移到票面或用手指拖动，可从不同角度看穹顶、云层和列车。停下鼠标后光泽保持静止，移开或松开拖动时车票回正。点击票面或按空格翻到背面。翻面停稳后，《致旅人》会逐字写完，约需 5.45 秒。中途点击或按空格可直接显示全文，完整显示后再次点击或按空格翻回正面。点「收起」、票面外的空白区域或按 Esc 返回刚才的视角。该体验没有支付、库存或登车限制。

车票随画面缩放，正反面纹理和音效在进入场景时随资源加载。游戏中用 `scripts/ticket_office.gd` 控制取票与收起，用 `shaders/souvenir_ticket.gdshader` 渲染弯曲的纸面。印票声和翻纸声跟随车站音效总线。

票面小景由五层印版组成，天空、远云、拱桥与站房、列车、近云各自在 `ticket-landscape.png` 中占一行。车轮跟随桥面高度，检票章固定在纸上。烫印图 `ticket-die.png` 与票面逐像素对齐。背面的信和沿途站名使用方正舒体。印刷图层保留邮戳、格线和沿途站名，`ticket-ink.png` 单独记录笔迹覆盖率、各字显现时刻和墨色。游戏运行时无需安装该字体。

## 修改和重建

| 文件 | 用途 |
| --- | --- |
| `tools/build_platform_life.py` | 以米为单位生成模型。售票亭、书、桌、报纸和雨伞可分别调整位置，碰撞体根据对应的模型变换定位。 |
| `tools/print_souvenir.py` | 生成纪念票正反面、按钮用字和两段纸张音效。需要 Windows 的 Noto Sans SC Bold、方正舒体（FZSTK.TTF）、Georgia 等字体，以及 NumPy、Pillow、SciPy 和 fontTools。 |
| `tools/booking_smoke.gd` | 用 Godot 的鼠标、键盘输入事件测试底栏、步行购票、倾斜、静止、触屏拖动、翻面、逐字显示、跳过、收起和镜头恢复。运行时加 `--fixed-fps 30`，可在 `--` 后指定截图目录。 |
| `tools/platform_print.py` | 排版书页、报纸、月湖海报、价目表、车票和信封，输出 2048 × 2048 图集。 |
| `scripts/platform_life.gd` | 在原场景上安装组件，设置灯光、绘制距离、风场和碰撞。 |
| `shaders/platform_paper.gdshader` | 以中间折痕为支点，让风掀动报角。两份报纸根据各自位置接收列车气流。 |
| `shaders/coffee_steam.gdshader` | 让三束柔和粒子沿热气上升路径散开。 |
| `shaders/platform_fittings.gdshader` | 木作使用清漆的颜色和粗糙度，漆面铸铁从磨痕中获得粗糙度变化。 |

在项目根目录运行 `python -X utf8 tools/build_platform_life.py`，再用 Godot 4.7.2 重新导入。生成器使用 NumPy、Pillow、项目中的建模工具和 Windows 字体。玩家运行时直接使用 `assets/detail/platform-life.glb` 和 `assets/textures/platform-print.png`。

Blender 副本在集合 **30｜候车区与东端售票亭** 内提供独立物件、候车区、售票处和窗口特写三台相机。报纸使用形态键，热气使用体积散射。要从最新游戏模型另存副本，可在载入原始 v048 站房时运行 Blender 后台脚本 `tools/platform_life_blender.py`，在 `--` 后指定新的 .blend 文件名。Blender 副本与运行时模型分别保存，手工修改副本不会自动改变游戏。

## 光照和天空

在带新票房的站房副本上运行 Blender 后台脚本 `tools/bake_platform_bounce.py`，在 `--` 后传入已建好的临时目录和宽度 4096。脚本将列车、活动踏步和热气排除在静态光照之外。水平接收面采集三次漫反射范围内的间接光，再独立计算 0.62 米范围内的环境遮挡。用 `python tools/pack_platform_bounce.py 临时目录` 将数据写成 `platform-bounce.png`。RGB 保存开平方后的线性光，Alpha 保存可见度。移动桌椅、改变底座尺寸后需要重新生成两组数据，只有改动都在接触范围外时才适合复用遮挡图。

`scripts/station_optics.gd` 负责近距离对焦、镜头光晕和夜空时间。桌面 Forward+ 用实际阴影控制站房体积散射，靠近实物时轻微虚化远景。网页版使用深度遮挡和简化的窗光，不启用桌面景深。天空背景、近处的 OpenVDB 云体、桥间薄雾和远景画片分开着色。云影在建筑、列车、石板和近云之间共用世界坐标。切换到星夜后，向东端上空看，第一颗流星在约 14 秒后出现，之后每个 90 秒时段的出现时刻和方向不同。

## 材质来源

- [Poly Haven · Wood Table 001](https://polyhaven.com/a/wood_table_001) 提供 1K 清漆木纹和粗糙度贴图，使用 CC0 许可。
- [Poly Haven · Blue Metal Plate](https://polyhaven.com/a/blue_metal_plate) 提供 1K 漆面磨痕粗糙度贴图，使用 CC0 许可。

票房内的路线图、库存编号、票价牌、登记簿和票面均由本项目排版。Blender 副本包含窗口模型和内饰。购票与翻面交互由 Godot 运行。
