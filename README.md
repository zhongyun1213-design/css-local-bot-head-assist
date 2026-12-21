# CSS Local BOT Head Assist

Counter-Strike: Source 的爆头辅助（1.5.0）。按住绑定键，插件在**屏幕内可见**的存活敌人（BOT 和真人都可以）中，选**头部离准星最近**的那个，把准星拉到它的头并补偿后坐力；伤害完全交给游戏引擎按武器真实数值结算，不再用 10000 的合成伤害。

需要 CSS 与 SourceMod。监听服务器和独立服务器都可用，公开（public/listed）BOT 房里有其他真人加入时也生效。

## 1.5.0 更新

- **去掉 10000 合成伤害**：插件不再拦截/改写子弹伤害，也不再调用 `SDKHooks_TakeDamage`。它只负责瞄准：把准星锁到目标头部并补偿后坐力，命中判定与伤害（武器基础伤害×爆头倍率，再按距离衰减、护甲/头盔）全部由引擎真实计算。因散布/移动打偏就是没打中。
- **一次爆头没死就一直爆头**：按住键期间锁定当前目标，每一发都往它头上打，直到把它打死、被遮挡/离开屏幕或松开键。
- **多个敌人时优先爆头离准星最近的**：候选是当前**屏幕内**（视角视锥内）有视线可见的所有存活敌人，按“准星到头部瞄准点的夹角最小”排序选择；不再限制在初始视角 45° 锥内。
- 锁定目标死亡或消失后，自动按上面规则选下一个。
- 1.4.0 的改动保留：公开服/多真人不再禁用；目标可以是 BOT 或真人玩家。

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

## 1.5.0 实测摘要（本地 de_dust2，USP）

- 对无头盔 BOT 一枪爆头：控制台统计 `Damage Given to "Bill" - 124 in 1 hit`（真实武器爆头伤害，不是 10000），目标直接死亡。
- 对头盔+护甲 BOT 单发爆头：扣血 62（100→38）、护甲 100→68，剩 38 HP 未死；按住继续第二发爆头将其击杀（`Damage Given to "Jason" - 124 in 2 hits`），爆头音效为 `bhit_helmet-1.wav`。
- 两个敌人分别在准星左近 -8° 与右侧 +25°：先锁 -8° 的那个；它死后日志自动 `AIM lock ... victim=Bill` 切到 +25° 的敌人。
- 屏幕外 +60° 的敌人按下键不会被锁；屏幕内 +40° 的敌人会被锁。

本仓库包含插件源码和安装说明。
