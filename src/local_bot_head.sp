#pragma semicolon 1
#pragma newdecls required

#include <sourcemod>
#include <sdktools>
#include <cstrike>

#define PLUGIN_VERSION "1.8.1"

public Plugin myinfo =
{
    name = "Local BOT Head Assist",
    author = "Codex",
    description = "Head-lock aim assist with auto trigger: an enemy under the crosshair auto head-locks and is auto-fired; AWP is a pure scoped triggerbot (no aim snap); manual key kept",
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

ConVar g_cvAutoTrigger;

public void OnPluginStart()
{
    RegConsoleCmd("+sm_bot_head", Down);
    RegConsoleCmd("-sm_bot_head", Up);
    HookEvent("round_start", Reset);
    g_cvAutoTrigger = CreateConVar("sm_bot_head_autotrigger", "1", "Auto trigger: when an enemy is under the crosshair, auto head-lock and auto fire; AWP is a pure scoped triggerbot (no aim snap, one shot per trigger) (1 = on, 0 = off)", FCVAR_NONE, true, 0.0, true, 1.0);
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
    ZeroRecoil(c, gun);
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

void AwpTrigger(int c, const float eye[3], const float fwd[3], int gun, const char[] classname)
{
    bool scoped = IsScoped(c);
    int under = scoped ? CrosshairEnemy(c, eye, fwd) : 0;
    if (!scoped || under <= 0)
    {
        awpOnTarget[c] = false;
        awpShotDone[c] = false;
        return;
    }
    if (!awpOnTarget[c])
    {
        awpOnTarget[c] = true;
        awpShotDone[c] = false;
        LogMessage("AWP trigger attacker=%N(%d) victim=%N(%d) weapon=%s", c, c, under, under, classname);
    }
    if (!awpShotDone[c] && (GetGameTime() - scopedSince[c] >= 0.8) && WeaponCanFire(gun))
    {
        awpShotDone[c] = true;
        ClientCommand(c, "+attack");
        CreateTimer(0.12, TimerReleaseAttack, GetClientUserId(c));
        LogMessage("AUTO fire attacker=%N(%d) victim=%N(%d) weapon=%s", c, c, under, under, classname);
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
