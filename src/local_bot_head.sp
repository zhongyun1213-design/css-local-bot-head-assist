#pragma semicolon 1
#pragma newdecls required

#include <sourcemod>
#include <sdktools>
#include <cstrike>

#define PLUGIN_VERSION "1.9.2"

#define HIST_MAX 40

public Plugin myinfo =
{
    name = "Local BOT Head Assist",
    author = "Codex",
    description = "Head-lock aim assist with auto trigger: an enemy under the crosshair auto head-locks and is auto-fired; AWP is a pure scoped triggerbot (no aim snap) with interpolation-aware hit test; manual key kept",
    version = PLUGIN_VERSION,
    url = "https://github.com/zhongyun1213-design/css-local-bot-head-assist"
};

bool held[MAXPLAYERS+1];
int locked[MAXPLAYERS+1];      // userid of the currently locked target (0 = none)
bool autoMode[MAXPLAYERS+1];   // lock was started by the auto trigger (not the manual key)
bool awpShotDone[MAXPLAYERS+1];
bool awpOnTarget[MAXPLAYERS+1];   // AWP triggerbot: crosshair currently on an enemy while scoped
float scopedSince[MAXPLAYERS+1];

bool autoAttackDown[MAXPLAYERS+1];      // our ClientCommand +attack is currently held
float autoFireNextToggle[MAXPLAYERS+1];
bool autoFireLogged[MAXPLAYERS+1];
float awpNextFire[MAXPLAYERS+1];

float histTime[MAXPLAYERS+1][HIST_MAX];
float histOrigin[MAXPLAYERS+1][HIST_MAX][3];
int histCount[MAXPLAYERS+1];

ConVar g_cvAutoTrigger;
ConVar g_cvAwpLag;
ConVar g_cvAwpSettle;
ConVar g_cvAwpZero;
ConVar g_cvAwpMargin;

public void OnPluginStart()
{
    RegConsoleCmd("+sm_bot_head", Down);
    RegConsoleCmd("-sm_bot_head", Up);
    HookEvent("round_start", Reset);
    g_cvAutoTrigger = CreateConVar("sm_bot_head_autotrigger", "1", "Auto trigger: when an enemy is under the crosshair, auto head-lock and auto fire; AWP is a pure scoped triggerbot (no aim snap, one shot per trigger) (1 = on, 0 = off)", FCVAR_NONE, true, 0.0, true, 1.0);
    g_cvAwpLag = CreateConVar("sm_bot_head_awp_lag", "0.031", "AWP triggerbot: seconds of client interpolation lag to compensate (the client renders enemies this much in the past; 0 = old server-current test)", FCVAR_NONE, true, 0.0, true, 0.5);
    g_cvAwpSettle = CreateConVar("sm_bot_head_awp_settle", "0.1", "AWP triggerbot: seconds to wait after zooming in before firing (0 = fire immediately)", FCVAR_NONE, true, 0.0, true, 2.0);
    g_cvAwpZero = CreateConVar("sm_bot_head_awp_zero", "1", "AWP triggerbot: zero weapon accuracy penalty / view punch while the scoped crosshair is on an enemy so the instant shot is accurate after stopping (1 = on, 0 = off)", FCVAR_NONE, true, 0.0, true, 1.0);
    g_cvAwpMargin = CreateConVar("sm_bot_head_awp_margin", "4.0", "AWP triggerbot: shrink the enemy collision box by this many units on the sides and bottom before testing the crosshair (the collision box is larger than the real hitboxes; 0 = old full box)", FCVAR_NONE, true, 0.0, true, 12.0);
}

void StopAutoFire(int c)
{
    if (autoAttackDown[c])
    {
        autoAttackDown[c] = false;
        if (c > 0 && IsClientInGame(c))
        {
            ClientCommand(c, "-attack");
        }
    }
}

public void OnClientDisconnect(int client)
{
    held[client] = false;
    locked[client] = 0;
    autoMode[client] = false;
    awpShotDone[client] = false;
    awpOnTarget[client] = false;
    autoAttackDown[client] = false;
}

