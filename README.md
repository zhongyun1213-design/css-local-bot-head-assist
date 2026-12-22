# CSS Local BOT Head Assist

Counter-Strike: Source 的爆头辅助（1.8.0）。两种用法：**自动扳机**（默认，什么都不用按——准星压到敌人就自动锁头并自动开火），或原来的**按住 MOUSE5 手动锁头**。锁头期间每帧清零后坐力与武器散布，让每一发都精确落在头部瞄准点上。伤害完全交给游戏引擎按武器真实数值结算。

需要 CSS 与 SourceMod。监听服务器和独立服务器都可用，公开（public/listed）BOT 房里有其他真人加入时也生效。

## 1.8.0 更新：自动扳机——所有武器都替你开火

- cvar `sm_bot_head_autotrigger`（默认 `1` = 开；设 `0` 就只剩原来按住 MOUSE5 的手动锁头）。
- **触发**：不需要按任何键。从玩家眼睛沿**准星**（屏幕中心视角方向）发一条 `MASK_SHOT` 射线，命中**存活敌方玩家**（打在身体或头上都算；被墙挡住、被队友挡住不算）→ 立刻自动锁头：和按住锁头键完全一样的锁头（视角拉到头部瞄准点、每帧清零后坐力与散布）。锁到目标死亡 / 被遮挡 / 离开屏幕才松开；它死后再把准星压到别的敌人 = 新一次触发。
- **所有枪都自动开火**（锁住后一直打到目标死 / 锁松开）：
  - 连发武器（AK-47、M4A1、AUG、SG552、Galil、FAMAS、MP5、TMP、P90、MAC-10、UMP45、M249、XM1014）：锁住就按住 `+attack` 持续开火。
  - 半自动 / 栓动（USP、Glock、沙鹰、P228、FIVE-SEVEN、双枪、M3、Scout、SG550、G3SG1…）：锁住后按武器射速持续点射（`+attack` 按约 55ms、松开约 25ms 反复），直到目标死 / 锁松开。
  - **AWP**：每次触发只开**一枪**（同一次锁不连发不补枪）。没开镜时插件会**自动右击开镜**，等镜头停稳（`m_iFOV` 变化后 0.8 秒）再自动扣扳机；目标死了 / 锁松开后再触发才会开下一枪。CS:S 的 AWP 不开镜是巨大固定散布（实测自动开枪打空），开镜瞬间过渡帧也会打偏（0.35 秒就开火时打到胸口 114.5、`hs=0`；0.8 秒后开火 = 458.0 爆头 `hs=1`）。
- **修好连发时的偶发打胸**：CS:S 把 `m_iShotsFired` 放在**玩家**身上（`DT_CSLocalPlayerExclusive`），之前只清了武器上的同名属性（不存在，等于没清）。现在玩家身上的也清 0。实测 AK 连发 16 发 **16 发全爆头 142.8**（之前同样测试 16 发里会混 2 发打胸 35.7）。
- 原来的手动 MOUSE5（`+sm_bot_head` / 别名 `+local_bot_head`）行为保持，两套可以同时用（按住 MOUSE5 时走手动逻辑）。
- （1.7.0 是自动扳机初版：非 AWP 只锁不开、AWP 要自己开镜；1.8.0 按老大要求改成全武器自动开火 + AWP 自动开镜。）

## 1.6.0 更新

- **锁头期间后坐力＋散布归零**：每帧把玩家的后坐力（`m_vecPunchAngle` / `m_vecPunchAngleVel`）清零，并把当前武器的散布（`m_fAccuracyPenalty`）清零；子弹方向就是准星指向，直飞目标头部。连发时枪口不再往上飘，落点始终在头上。
- 去掉了原来的“2×punch 角度补偿”，改为直接清零后坐力再对准头部。

## 历史更新

- **1.7.0**：自动扳机初版（准星射线命中敌人→自动锁头；当时非 AWP 只锁不开，AWP 需已开镜）。
- **1.6.0**：锁头期间后坐力＋散布归零。
- **1.5.0**：去掉 10000 合成伤害，改成纯瞄准、引擎真实伤害；候选=屏幕内可见的所有存活敌人，按“准星（屏幕中心视角朝向）到头部瞄准点的夹角最小”优先；锁定同一目标直到死亡/被遮挡/离开屏幕，之后自动选下一个。
- **1.4.0**：去掉“仅非独立服且恰好一名真人”的限制；目标可以是 BOT 或真人玩家；多人同服每名玩家状态独立。

