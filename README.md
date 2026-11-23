# modifyPositioning

更改iOS定位 swift

使用须知: 需要Xcode 需要Xcode 需要Xcode xcode运行完之后不要断开数据线 打开苹果地图 产看当前位置是否已经变更 然后断开数据线 查看当前位置是否是坐标位置 当需要正确位置时 需要重启手机 下次打卡依旧需要在xcode 重新编译重复上述步骤 不重启手机定位会一直保持在坐标位置

将坐标修改为公司坐标  


![Image text](https://raw.githubusercontent.com/yiruchujian/modifyPositioning/master/image-folder/2.jpeg)

![Image text](https://raw.githubusercontent.com/yiruchujian/modifyPositioning/master/image-folder/4.jpeg)

选择 Edit Scheme  


![Image text](https://raw.githubusercontent.com/yiruchujian/modifyPositioning/master/image-folder/1.png)

  
选择Run -> Options -> Defailt Location 选择本地 Location 文件  


![Image text](https://raw.githubusercontent.com/yiruchujian/modifyPositioning/master/image-folder/2.png)

定位改为永久定位 iOS11 一次安装后定位一直在设置位置 当需要正确当前位置时需要 关机重启  
下次使用需要再次在xcode运行  
iOS12及以上 一段时间后会回到位置 暂时没找到是什么问题 希望大家有机会提供 怎么复现的  
所以目前使用场景只能是下班忘记打卡回家用自己电脑安装一下 打卡

iOS 14 beta1 没有效果 暂时没找到原因  
iOS 14 beta1 版本的可以升级 beta2

高德坐标 拾取器： <https://lbs.amap.com/console/show/picker>

---

随机坐标使用流程（randomize_location_area.sh）   
18以上版本  
断开数据线就会恢复正常 没有恢复的话重启一次就行
------------------------

在原始流程基础上加了一层：**每次在 Xcode 运行（Cmd+R）前，脚本会自动在指定区域内随机生成一个坐标写进 `modifyPositioning/Location.gpx`**，Xcode 注入的就是这个新坐标。Swift 代码不用改。

### 一、原理

- `Location.gpx` 通过 Edit Scheme → Run → Options → Default Location 选为模拟定位源。
- `project.pbxproj` 的 `modifyPositioning` target 里挂了一个 Run Script 阶段（`Randomize Location (area)`），**每次构建都执行**（含增量构建）。
- 该阶段调用 `randomize_location_area.sh`，在配置好的多边形区域内取一个随机点，改写 GPX 里生效的 `<wpt>` 行（被注释的示例行不动）。

### 二、日常使用

设置好`randomize_location_area 文件的4个坐标 在打卡范围内 
每次运行会随机生成一个坐标点 避免每次打卡坐标都一致`

什么都不用做，正常 Cmd+R 即可。每次运行都会换一个区域内不同的坐标，控制台会打印本次落点和距区域中心的距离，例如：

```
✅ 已随机化：.../modifyPositioning/Location.gpx
   模式：polygon / 角点数：4 / 自动排序：1
       <wpt lat="31.280290" lon="121.192000">
   → 距区域中心约 120 米
```

### 三、换区域（唯一要改的地方） 修改这里

打开 `randomize_location_area.sh` 顶部：

```bash
POINTS=(
  "121.189999,31.280999"
  "121.192999,31.278999"
  "121.195999,31.280999"
  "121.192999,31.282999"
)
MODE=polygon          # polygon | bbox
```

- **POINTS**：区域角点，格式 `"经度,纬度"`，每行一个。**顺序随便填**，脚本会自动整理成绕区域一圈的正确顺序（`AUTO_SORT=1`，凸多边形保持默认即可）。至少 3 个点。
- **MODE**：
  - `polygon`（推荐）：严格在多边形内部均匀取点，不会出界。
  - `bbox`：在最小外接矩形内取点，简单，但斜四边形时约一半概率落到区域外。
- 改完保存即可，**不用动 Xcode 或 pbxproj**，下次 Cmd+R 生效。

坐标可用高德拾取器获取：<https://lbs.amap.com/console/show/picker>

### 四、注意事项

1. **`Location.gpx` 每次构建都会变**，git 会一直显示该文件被修改。嫌烦可执行 `git update-index --skip-worktree modifyPositioning/Location.gpx` 忽略它的改动。
2. **坐标没变化时**：Xcode 偶尔不重读 GPX。到 Edit Scheme → Run → Options 重新选一次 Default Location，或重启 Xcode。
3. **参数填错会直接报错退出**，不会写坏 GPX 文件（已校验：点数不足、格式错误、MODE/AUTO_SORT 非法）。
4. **精度**：`DIGITS=6`，写回 6 位小数。
5. 手机端定位刷新行为仍遵循本文开头「使用须知」——拔数据线后验证，需要恢复真实位置时关机重启。

### 五、手动运行（可选）

不通过 Xcode、只想单独生成一个坐标时，在项目根目录执行：

```bash
./randomize_location_area.sh                    # 改默认 GPX
./randomize_location_area.sh /path/to/xxx.gpx   # 指定其它 GPX
```