public void Reset(Event e, const char[] n, bool b)
{
    for (int i = 1; i <= MaxClients; i++)
    {
        StopAutoFire(i);
        held[i] = false;
        locked[i] = 0;
        autoMode[i] = false;
        awpShotDone[i] = false;
        awpOnTarget[i] = false;
        autoFireLogged[i] = false;
        histCount[i] = 0;
        awpNextFire[i] = 0.0;
    }
}

public Action Down(int c, int a)
{
    if (c > 0 && !IsFakeClient(c))
    {
        held[c] = true;
        locked[c] = 0;
        autoMode[c] = false;
        awpShotDone[c] = false;
        awpOnTarget[c] = false;
        LogMessage("AIM press client=%N(%d)", c, c);
    }
    return Plugin_Handled;
}

public Action Up(int c, int a)
{
    if (c > 0)
    {
        held[c] = false;
        locked[c] = 0;
        autoMode[c] = false;
        awpShotDone[c] = false;
        awpOnTarget[c] = false;
        autoAttackDown[c] = false;
    }
    return Plugin_Handled;
}

public bool Filter(int entity, int mask, any client)
{
    return entity != client;
}

// A target is usable while it is a living enemy, inside the current view frustum
// ("on screen"), and has a clear line of sight from the player's eyes.
bool CanTarget(int c, int t, const float eye[3], const float fwd[3], const float right[3], const float up[3], float point[3])
{
    if (t <= 0 || t > MaxClients || t == c || !IsClientInGame(t) || !IsPlayerAlive(t))
    {
        return false;
    }
    int team = GetClientTeam(t);
    if (team < 2 || team == GetClientTeam(c))
    {
        return false;
    }
    GetClientEyePosition(t, point);
    point[2] -= 2.0;

    // On-screen test: project the head point onto the view axes.
    // 90 deg horizontal FOV at 4:3 (tan 45 = 1.0), vertical ~74 deg (tan 36.87 = 0.75).
    float dir[3];
    MakeVectorFromPoints(eye, point, dir);
    float z = GetVectorDotProduct(dir, fwd);
    if (z <= 0.0)
    {
        return false;
    }
    float x = GetVectorDotProduct(dir, right);
    float y = GetVectorDotProduct(dir, up);
    if (FloatAbs(x) > z * 1.0 || FloatAbs(y) > z * 0.75)
    {
        return false;
    }

    Handle tr = TR_TraceRayFilterEx(eye, point, MASK_SHOT, RayType_EndPoint, Filter, c);
    bool visible = TR_GetEntityIndex(tr) == t || TR_GetFraction(tr) > 0.99;
    delete tr;
    return visible;
}

// Pick the visible on-screen enemy whose head is closest to the crosshair.
int PickTarget(int c, const float eye[3], const float fwd[3], const float right[3], const float up[3], float bestPoint[3])
{
    int best = 0;
    float bestDot = -2.0;
    float point[3], dir[3];
    for (int i = 1; i <= MaxClients; i++)
    {
        if (!CanTarget(c, i, eye, fwd, right, up, point))
        {
            continue;
        }
        MakeVectorFromPoints(eye, point, dir);
        NormalizeVector(dir, dir);
        float dot = GetVectorDotProduct(fwd, dir);
        if (dot > bestDot)
        {
            bestDot = dot;
            best = i;
            bestPoint = point;
        }
    }
    return best;
}

// Trace along the crosshair (screen center) direction; return the living enemy
// the player is aiming at, or 0 if the crosshair is on a wall/teammate/nothing.
int CrosshairEnemy(int c, const float eye[3], const float fwd[3])
{
    float end[3];
    end[0] = eye[0] + fwd[0] * 8192.0;
    end[1] = eye[1] + fwd[1] * 8192.0;
    end[2] = eye[2] + fwd[2] * 8192.0;
    Handle tr = TR_TraceRayFilterEx(eye, end, MASK_SHOT, RayType_EndPoint, Filter, c);
    int ent = TR_GetEntityIndex(tr);
    delete tr;
    if (ent > 0 && ent <= MaxClients && ent != c && IsClientInGame(ent) && IsPlayerAlive(ent))
    {
        int team = GetClientTeam(ent);
        if (team >= 2 && team != GetClientTeam(c))
        {
            return ent;
        }
    }
    return 0;
}