## 安装

1. 使用 SourceMod 的 spcomp 编译 [src/local_bot_head.sp](src/local_bot_head.sp)，把得到的 local_bot_head.smx 放进 `cstrike/addons/sourcemod/plugins`。
2. 启动 CSS（公开服需要 `sv_lan 0` 并按常规做好端口/Steam 列表设置；本地房 `-insecure` 也可以）。
3. 自动扳机默认开启，不需要再绑键。想继续用手动锁头的话，把以下绑定留在 `cstrike/cfg/autoexec.cfg`（按键可以换成自己的鼠标侧键，本地部署用的是 MOUSE5）：

~~~cfg
alias "+local_bot_head" "cmd +sm_bot_head; +attack"
alias "-local_bot_head" "-attack; cmd -sm_bot_head"
bind "MOUSE5" "+local_bot_head"
~~~

按住侧键会同时开启手动辅助和开火，松开后退出。可搭配 [CSS Headshot Feedback 1.2 及以上](https://github.com/zhongyun1213-design/css-headshot-feedback)，让爆头击杀/命中播放射手确认音。

## 1.8.0 实测摘要（本地 de_dust2，1 真人 + 4 BOT，bot_stop，真实插件路径）

- **AK-47 自动开火**：给 BOT 2000 HP、放在准星前 ~220 单位，用 probe 把视角对到它头上 → `AUTO trigger attacker=... victim=Dave(2) weapon=weapon_ak47` → `AUTO fire ... weapon=weapon_ak47` → **16 次 HTFIRE / 16 次 HTDMG 全部 `hs=1`、142.8**，一直打到 2000 HP 的 BOT 死亡（`HS_AUDIO` 逐发确认）；中间没有断火、没有打胸。
- **USP 自动开火（半自动点射）**：`AUTO trigger ... weapon=weapon_usp` → `AUTO fire ... weapon=weapon_usp` → 连续自动点射到 1000 HP 的 BOT 死（10 次伤害：8 次爆头 123.x + 2 次打身体 30.x）。
- **AWP 自动开镜 + 自动开火**：未开镜时 `AUTO trigger ... weapon=weapon_awp scoped=0 fov=0` → `AUTO scope ... weapon=weapon_awp` → 约 0.8 秒后 `AUTO fire ... weapon=weapon_awp` → `HTDMG victim=4 dmg=458.0 ... hs=1` 爆头击杀（爆头确认音触发）。此前用 0.35 秒停稳就开火时打中胸口 114.5 `hs=0`，故等待 0.8 秒。
- AWP 每次触发只打一枪、同一锁定不补枪（1.7.0 的 5000 HP 测试：第一枪 458.0 `hs=1` 后等 3 秒只有 1 次 `AUTO fire`）。
- `sm_bot_head_autotrigger 0` 时准星对敌无 `AUTO trigger`；改回 `1` 立刻触发。旧的手动 `+local_bot_head`：`AIM press` → `AIM lock` → 开火仍正常。
- 准星外 +20° 不触发（1.7.0 测试）。

## 1.6.0 实测摘要（本地 de_dust2，AK-47 连发）

- 把敌方 BOT 血量设为 5000，距离约 220 单位、正前方；按住 `+local_bot_head` 连发。
- 日志里 30 次伤害事件（`HTDMG`）**全部 `hs=1`（爆头标记）、伤害全部是 142.8**（AK-47 真实爆头伤害含距离衰减），没有一次打偏或打到身体；BOT 血量 5000→1450（25×142.8）与伤害事件一致。
- 爆头确认音逐发触发（`HS_AUDIO ... ak47 source=hurt`）。
- 1.5.0 的验证仍成立：USP 无头盔一枪 124 爆头击杀；头盔+护甲第一发 62 剩 38 血、第二发击杀；+25°/-8° 时先锁 -8°；+60° 屏幕外不锁、+40° 屏幕内会锁。

本仓库包含插件源码和安装说明。
