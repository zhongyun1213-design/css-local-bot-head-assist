# CSS Local BOT Head Assist

Counter-Strike: Source 本地 BOT 房的街机爆头辅助。按住绑定键，插件在按键起始视角前方选择可见的敌方 BOT。实弹发射时，每一发最多结算一名 BOT 的街机爆头，并让击杀事件携带爆头标记。

需要 CSS 与 SourceMod，插件只在非独立服务器且房内恰好有一名真人时生效。

## 安装

1. 使用 SourceMod 的 spcomp 编译 [src/local_bot_head.sp](src/local_bot_head.sp)，把得到的 local_bot_head.smx 放进 cstrike/addons/sourcemod/plugins。
2. 在 Steam 用 -insecure 启动 CSS，自建 BOT 房。
3. 将以下绑定加入 cstrike/cfg/autoexec.cfg。MOUSE4 对应一个鼠标侧键，可按自己的键位调整。

~~~cfg
alias "+local_bot_head" "cmd +sm_bot_head; +attack"
alias "-local_bot_head" "-attack; cmd -sm_bot_head"
bind "MOUSE4" "+local_bot_head"
~~~

按住侧键会同时开启辅助和开火，松开后退出。击杀继续使用街机伤害。可搭配 [CSS Headshot Feedback 1.2 及以上](https://github.com/zhongyun1213-design/css-headshot-feedback)，让标记为爆头的击杀也能播放射手确认音。

本仓库包含插件源码和安装说明。