bool WeaponCanFire(int gun)
{
    if (HasEntProp(gun, Prop_Send, "m_iClip1") && GetEntProp(gun, Prop_Send, "m_iClip1") <= 0)
    {
        return false;
    }
    if (HasEntProp(gun, Prop_Send, "m_flNextPrimaryAttack"))
    {
        if (GetEntPropFloat(gun, Prop_Send, "m_flNextPrimaryAttack") > GetGameTime())
        {
            return false;
        }
    }
    return true;
}

// CS:S has no m_bIsScoped netprop; a zoomed player is visible through m_iFOV
// (default is 90, scoped is 40 / 10 for the AWP).
bool IsScoped(int c)
{
    if (HasEntProp(c, Prop_Send, "m_iFOV"))
    {
        int fov = GetEntProp(c, Prop_Send, "m_iFOV");
        int def = HasEntProp(c, Prop_Send, "m_iDefaultFOV") ? GetEntProp(c, Prop_Send, "m_iDefaultFOV") : 90;
        if (fov > 0 && def > 0 && fov != def)
        {
            return true;
        }
    }
    return false;
}

// Full-auto weapons: holding +attack fires continuously. All other non-AWP
// weapons (pistols, pump shotgun, bolt/scoped rifles...) are pulsed.
bool IsAutoWeapon(const char[] cls)
{
    static const char autoList[][] =
    {
        "weapon_ak47", "weapon_m4a1", "weapon_aug", "weapon_sg552", "weapon_galil", "weapon_famas",
        "weapon_mp5navy", "weapon_tmp", "weapon_p90", "weapon_mac10", "weapon_ump45",
        "weapon_m249", "weapon_xm1014"
    };
    for (int i = 0; i < sizeof(autoList); i++)
    {
        if (StrEqual(cls, autoList[i]))
        {
            return true;
        }
    }
    return false;
}

