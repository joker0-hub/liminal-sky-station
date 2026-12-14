<div align="center">

# LIMINAL 天空车站

**A World Between Dreams · 基于 Godot 4.7.2 与 Blender 构建的实时云端铁道车站**

[![Live Demo](https://img.shields.io/badge/在线体验-进入天空车站-d9b17a?style=flat-square&logo=googlechrome&logoColor=f0cb98)](https://joker0-hub.github.io/liminal-sky-station/)
[![Godot 4.7.2](https://img.shields.io/badge/Godot-4.7.2-478cbf?style=flat-square&logo=godotengine&logoColor=white)](https://godotengine.org/)
[![Renderer](https://img.shields.io/badge/Renderer-Forward%2B%20%7C%20WebGL%202-1e3552?style=flat-square)](#技术架构与网页优化)
[![OpenVDB](https://img.shields.io/badge/Clouds-OpenVDB-2f4b6e?style=flat-square)](#场景来源与重新导入)

<br>

### [▶ 点击在线进入天空车站（GitHub Pages）](https://joker0-hub.github.io/liminal-sky-station/)

[![LIMINAL 天空车站开场，点击进入在线网页版](docs/sky-station-opening.webp)](https://joker0-hub.github.io/liminal-sky-station/)

<sub>在浏览器里漫游湿润青石月台、登上进站列车、飞入桥下云海。网页版经 Web 几何实例化与分级压缩后，首次传输量约 **39.5 MB**，采用 22 个内容寻址分片并发拉取、断流自动续传与 Cache API 本地持久化缓存，回访即可快速进站。</sub>

</div>

---

## 三时刻氛围 · 同一座月台的光影流转

支持在 **晴昼 / 黄金暮光 / 蓝调星夜** 之间平滑过渡，天空散射、银河星场、体积云调色、拱窗斜光、复古壁灯与湿润青石薄水倒影实时联动。

<table>
  <tr>
    <td width="33.3%" align="center">
      <img src="docs/gallery-day-platform.webp" alt="晴昼时刻 · 月台实机画面" />
      <br />
      <strong>晴昼时刻</strong>
      <br />
      <sub>拱窗斜光束 · 金色浮尘 · 清澈青石薄水倒影</sub>
    </td>
    <td width="33.3%" align="center">
      <img src="docs/gallery-dusk-platform.webp" alt="黄金暮光 · 月台实机画面" />
      <br />
      <strong>黄金暮光</strong>
      <br />
      <sub>桃金晚霞 · 暖色云海 · 复古壁灯初亮</sub>
    </td>
    <td width="33.3%" align="center">
      <img src="docs/gallery-night-platform.webp" alt="蓝调星夜 · 月台实机画面" />
      <br />
      <strong>蓝调星夜</strong>
      <br />
      <sub>新月倒影 · 银河拱顶 · 鎏金暖光壁灯</sub>
    </td>
  </tr>
</table>

---

## 实机画面 · 多机位与细节展示

<table>
  <tr>
    <td width="50%" align="center">
      <img src="docs/gallery-night-viaduct.webp" alt="蓝调星夜桥拱仰视" />
      <br />
      <strong>银河拱顶与云端列车</strong>
      <br />
      <sub>桥拱仰视视角下的星夜穹顶、大挂钟与跨空高架钢拱</sub>
    </td>
    <td width="50%" align="center">
      <img src="docs/gallery-dusk-overlook.webp" alt="黄金暮光云海俯瞰" />
      <br />
      <strong>云海俯瞰与远景浮城</strong>
      <br />
      <sub>OpenVDB 桥下体积云谷与多层次远景云海浮城剪影</sub>
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <img src="docs/gallery-carriage.webp" alt="车厢内部实机画面" />
      <br />
      <strong>登车探索 · 车厢内装</strong>
      <br />
      <sub>暖米弧形顶棚、人字纹绒面座椅、复古壁灯与窗外流云</sub>
    </td>
    <td width="50%" align="center">
      <img src="docs/gallery-night-hud.webp" alt="蓝调星夜悬浮 HUD 界面" />
      <br />
      <strong>极简悬浮 HUD 与空间声景</strong>
      <br />
      <sub>一键切换机位、开关车门、演示进站、三时刻与动态声波控制</sub>
    </td>
  </tr>
</table>

---

## 核心特色

- **光影与材质还原**：桌面端采用 Godot 4.7.2 `Forward+`（SSR、SSAO、SSIL、体积雾与 4K 软阴影），网页端以 `WebGL 2` 兼容渲染精确对齐；月台青石保留 Blender 烘焙受光与薄水膜湿度分布，并搭配独立实时平面反射机位。
- **克制的微动态与生命感**：拱窗斜光内的金色浮尘、微风轻拂的燕尾旗与绣球花、桥下体积云与远景浮城的视差流动、湿石板薄水微风涟漪、远空滑翔飞鸟，以及读取系统当地时间每秒走动的车站大挂钟与报时塔。
- **列车进站与机械登车**：进入车站后列车从西侧驶入月台、减速停稳并自动展开翻盖与四级登车踏梯（约 2.4 秒机械联动动画），支持随时开关门、上下车探索或重播进站演示。
- **多总线空间声景**：内置高空微风、车厢低通隔窗混音、梦境钢琴 / 八音盒氛围乐，以及进站三音阶钟琴、速度调制铁轨低鸣、气刹泄压、机械踏梯与整点 / 半点报时钟声。

---

## 操作指南

| 操作 / 快捷键 | 功能说明 |
| :--- | :--- |
| `1` / `2` / `3` / `4`（或 `F1`–`F4`） | 依次平滑切换 **月台 / 云海 / 桥拱 / 车厢** 四个精选机位 |
| `Tab` 或 `W A S D`（月台 / 车厢机位） | 进入第一人称步行探索，鼠标环视，`Esc` 释放光标 |
| 左键拖动 / 右键平移 / 滚轮 / `W A S D` + `Q E` | **云海机位** 下自由环视、平移、推进与升降，`Home` 复位起始机位 |
| `F` 或底栏「购票」 | [领取东线乘车券](docs/platform-life.md)。移动鼠标看折光，点击或按空格翻面读信。书写中再次点击可显示全文，`Esc` 收起 |
| `E` | 开关站台侧车门并联动展开 / 收起四级登车踏梯 |
| `T` | 重播列车发车与西侧进站演示（自动先收梯关门） |
| `N`（或 `F5` / `F6` / `F7`） | 循环或直接切换 **晴昼 / 黄金暮光 / 蓝调星夜** 氛围 |
| `M` | 切换总声音静音（右上角可独立开关「环境音」与「BGM」） |
| `H` / `Esc` | 隐藏或恢复 HUD 控制栏 |

---

## 技术架构与网页优化

针对重资产 3D 网页场景常见的首屏久等与弱网断流问题，Web 构建管线（[`tools/export_web.py`](tools/export_web.py) + [`tools/optimize_web_meshes.mjs`](tools/optimize_web_meshes.mjs) + [`web/index.html`](web/index.html)）做了端到端专项优化：

- **Web 资产瘦身**：在隔离临时工程中执行网格等价实例化去重、高面数道具分级简化（同时严格保护拱窗四叶草铁艺窗花与车厢近景弧面）、轨道道砟底床轻量重建、跨 GLB 重复贴图去重与浏览器分级纹理压缩；`index.pck` 压缩传输体积从 **88.76 MB 降至 29.80 MB（-66.4%）**，首次含引擎总传输仅约 **39.5 MB**。
- **高可靠分片并发加载**：构建产物自动按内容哈希切分为 **22 个 2–4 MB 分片**（保留 `.wasm` / `.pck` 后缀享受 CDN 自动 gzip），首屏 2K 封面图优先呈现不阻塞；下载器以 4 路并发拉取，内置 15 秒停滞超时检测、逐片严格字节校验与指数退避自动重试。
- **断点续传与回访秒开**：每个校验通过的分片即时持久化至浏览器 `Cache API`，网络中断后点击「继续加载」可原地断点续传，二次访问实现 **0 字节网络下载快速进站**，版本更新后自动清理历史旧分片。
- **自适应渲染预算**：画布上限 2560 × 1440，3D 渲染按屏幕刷新率自适应（最高目标 90 FPS），掉帧时优先调节体积云步进采样与内部缩放比例，UI 始终保持原生锐利。

---

## 本地运行与网页构建

### 桌面版（Godot 4.7.2 Forward+）

克隆源码时需启用 Git LFS 下载车站主模型：

```bash
git lfs install
git clone https://github.com/joker0-hub/liminal-sky-station.git
```

安装 Godot 4.7.2 后，双击 `启动天空车站.cmd` 启动（默认 1600 × 900 原生分辨率 `Forward+` 渲染），或直接使用 Godot 编辑器打开 `project.godot`。

### 网页版构建与本地预览

安装 Godot 4.7.2 Web 单线程导出模板与 Node.js 22+ 后运行：

```bash
# 在隔离临时目录优化网格/纹理并输出分片构建至同级 ../liminal-godot-web/
python tools/export_web.py

# 启动本地静态服务并打开浏览器预览（或直接双击 预览网页版.cmd）
python tools/preview_web.py
```

- 在网址后追加 `?quality=2k` 可锁定画布原生分辨率；
- 追加 `?stats` 可在浏览器开发者工具中通过 `window.liminalRender` 查看实时帧率、Draw Calls、三角形数与缩放比例，通过 `window.__liminalLoaderStats` 查看分片缓存与加载耗时统计。

---

<details>
<summary><strong>场景来源与 Blender 重新导入管线（展开查看详情）</strong></summary>

<br>

### 场景与资产来源

- **`assets/v048/`**：保留原场景可见的桥拱、棚架、轨道、列车内外、候车道具、站牌、远云和浮城。两节车厢连同车门转轴和车内灯整体联动移动；Godot 灯光沿用 v048 灯具的位置和朝向。月台青石保留 Blender 原材质颜色、粗糙度与薄水膜，复用 Cycles 烘焙漫反射受光，并结合独立实时反射机位渲染薄水倒影。
- **`assets/volume/`**：源自 `桥下云海_v042_侧光.vdb` 的 `density` 与 `sunlit` 网格，经重塑在桥墩间形成高低错落的云团和云谷；远云和浮城沿用 v048 画片与 UV 排布。
- **材质与细节校准**：站房、桥体与列车外壳按 v048 成片校准；棚架玻璃沿用掠射反射，车头/车侧/车顶使用源文件板缝、铆钉与磨损贴图；体积光集中在高窗附近，窗格在月台石板上投射清晰长影；道砟沿轨床铺入不规则多面体玄武岩碎石。
- **灯光与反射优化**：站台长椅与行李箱使用高分辨率底色贴图并恢复凹凸与粗糙度；平面反射在镜头静止时最高以 900px 高度渲染，走动与列车运行时自适应降分辨率，地面离开画面时自动暂停更新；站台与车厢壁灯使用独立玻璃罩、暖色灯泡与局部点光源。

### 从 Blender 重新导出资产

由 Blender 5.2 后台打开 v048 工程，分别用 `--python` 运行以下脚本（在 `--` 后传入输出路径）：

1. 烘焙月台与天空：`tools/bake_v048_floor.py`、`tools/render_v048_sky.py`、`tools/export_v048.py`；
2. 导出登车动画轨迹：`tools/export_v048_boarding.py` → `assets/v048/boarding-v048.json`；
3. 烘焙石板光照与表面图：`tools/bake_v048_light.py`（传 `--light` / `--surface` 及对应 EXR 路径）；
4. 烘焙灯罩反射贴图：`tools/render_v048_sky.py`（在 `--` 后传 `assets/textures/sky-glass-v048.exr --reflection`）；
5. 转换并塑形 OpenVDB 体积云：在已安装 OpenVDB、NumPy、SciPy 的 Python 环境中依次运行：
   ```bash
   python tools/convert_v048_cloud.py <source.vdb> assets/v048/v048.json assets/volume
   python tools/shape_v048_clouds.py assets/volume
   ```

</details>
