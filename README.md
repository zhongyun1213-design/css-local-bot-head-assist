# CSS Local BOT Head Assist

Counter-Strike: Source 的爆头辅助（1.6.0）。按住绑定键，插件在**屏幕内可见**的存活敌人（BOT 和真人都可以）中，选**头部离准星最近**的那个，把准星拉到它的头；按住期间还会**清零后坐力与武器散布**，让每一发都精确落在头部瞄准点上。伤害完全交给游戏引擎按武器真实数值结算。

需要 CSS 与 SourceMod。监听服务器和独立服务器都可用，公开（public/listed）BOT 房里有其他真人加入时也生效。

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

本仓库包含插件源码和安装说明。