public Action OnPlayerRunCmd(int c, int &buttons, int &impulse, float vel[3], float angles[3], int &weapon)
{
    RecordHistory();
    if (IsFakeClient(c) || !IsPlayerAlive(c) || GetClientTeam(c) < 2)
    {
        StopAutoFire(c);
        locked[c] = 0;
        autoMode[c] = false;
        awpShotDone[c] = false;
        awpOnTarget[c] = false;
        autoFireLogged[c] = false;
        return Plugin_Continue;
    }
    // Track how long the player has been zoomed: firing during the zoom-in
    // transition is inaccurate even with the accuracy penalty zeroed.
    if (IsScoped(c))
    {
        if (scopedSince[c] <= 0.0)
        {
            scopedSince[c] = GetGameTime();
        }
    }
    else
    {
        scopedSince[c] = 0.0;
    }
    bool manual = held[c];
    if (!manual && !g_cvAutoTrigger.BoolValue)
    {
        if (autoMode[c])
        {
            StopAutoFire(c);
            locked[c] = 0;
            autoMode[c] = false;
            awpShotDone[c] = false;
            awpOnTarget[c] = false;
            autoFireLogged[c] = false;
        }
        return Plugin_Continue;
    }

    int gun = GetEntPropEnt(c, Prop_Send, "m_hActiveWeapon");
    if (gun <= MaxClients || !IsValidEntity(gun) || !HasEntProp(gun, Prop_Send, "m_iClip1"))
    {
        StopAutoFire(c);
        return Plugin_Continue;
    }
    char classname[64];
    GetEntityClassname(gun, classname, sizeof(classname));
    if (StrContains(classname, "grenade") != -1 || StrEqual(classname, "weapon_flashbang") || StrEqual(classname, "weapon_smokegrenade") || StrEqual(classname, "weapon_c4") || StrEqual(classname, "weapon_knife"))
    {
        StopAutoFire(c);
        return Plugin_Continue;
    }

    float eye[3], fwd[3], right[3], up[3], point[3];
    GetClientEyePosition(c, eye);
    GetAngleVectors(angles, fwd, right, up);

    // AWP: pure scoped triggerbot for holding an angle. NO aim assist, NO angle
    // change, NO recoil change: the player keeps their own aim/lead. While scoped,
    // if the crosshair ray is on a living enemy, fire one shot; re-arm only after
    // the crosshair leaves the enemy (or it dies). Also waits for the scope to
    // settle (a just-zoomed AWP would shoot off target).
    if (!manual && StrEqual(classname, "weapon_awp"))
    {
        if (autoMode[c] || locked[c] != 0 || autoAttackDown[c])
        {
            StopAutoFire(c);
            autoMode[c] = false;
            locked[c] = 0;
            autoFireLogged[c] = false;
        }
        AwpTrigger(c, eye, fwd, gun, classname);
        return Plugin_Continue;
    }
    awpOnTarget[c] = false;

    int target = GetClientOfUserId(locked[c]);
    if (manual)
    {
        // Manual key (MOUSE5): keep the old behaviour - keep/choose the nearest
        // visible on-screen enemy. The player's own +attack drives the firing.
        autoAttackDown[c] = false;
        autoMode[c] = false;
        if (!CanTarget(c, target, eye, fwd, right, up, point))
        {
            target = PickTarget(c, eye, fwd, right, up, point);
            locked[c] = target > 0 ? GetClientUserId(target) : 0;
            if (target > 0)
            {
                LogMessage("AIM lock attacker=%N(%d) victim=%N(%d) bot=%d", c, c, target, target, IsFakeClient(target) ? 1 : 0);
            }
        }
    }
    else
    {
        // Auto trigger: keep the auto lock while the target stays alive and
        // visible; otherwise wait for an enemy under the crosshair to trigger.
        if (!(autoMode[c] && target > 0 && CanTarget(c, target, eye, fwd, right, up, point)))
        {
            StopAutoFire(c);
            autoMode[c] = false;
            locked[c] = 0;
            awpShotDone[c] = false;
            awpOnTarget[c] = false;
            autoFireLogged[c] = false;
            target = CrosshairEnemy(c, eye, fwd);
            if (target > 0 && CanTarget(c, target, eye, fwd, right, up, point))
            {
                locked[c] = GetClientUserId(target);
                autoMode[c] = true;
                LogMessage("AUTO trigger attacker=%N(%d) victim=%N(%d) bot=%d weapon=%s scoped=%d fov=%d def=%d", c, c, target, target, IsFakeClient(target) ? 1 : 0, classname, IsScoped(c) ? 1 : 0, HasEntProp(c, Prop_Send, "m_iFOV") ? GetEntProp(c, Prop_Send, "m_iFOV") : -1, HasEntProp(c, Prop_Send, "m_iDefaultFOV") ? GetEntProp(c, Prop_Send, "m_iDefaultFOV") : -1);
            }
        }
    }
    if (target <= 0)
    {
        StopAutoFire(c);
        return Plugin_Continue;
    }

    // Snap the view onto the target's head. Recoil (punch) and weapon inaccuracy are
    // zeroed for this tick so the shot goes exactly along the view: onto the head.
    if (g_cvAwpZero.BoolValue)
    {
        ZeroRecoil(c, gun);
    }
    float dir[3];
    MakeVectorFromPoints(eye, point, dir);
    GetVectorAngles(dir, angles);
    angles[2] = 0.0;
    // Normalize unsigned pitch before clamping.
    while (angles[0] > 180.0) angles[0] -= 360.0;
    while (angles[0] < -180.0) angles[0] += 360.0;
    if (angles[0] > 89.0) angles[0] = 89.0;
    if (angles[0] < -89.0) angles[0] = -89.0;
    while (angles[1] > 180.0) angles[1] -= 360.0;
    while (angles[1] < -180.0) angles[1] += 360.0;

    if (!manual && autoMode[c])
    {
        if (IsAutoWeapon(classname))
        {
            // Full-auto weapons: hold +attack until the lock ends (target dead / lost).
            if (!autoAttackDown[c])
            {
                autoAttackDown[c] = true;
                ClientCommand(c, "+attack");
                if (!autoFireLogged[c])
                {
                    autoFireLogged[c] = true;
                    LogMessage("AUTO fire attacker=%N(%d) victim=%N(%d) weapon=%s", c, c, target, target, classname);
                }
            }
        }
        else
        {
            // Semi-auto / bolt-action: release and press again in short cycles so
            // every shot in the weapon's fire cadence is actually fired.
            if (autoAttackDown[c])
            {
                if (GetGameTime() >= autoFireNextToggle[c])
                {
                    autoAttackDown[c] = false;
                    ClientCommand(c, "-attack");
                    autoFireNextToggle[c] = GetGameTime() + 0.025;
                }
            }
            else if (GetGameTime() >= autoFireNextToggle[c])
            {
                autoAttackDown[c] = true;
                ClientCommand(c, "+attack");
                autoFireNextToggle[c] = GetGameTime() + 0.055;
                if (!autoFireLogged[c])
                {
                    autoFireLogged[c] = true;
                    LogMessage("AUTO fire attacker=%N(%d) victim=%N(%d) weapon=%s", c, c, target, target, classname);
                }
            }
        }
    }

    TeleportEntity(c, NULL_VECTOR, angles, NULL_VECTOR);
    return Plugin_Changed;
}

