# CSS Local BOT Head Assist

Counter-Strike: Source 的街机爆头辅助（1.4.0）。按住绑定键，插件在按键起始视角前方选择可见的敌人（**BOT 和真人都可以**），把准星拉到头并补偿后坐力；实弹发射时，每一发最多结算一名敌人的街机爆头，并让击杀事件携带爆头标记。

需要 CSS 与 SourceMod。**监听服务器（listen server）和独立服务器都可用，房内有几名真人、是不是公开（public/listed）BOT 房都不影响。**

## 1.4.0 更新

- 去掉了「只在非独立服务器且房内恰好一名真人时生效」的限制：现在公开（listed）BOT 房里有其他真人加入时照样生效。
- 目标不再限定为 BOT：任何**存活、不同队伍、在真实队伍（T/CT）里**的敌人都可以被锁定和结算——包括真人玩家。队友、观察者、已阵亡的不算。
- 多人同服时每个玩家独立维护自己的按住状态、起始视角与锁定目标；某个玩家按住键时，只影响他自己的视角和子弹结算。
- 1.4.0 的改动在本地服务器上实测：单真人时对敌人 BOT 一枪爆头成功；多真人/真人目标的代码路径与 BOT 相同（本机只有一份 CS:S，无法同时开出第二个真人客户端做双人实测）。

## 安装

1. 使用 SourceMod 的 spcomp 编译 [src/local_bot_head.sp](src/local_bot_head.sp)，把得到的 local_bot_head.smx 放进 `cstrike/addons/sourcemod/plugins`。
2. 启动 CSS（公开服需要 `sv_lan 0` 并按常规做好端口/Steam 列表设置；本地房 `-insecure` 也可以）。
3. 将以下绑定加入 `cstrike/cfg/autoexec.cfg`。按键可以换成自己的鼠标侧键（本地部署用的是 MOUSE5）：

~~~cfg
alias "+local_bot_head" "cmd +sm_bot_head; +attack"
alias "-local_bot_head" "-attack; cmd -sm_bot_head"
bind "MOUSE5" "+local_bot_head"
~~~

按住侧键会同时开启辅助和开火，松开后退出。击杀继续使用街机伤害。可搭配 [CSS Headshot Feedback 1.2 及以上](https://github.com/zhongyun1213-design/css-headshot-feedback)，让标记为爆头的击杀也能播放射手确认音。

本仓库包含插件源码和安装说明。
