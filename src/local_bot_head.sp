#pragma semicolon 1
#pragma newdecls required

#include <sourcemod>
#include <sdktools>
#include <cstrike>

#define PLUGIN_VERSION "1.6.0"

public Plugin myinfo =
{
    name = "Local BOT Head Assist",
    author = "Codex",
    description = "Aim assist: locks the visible enemy head nearest the crosshair; real weapon damage",
    version = PLUGIN_VERSION,
    url = "https://github.com/zhongyun1213-design/css-local-bot-head-assist"
};

bool held[MAXPLAYERS+1];
int locked[MAXPLAYERS+1];   // userid of the currently locked target (0 = none)

public void OnPluginStart()
{
    RegConsoleCmd("+sm_bot_head", Down);
    RegConsoleCmd("-sm_bot_head", Up);
    HookEvent("round_start", Reset);
}

public void OnClientDisconnect(int client)
{
    held[client] = false;
    locked[client] = 0;
}

public void Reset(Event e, const char[] n, bool b)
{
    for (int i = 1; i <= MaxClients; i++)
    {
        held[i] = false;
        locked[i] = 0;
    }
}

public Action Down(int c, int a)
{
    if (c > 0 && !IsFakeClient(c))
    {
        held[c] = true;
        locked[c] = 0;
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

public Action OnPlayerRunCmd(int c, int &buttons, int &impulse, float vel[3], float angles[3], int &weapon)
{
    if (!held[c] || IsFakeClient(c) || !IsPlayerAlive(c) || GetClientTeam(c) < 2)
    {
        return Plugin_Continue;
    }
    int gun = GetEntPropEnt(c, Prop_Send, "m_hActiveWeapon");
    if (gun <= MaxClients || !IsValidEntity(gun) || !HasEntProp(gun, Prop_Send, "m_iClip1"))
    {
        return Plugin_Continue;
    }
    char classname[64];
    GetEntityClassname(gun, classname, sizeof(classname));
    if (StrContains(classname, "grenade") != -1 || StrEqual(classname, "weapon_flashbang") || StrEqual(classname, "weapon_smokegrenade") || StrEqual(classname, "weapon_c4") || StrEqual(classname, "weapon_knife"))
    {
        return Plugin_Continue;
    }

    float eye[3], fwd[3], right[3], up[3], point[3];
    GetClientEyePosition(c, eye);
    GetAngleVectors(angles, fwd, right, up);

    int target = GetClientOfUserId(locked[c]);
    // Keep the locked target until it dies, is hidden, or leaves the screen.
    if (!CanTarget(c, target, eye, fwd, right, up, point))
    {
        target = PickTarget(c, eye, fwd, right, up, point);
        locked[c] = target > 0 ? GetClientUserId(target) : 0;
        if (target > 0)
        {
            LogMessage("AIM lock attacker=%N(%d) victim=%N(%d) bot=%d", c, c, target, target, IsFakeClient(target) ? 1 : 0);
        }
    }
    if (target <= 0)
    {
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

    TeleportEntity(c, NULL_VECTOR, angles, NULL_VECTOR);
    return Plugin_Changed;
}

// Only called while the aim key is held and a target is locked.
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
}