public bool FilterWorldOnly(int entity, int mask, any data)
{
    return entity <= 0 || entity > MaxClients;
}

// Record every living client's origin each tick so the AWP trigger can test the
// crosshair against the position the client actually renders: interpolation lags
// the server state by cl_interp (0.031 on this setup), which is why a raw
// server-side trace sees a peeking enemy a bit before the player's screen does.
void RecordHistory()
{
    float now = GetGameTime();
    for (int i = 1; i <= MaxClients; i++)
    {
        if (!IsClientInGame(i) || !IsPlayerAlive(i))
        {
            histCount[i] = 0;
            continue;
        }
        if (histCount[i] > 0 && now - histTime[i][HIST_MAX - 1] < 0.004)
        {
            continue;
        }
        for (int j = 0; j < HIST_MAX - 1; j++)
        {
            histTime[i][j] = histTime[i][j + 1];
            histOrigin[i][j][0] = histOrigin[i][j + 1][0];
            histOrigin[i][j][1] = histOrigin[i][j + 1][1];
            histOrigin[i][j][2] = histOrigin[i][j + 1][2];
        }
        histTime[i][HIST_MAX - 1] = now;
        GetClientAbsOrigin(i, histOrigin[i][HIST_MAX - 1]);
        if (histCount[i] < HIST_MAX)
        {
            histCount[i]++;
        }
    }
}

// Origin of client t as the client's own screen would show it: server state
// `lag` seconds ago, linearly interpolated between the two recorded ticks.
void LaggedOrigin(int t, float lag, float out[3])
{
    int n = histCount[t];
    float now = GetGameTime();
    if (n <= 0 || lag <= 0.0 || now - histTime[t][HIST_MAX - 1] > 0.3)
    {
        GetClientAbsOrigin(t, out);
        return;
    }
    float want = now - lag;
    int first = HIST_MAX - n;
    if (want <= histTime[t][first])
    {
        out[0] = histOrigin[t][first][0];
        out[1] = histOrigin[t][first][1];
        out[2] = histOrigin[t][first][2];
        return;
    }
    int idx = HIST_MAX - 1;
    for (int j = HIST_MAX - 1; j >= first; j--)
    {
        if (histTime[t][j] <= want)
        {
            idx = j;
            break;
        }
    }
    int j2 = (idx < HIST_MAX - 1) ? idx + 1 : idx;
    float t0 = histTime[t][idx];
    float t1 = histTime[t][j2];
    float f = (t1 > t0) ? (want - t0) / (t1 - t0) : 0.0;
    if (f < 0.0) f = 0.0;
    if (f > 1.0) f = 1.0;
    for (int a = 0; a < 3; a++)
    {
        out[a] = histOrigin[t][idx][a] + (histOrigin[t][j2][a] - histOrigin[t][idx][a]) * f;
    }
}

