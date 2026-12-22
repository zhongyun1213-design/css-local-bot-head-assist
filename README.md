# CSS Local BOT Head Assist

Counter-Strike: Source 的爆头辅助（1.7.0）。按住绑定键，插件在**屏幕内可见**的存活敌人（BOT 和真人都可以）中，选**头部离准星最近**的那个，把准星拉到它的头；按住期间还会**清零后坐力与武器散布**，让每一发都精确落在头部瞄准点上。伤害完全交给游戏引擎按武器真实数值结算。

需要 CSS 与 SourceMod。监听服务器和独立服务器都可用，公开（public/listed）BOT 房里有其他真人加入时也生效。

## 1.7.0 更新：自动扳机（常驻，无需按键）

- 新 cvar `sm_bot_head_autotrigger`（默认 `1` = 开；设 `0` 就只剩原来按住 MOUSE5 的手动锁头）。
- **触发**：不需要按任何键。从玩家眼睛沿**准星**（屏幕中心视角方向）发一条 `MASK_SHOT` 射线，命中**存活敌方玩家**（打在身体或头上都算；被墙挡住、被队友挡住不算）→ 立刻自动锁头：和按住锁头键完全一样的锁头（视角拉到头部瞄准点、每帧清零后坐力与散布）。
- **锁多久**：锁到目标死亡 / 被遮挡 / 离开屏幕才松开（和原来按住锁头一样，期间准星被拉回它头上）。它死后再把准星压到别的敌人 = 新一次触发。
- **非 AWP 武器**：只自动锁头（后坐力/散布归零），**不替你开火**，仍由你自己点鼠标（或按原来的 MOUSE5 键）。
- **AWP**：每次触发**自动开一枪**（客户端 `+attack` 120ms 后 `-attack` 扣一扳机）。同一把锁只开这一枪，不会连发/补枪；目标死掉或锁松开后再触发才会再开一枪。自动开火还要求：AWP **已开镜**、开镜稳定 ≥0.35 秒、弹夹有子弹、武器冷却已过。原因：CS:S 的 AWP 不开镜是巨大的固定散布（实测自动开枪无伤害、打飞），开镜瞬间的过渡帧也会打偏（实测打到胸口 114.4、hs=0）；所以未开镜时只锁头不扣扳机，一开镜停稳就自动开火。实测开镜自动一枪 = 458.0 爆头（`hs=1`）。
- 原来的手动 MOUSE5（`+sm_bot_head` / 别名 `+local_bot_head`）行为保持不变，两套可以同时用。

## 1.6.0 更新

- **锁头期间后坐力＋散布归零**：按住锁头键并锁定目标时，每帧把玩家的后坐力（`m_vecPunchAngle` / `m_vecPunchAngleVel`）清零，并把当前武器的散布（`m_fAccuracyPenalty`）清零；子弹方向就是准星指向，直飞目标头部。连发时枪口不再往上飘，落点始终在头上。
- 只在按住锁头键期间生效：松开后恢复游戏正常的后坐力与散布，不按就不影响。
- 去掉了原来的“2×punch 角度补偿”，改为直接清零后坐力再对准头部。

## 历史更新

- **1.5.0**：去掉 10000 合成伤害，改成纯瞄准、引擎真实伤害；候选=屏幕内可见的所有存活敌人，按“准星（屏幕中心视角朝向）到头部瞄准点的夹角最小”优先；锁定同一目标直到死亡/被遮挡/离开屏幕，之后自动选下一个。
- **1.4.0**：去掉“仅非独立服且恰好一名真人”的限制；目标可以是 BOT 或真人玩家；多人同服每名玩家状态独立。

## 安装

1. 使用 SourceMod 的 spcomp 编译 [src/local_bot_head.sp](src/local_bot_head.sp)，把得到的 local_bot_head.smx 放进 `cstrike/addons/sourcemod/plugins`。
2. 启动 CSS（公开服需要 `sv_lan 0` 并按常规做好端口/Steam 列表设置；本地房 `-insecure` 也可以）。
3. 将以下绑定加入 `cstrike/cfg/autoexec.cfg`。按键可以换成自己的鼠标侧键（本地部署用的是 MOUSE5）：

~~~cfg
alias "+local_bot_head" "cmd +sm_bot_head; +attack"
alias "-local_bot_head" "-attack; cmd -sm_bot_head"
bind "MOUSE5" "+local_bot_head"
~~~

按住侧键会同时开启辅助和开火，松开后退出。可搭配 [CSS Headshot Feedback 1.2 及以上](https://github.com/zhongyun1213-design/css-headshot-feedback)，让爆头击杀/命中播放射手确认音。

## 1.6.0 实测摘要（本地 de_dust2，AK-47 连发）

- 把敌方 BOT 血量设为 5000，距离约 220 单位、正前方；按住 `+local_bot_head` 连发。
- 日志里 30 次伤害事件（`HTDMG`）**全部 `hs=1`（爆头标记）、伤害全部是 142.8**（AK-47 真实爆头伤害含距离衰减），没有一次打偏或打到身体；BOT 血量 5000→1450（25×142.8）与伤害事件一致。
- 爆头确认音逐发触发（`HS_AUDIO ... ak47 source=hurt`）。
- 1.5.0 的验证仍成立：USP 无头盔一枪 124 爆头击杀；头盔+护甲第一发 62 剩 38 血、第二发击杀；+25°/-8° 时先锁 -8°；+60° 屏幕外不锁、+40° 屏幕内会锁。

## 1.7.0 实测摘要（本地 de_dust2，1 真人 + 4 BOT，bot_stop，真实插件命令）

- 准星射线在 BOT 头上（USP，非 AWP）：`AUTO trigger ... weapon=weapon_usp`，**没有** `AUTO fire` / `weapon_fire` —— 非狙只锁不开。
- 把敌人放到准星外 +20°：没有 `AUTO trigger`。
- AWP **未开镜**：`AUTO trigger ... weapon=weapon_awp scoped=0 fov=0` → 不自动开枪；`+attack2` 开镜后自动开火 → `HTDMG victim=3 dmg=458.0 ... hs=1`（爆头击杀，爆头确认音触发）。
- 把 BOT 血量设 5000：第一枪 `HTDMG dmg=458.0 hs=1` 后等 3 秒，`AUTO fire` 只有 1 次（同一次锁不连发）；解除锁定再触发后才开下一枪（每次触发一枪）。
- 击杀后锁松开，准星压到下一个 BOT 立即再次 `AUTO trigger` + 自动一枪爆头（`dmg=458.1 hs=1`）。
- `sm_bot_head_autotrigger 0` 时准星对敌无 `AUTO trigger`；改回 `1` 后立刻触发。
- 旧的手动 `+local_bot_head` 仍正常：`AIM press` → `AIM lock` → 开火。

本仓库包含插件源码和安装说明。