bool RayHitsBox(const float eye[3], const float fwd[3], const float origin[3], const float mins[3], const float maxs[3])
{
    float tmin = -1.0e9;
    float tmax = 1.0e9;
    for (int a = 0; a < 3; a++)
    {
        float mn = origin[a] + mins[a];
        float mx = origin[a] + maxs[a];
        if (FloatAbs(fwd[a]) < 1.0e-6)
        {
            if (eye[a] < mn || eye[a] > mx)
            {
                return false;
            }
            continue;
        }
        float t1 = (mn - eye[a]) / fwd[a];
        float t2 = (mx - eye[a]) / fwd[a];
        if (t1 > t2)
        {
            float tmp = t1;
            t1 = t2;
            t2 = tmp;
        }
        if (t1 > tmin) tmin = t1;
        if (t2 < tmax) tmax = t2;
        if (tmin > tmax)
        {
            return false;
        }
    }
    return tmax > 0.0;
}

void ClientBoxBounds(int t, float mins[3], float maxs[3])
{
    mins[0] = -16.0; mins[1] = -16.0; mins[2] = 0.0;
    maxs[0] = 16.0; maxs[1] = 16.0; maxs[2] = 72.0;
    if (HasEntProp(t, Prop_Data, "m_vecMaxs"))
    {
        float mx[3];
        GetEntPropVector(t, Prop_Data, "m_vecMaxs", mx);
        if (mx[2] > 30.0 && mx[2] < 100.0 && mx[0] > 4.0 && mx[1] > 4.0)
        {
            maxs[0] = mx[0]; maxs[1] = mx[1]; maxs[2] = mx[2];
        }
    }
    if (HasEntProp(t, Prop_Data, "m_vecMins"))
    {
        float mn[3];
        GetEntPropVector(t, Prop_Data, "m_vecMins", mn);
        if (mn[2] > -10.0 && mn[2] < 10.0)
        {
            mins[0] = mn[0]; mins[1] = mn[1]; mins[2] = mn[2];
        }
    }
}

// Enemy under the AWP crosshair as the player's own screen shows it (using the
// interpolation-lagged enemy position instead of the server-current one).
int AwpCrosshairTarget(int c, const float eye[3], const float fwd[3])
{
    float lag = g_cvAwpLag.FloatValue;
    float org[3], mins[3], maxs[3];
    for (int t = 1; t <= MaxClients; t++)
    {
        if (t == c || !IsClientInGame(t) || !IsPlayerAlive(t))
        {
            continue;
        }
        int team = GetClientTeam(t);
        if (team < 2 || team == GetClientTeam(c))
        {
            continue;
        }
        LaggedOrigin(t, lag, org);
        ClientBoxBounds(t, mins, maxs);
        // The collision box is bigger than the real hitboxes (32x32 column):
        // shrink it on the sides and bottom so the crosshair must be well inside
        // the body before we call it "on target". The top is kept because the
        // head aim point sits at the top edge of the box.
        float margin = g_cvAwpMargin.FloatValue;
        float tMins[3], tMaxs[3];
        tMins[0] = mins[0] + margin;
        tMins[1] = mins[1] + margin;
        tMins[2] = mins[2] + margin;
        tMaxs[0] = maxs[0] - margin;
        tMaxs[1] = maxs[1] - margin;
        tMaxs[2] = maxs[2];
        if (tMaxs[0] - tMins[0] < 2.0 || tMaxs[1] - tMins[1] < 2.0 || tMaxs[2] - tMins[2] < 4.0)
        {
            for (int k = 0; k < 3; k++)
            {
                tMins[k] = mins[k];
                tMaxs[k] = maxs[k];
            }
        }
        bool boxHit = RayHitsBox(eye, fwd, org, tMins, tMaxs);
        float frac = -1.0;
        if (boxHit)
        {
            float center[3];
            center[0] = org[0] + (mins[0] + maxs[0]) * 0.5;
            center[1] = org[1] + (mins[1] + maxs[1]) * 0.5;
            center[2] = org[2] + (mins[2] + maxs[2]) * 0.5;
            Handle tr = TR_TraceRayFilterEx(eye, center, MASK_SHOT, RayType_EndPoint, FilterWorldOnly, 0);
            frac = TR_GetFraction(tr);
            delete tr;
        }
        if (boxHit && frac >= 0.98)
        {
            return t;
        }
    }
    return 0;
}

void AwpTrigger(int c, const float eye[3], const float fwd[3], int gun, const char[] classname)
{
    bool scoped = IsScoped(c);
    int under = scoped ? AwpCrosshairTarget(c, eye, fwd) : 0;
    if (!scoped || under <= 0)
    {
        awpOnTarget[c] = false;
        return;
    }
    if (!awpOnTarget[c])
    {
        awpOnTarget[c] = true;
        LogMessage("AWP trigger attacker=%N(%d) victim=%N(%d) weapon=%s t=%.3f", c, c, under, under, classname, GetGameTime());
    }
    // Keep the shot accurate: while the scoped crosshair is on an enemy, zero the
    // weapon accuracy penalty / player m_iShotsFired / view punch every tick, so
    // that a shot fired right after a stop (or while moving) goes where the
    // crosshair points. Without this, CS:S movement inaccuracy makes the instant
    // trigger shot miss ("空枪").
    ZeroRecoil(c, gun);
    // Fire whenever the (scoped) crosshair is on an enemy and the AWP is ready.
    // After a shot the bolt cycle blocks WeaponCanFire; when it is ready again and
    // the crosshair is still on an enemy, fire the next shot right away.
    if ((GetGameTime() - scopedSince[c] >= g_cvAwpSettle.FloatValue) && GetGameTime() >= awpNextFire[c] && WeaponCanFire(gun))
    {
        awpNextFire[c] = GetGameTime() + 0.15;
        ClientCommand(c, "+attack");
        CreateTimer(0.12, TimerReleaseAttack, GetClientUserId(c));
        LogMessage("AUTO fire attacker=%N(%d) victim=%N(%d) weapon=%s t=%.3f", c, c, under, under, classname, GetGameTime());
    }
}

public Action TimerReleaseAttack(Handle timer, any userid)
{
    int c = GetClientOfUserId(userid);
    if (c > 0 && IsClientInGame(c))
    {
        ClientCommand(c, "-attack");
    }
    return Plugin_Stop;
}

// Only called while the aim key is held (or auto lock is active) and a target is locked.
void ZeroRecoil(int c, int gun)
{
    float zero[3] = {0.0, 0.0, 0.0};
    if (HasEntProp(c, Prop_Send, "m_vecPunchAngle"))
    {
        SetEntPropVector(c, Prop_Send, "m_vecPunchAngle", zero);
    }
    else if (HasEntProp(c, Prop_Data, "m_vecPunchAngle"))
    {
        SetEntPropVector(c, Prop_Data, "m_vecPunchAngle", zero);
    }
    if (HasEntProp(c, Prop_Send, "m_vecPunchAngleVel"))
    {
        SetEntPropVector(c, Prop_Send, "m_vecPunchAngleVel", zero);
    }
    else if (HasEntProp(c, Prop_Data, "m_vecPunchAngleVel"))
    {
        SetEntPropVector(c, Prop_Data, "m_vecPunchAngleVel", zero);
    }
    if (HasEntProp(gun, Prop_Send, "m_fAccuracyPenalty"))
    {
        SetEntPropFloat(gun, Prop_Send, "m_fAccuracyPenalty", 0.0);
    }
    if (HasEntProp(gun, Prop_Send, "m_iShotsFired"))
    {
        SetEntProp(gun, Prop_Send, "m_iShotsFired", 0);
    }
    // CS:S keeps m_iShotsFired on the player (DT_CSLocalPlayerExclusive); it feeds
    // the spread/recoil accumulation, so zero it too while locked.
    if (HasEntProp(c, Prop_Send, "m_iShotsFired"))
    {
        SetEntProp(c, Prop_Send, "m_iShotsFired", 0);
    }
}
